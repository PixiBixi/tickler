import Foundation
import os
import Testing
@testable import TicklerCore

private actor CallLog {
    private(set) var lines: [String] = []

    func add(_ line: String) { lines.append(line) }

    func contains(prefix: String) -> Bool { lines.contains { $0.hasPrefix(prefix) } }
}

private struct RecordingRunner: CommandRunning {
    let log = CallLog()
    var failing: [String] = []
    /// Standard output of the commands ending with the key.
    var outputs: [String: String] = [:]
    /// Called with the result file expectation when `open` runs.
    var onOpen: (@Sendable () -> Bool)?
    let openSawResult = CallLog()
    var appRunning = false
    /// An app that never answers SIGTERM.
    var appStuck = false

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try await run(tool, arguments, timeout: 60)
    }

    func run(_ tool: String, _ arguments: [String], timeout _: TimeInterval) async throws -> Data {
        let line = ([tool] + arguments).joined(separator: " ")
        // Not logged, so tests list the actions. Without -a, pgrep hides its ancestors: the app that started the upgrade.
        if tool == "/usr/bin/pgrep" {
            let quit = await log.contains(prefix: "/bin/kill") && !appStuck
            guard appRunning, !quit, arguments.contains("-a") else { throw LiveError.failed(tool: tool, message: "") }
            return Data("42\n".utf8)
        }
        await log.add(line)
        if tool == "/usr/bin/open", let onOpen { await openSawResult.add(onOpen() ? "yes" : "no") }
        if failing.contains(where: { line.hasSuffix($0) }) { throw LiveError.failed(tool: tool, message: "boom") }
        return Data((outputs.first { line.hasSuffix($0.key) }?.value ?? "").utf8)
    }
}

private final class FailureLog: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: [String]())

    var lines: [String] { state.withLock { $0 } }

    func add(_ line: String) { state.withLock { $0.append(line) } }
}

struct UpgraderTests {
    private let failures = FailureLog()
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
        relaunch: Bool = true,
        appInstalled: Bool = false
    ) -> Upgrader {
        Upgrader(
            runner: runner, brewPrefix: "/opt/homebrew", skillInstalled: skill, relaunch: relaunch,
            environment: environment, now: { Date(timeIntervalSince1970: 1_000_000) },
            applicationExists: { _ in appInstalled }, quitTimeout: .milliseconds(50), log: { failures.add($0) }
        )
    }

    @Test func quitsARunningAppBetweenUpdateAndUpgrade() async throws {
        let runner = RecordingRunner(appRunning: true)
        let result = try await upgrader(runner, isolatedEnvironment(), skill: false, relaunch: false).run(target: target)
        #expect(result.ok)
        #expect(await runner.log.lines == [
            "/opt/homebrew/bin/brew update --quiet",
            "/bin/kill -TERM 42",
            "/opt/homebrew/bin/brew upgrade --cask tickler",
            "/usr/bin/open -a Tickler",
        ])
    }

    @Test func anAppThatDoesNotQuitStopsTheUpgrade() async throws {
        let runner = RecordingRunner(appRunning: true, appStuck: true)
        let result = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(result.step == "quit")
        #expect(await runner.log.lines == ["/opt/homebrew/bin/brew update --quiet", "/bin/kill -TERM 42"])
    }

    @Test func updateFailureLeavesTheAppRunning() async throws {
        let runner = RecordingRunner(failing: ["update --quiet"], appRunning: true)
        let result = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(result.step == "update")
        #expect(await runner.log.lines == ["/opt/homebrew/bin/brew update --quiet"])
    }

    @Test func logsWhyAStepFailed() async throws {
        let runner = RecordingRunner(failing: ["upgrade --cask tickler"])
        _ = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(failures.lines == ["upgrade: /opt/homebrew/bin/brew: boom"])
    }

    @Test func runsStepsInOrder() async throws {
        let environment = try isolatedEnvironment()
        let runner = RecordingRunner()
        let result = try await upgrader(runner, environment).run(target: target)
        #expect(await runner.log.lines == [
            "/opt/homebrew/bin/brew update --quiet",
            "/opt/homebrew/bin/brew upgrade --cask tickler",
            "/opt/homebrew/bin/tickler skill install --keep-edited",
            "/usr/bin/open -a Tickler",
        ])
        #expect(result.ok)
        #expect(result.to == target)
        #expect(result.step == nil)
        #expect(UpdateFiles.readResult(environment: environment) == result)
    }

    @Test func resultIsWrittenBeforeTheRelaunch() async throws {
        let environment = try isolatedEnvironment()
        var runner = RecordingRunner()
        runner.onOpen = { UpdateFiles.readResult(environment: environment) != nil }
        let result = try await upgrader(runner, environment).run(target: target)
        #expect(await runner.openSawResult.lines == ["yes"])
        #expect(result.target == target)
    }

    @Test func failureKeepsTheTarget() async throws {
        let runner = RecordingRunner(failing: ["upgrade --cask tickler"])
        let result = try await upgrader(runner, isolatedEnvironment(), relaunch: false).run(target: target)
        #expect(result.target == target)
    }

    @Test func opensTheInstalledAppByPath() async throws {
        let runner = RecordingRunner()
        _ = try await upgrader(runner, isolatedEnvironment(), appInstalled: true).run(target: target)
        #expect(await runner.log.lines.last == "/usr/bin/open /Applications/Tickler.app")
    }

    @Test func skipsSkillWhenNotInstalled() async throws {
        let runner = RecordingRunner()
        _ = try await upgrader(runner, isolatedEnvironment(), skill: false).run(target: target)
        #expect(await !runner.log.lines.contains { $0.contains("skill install") })
    }

    @Test func upgradeFailureStopsChain() async throws {
        let runner = RecordingRunner(failing: ["upgrade --cask tickler"])
        let result = try await upgrader(runner, isolatedEnvironment(), relaunch: false).run(target: target)
        #expect(await !runner.log.lines.contains { $0.contains("skill install") })
        #expect(!result.ok)
        #expect(result.step == "upgrade")
        #expect(await !runner.log.lines.contains("/usr/bin/open -a Tickler"))
        #expect(result.to == nil)
    }

    @Test func skillFailureStillRelaunches() async throws {
        let runner = RecordingRunner(failing: ["skill install --keep-edited"])
        let result = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(await runner.log.lines.contains("/usr/bin/open -a Tickler"))
        #expect(result.step == "skill")
    }

    @Test func anEditedSkillIsKeptAndTheUpgradeSucceeds() async throws {
        let kept = "kept (edited, --force replaces it)\t/Users/me/.claude/skills/tickler/SKILL.md\n"
        let runner = RecordingRunner(outputs: ["skill install --keep-edited": kept])
        let result = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(result.ok)
        #expect(result.to == target)
        #expect(failures.lines == ["skill: edited skill kept, run tickler skill install --force to replace it"])
    }

    @Test func anInstalledSkillLogsNothing() async throws {
        let runner = RecordingRunner(outputs: ["skill install --keep-edited": "updated\t/Users/me/.claude/skills/tickler/SKILL.md\n"])
        _ = try await upgrader(runner, isolatedEnvironment()).run(target: target)
        #expect(failures.lines.isEmpty)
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
