import Foundation
import Testing
@testable import TicklerCore

private actor CallLog {
    private(set) var lines: [String] = []

    func add(_ line: String) { lines.append(line) }
}

private struct RecordingRunner: CommandRunning {
    let log = CallLog()
    var failing: [String] = []

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try await run(tool, arguments, timeout: 60)
    }

    func run(_ tool: String, _ arguments: [String], timeout _: TimeInterval) async throws -> Data {
        let line = ([tool] + arguments).joined(separator: " ")
        await log.add(line)
        if failing.contains(where: { line.hasSuffix($0) }) { throw LiveError.failed(tool: tool, message: "boom") }
        return Data()
    }
}

struct UpgraderTests {
    private let target = ReleaseVersion("99.0.0")!

    private func isolatedEnvironment() throws -> [String: String] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tickler-upgrader-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return ["TICKLER_DB": folder.appendingPathComponent("tickler.sqlite").path]
    }

    private func upgrader(
        _ runner: RecordingRunner,
        _ environment: [String: String],
        skill: Bool = true,
        relaunch: Bool = true
    ) -> Upgrader {
        Upgrader(
            runner: runner, brewPrefix: "/opt/homebrew", skillInstalled: skill, relaunch: relaunch,
            environment: environment, now: { Date(timeIntervalSince1970: 1_000_000) }
        )
    }

    @Test func runsStepsInOrder() async throws {
        let environment = try isolatedEnvironment()
        let runner = RecordingRunner()
        let result = try await upgrader(runner, environment).run(target: target)
        #expect(await runner.log.lines == [
            "/opt/homebrew/bin/brew update --quiet",
            "/opt/homebrew/bin/brew upgrade --cask tickler",
            "/opt/homebrew/bin/tickler skill install",
            "/usr/bin/open -a Tickler",
        ])
        #expect(result.ok)
        #expect(result.to == target)
        #expect(result.step == nil)
        #expect(UpdateFiles.readResult(environment: environment) == result)
    }

    @Test func skipsSkillWhenNotInstalled() async throws {
        let runner = RecordingRunner()
        _ = try await upgrader(runner, isolatedEnvironment(), skill: false).run(target: target)
        #expect(await !runner.log.lines.contains { $0.hasSuffix("skill install") })
    }

    @Test func upgradeFailureStopsChain() async throws {
        let runner = RecordingRunner(failing: ["upgrade --cask tickler"])
        let result = try await upgrader(runner, isolatedEnvironment(), relaunch: false).run(target: target)
        #expect(await !runner.log.lines.contains { $0.hasSuffix("skill install") })
        #expect(!result.ok)
        #expect(result.step == "upgrade")
        #expect(await !runner.log.lines.contains("/usr/bin/open -a Tickler"))
        #expect(result.to == nil)
    }

    @Test func skillFailureStillRelaunches() async throws {
        let runner = RecordingRunner(failing: ["skill install"])
        let result = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(await runner.log.lines.contains("/usr/bin/open -a Tickler"))
        #expect(result.step == "skill")
    }

    @Test func lockRefusesSecondRun() async throws {
        let environment = try isolatedEnvironment()
        let lockURL = UpdateFiles.lockURL(environment: environment)
        let descriptor = open(lockURL.path, O_CREAT | O_RDWR, 0o644)
        #expect(flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        defer { close(descriptor) }
        let runner = RecordingRunner()
        await #expect(throws: UpgradeError.self) { try await upgrader(runner, environment).run(target: target) }
        #expect(await runner.log.lines.isEmpty)
    }

    @Test func missingDirectoryIsCreatedForTheLock() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tickler-missing-\(UUID().uuidString)/nested")
        let environment = ["TICKLER_DB": folder.appendingPathComponent("tickler.sqlite").path]
        let result = try await upgrader(RecordingRunner(), environment).run(target: target)
        #expect(result.ok)
        #expect(FileManager.default.fileExists(atPath: UpdateFiles.lockURL(environment: environment).path))
    }
}
