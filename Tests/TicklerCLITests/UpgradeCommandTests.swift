import Foundation
import Testing
@testable import TicklerCLI
import TicklerCore

@Suite(.serialized)
struct UpgradeCommandTests {
    private static let current = ReleaseVersion.current
    private static let newer = ReleaseVersion("\(current.major).\(current.minor + 1).0") ?? current

    private static func cask(_ version: ReleaseVersion) -> String {
        "cask \"tickler\" do\n  version \"\(version)\"\nend\n"
    }

    private func harness(latest: ReleaseVersion, caskroom: Bool = true, runner: CommandRunning = RecordingRunner()) -> CLIHarness {
        var harness = CLIHarness()
        harness.httpFetcher = FixedFetcher(body: caskroom ? Self.cask(latest) : "{\"tag_name\": \"v\(latest)\"}")
        harness.fileExists = { caskroom && $0 == "/opt/homebrew/Caskroom/tickler" }
        harness.upgradeRunner = runner
        return harness
    }

    private func cacheFile(_ harness: CLIHarness) -> URL {
        URL(fileURLWithPath: harness.database).deletingLastPathComponent().appendingPathComponent("update-check.json")
    }

    @Test func checkUpToDate() {
        let harness = harness(latest: Self.current)
        let result = harness.run("upgrade", "--check")
        #expect(result.code == 0)
        #expect(result.out == "tickler \(Self.current) is up to date\n")
        #expect(FileManager.default.fileExists(atPath: cacheFile(harness).path))
    }

    @Test func checkAvailableJSON() throws {
        let harness = harness(latest: Self.newer)
        let result = harness.run("upgrade", "--check", "--json")
        #expect(result.code == 10)
        #expect(result.err.isEmpty)
        let json = try result.jsonObject()
        #expect(json["updateAvailable"] as? Bool == true)
        #expect(json["channel"] as? String == "homebrew")
        #expect((json["releaseURL"] as? String)?.hasSuffix("/releases/tag/v\(Self.newer)") == true)
    }

    @Test func checkAvailableText() {
        let result = harness(latest: Self.newer).run("upgrade", "--check")
        #expect(result.code == 10)
        #expect(result.out == "tickler \(Self.newer) is available (current \(Self.current)): run tickler upgrade\n")
    }

    @Test func manualRefuses() {
        let runner = RecordingRunner()
        let result = harness(latest: Self.newer, caskroom: false, runner: runner).run("upgrade")
        #expect(result.code == 1)
        #expect(result.err.contains("not installed with Homebrew"))
        #expect(runner.lines.isEmpty)
    }

    @Test func upgradeRuns() {
        let runner = RecordingRunner()
        let result = harness(latest: Self.newer, runner: runner).run("upgrade")
        #expect(result.code == 0)
        #expect(result.out == "upgraded to \(Self.newer)\n")
        #expect(runner.lines.contains("/opt/homebrew/bin/brew upgrade --cask tickler"))
    }

    @Test func upgradeFailureNamesTheStep() {
        let result = harness(latest: Self.newer, runner: RecordingRunner(failingOn: "upgrade --cask")).run("upgrade")
        #expect(result.code == 1)
        #expect(result.err.contains("upgrade: /opt/homebrew/bin/brew: boom\n"))
        #expect(result.err.contains("upgrade failed at upgrade"))
        #expect(!result.err.contains("upgrade.log"))
    }

    @Test func upToDateRelaunches() {
        let runner = RecordingRunner()
        let result = harness(latest: Self.current, runner: runner).run("upgrade", "--relaunch")
        #expect(result.code == 0)
        #expect(result.out == "tickler \(Self.current) is up to date\n")
        #expect(runner.lines == ["/usr/bin/open -a Tickler"])
    }

    @Test func runningAppIsReopenedWithoutRelaunch() {
        let runner = RecordingRunner(appRunning: true)
        #expect(harness(latest: Self.newer, runner: runner).run("upgrade").code == 0)
        #expect(runner.lines.contains("/bin/kill -TERM 42"))
        #expect(runner.lines.filter { $0 == Self.open }.count == 1)
    }

    @Test func closedAppStaysClosedWithoutRelaunch() {
        let runner = RecordingRunner()
        #expect(harness(latest: Self.newer, runner: runner).run("upgrade").code == 0)
        #expect(!runner.lines.contains { $0.hasPrefix("/usr/bin/open") })
    }

    @Test func installedAppIsOpenedByPath() {
        let runner = RecordingRunner()
        var harness = harness(latest: Self.newer, runner: runner)
        harness.fileExists = { $0 == "/opt/homebrew/Caskroom/tickler" || $0 == "/Applications/Tickler.app" }
        #expect(harness.run("upgrade", "--relaunch").code == 0)
        #expect(runner.lines.filter { $0 == "/usr/bin/open /Applications/Tickler.app" }.count == 1)
    }

    @Test func checkFailure() {
        var harness = CLIHarness()
        harness.fileExists = { $0 == "/opt/homebrew/Caskroom/tickler" }
        let result = harness.run("upgrade", "--check")
        #expect(result.code == 1)
        #expect(result.err.contains("could not read the latest version"))
        #expect(!FileManager.default.fileExists(atPath: cacheFile(harness).path))
    }

    private static let open = "/usr/bin/open -a Tickler"

    @Test func checkFailureRelaunches() {
        let runner = RecordingRunner()
        var harness = CLIHarness()
        harness.fileExists = { $0 == "/opt/homebrew/Caskroom/tickler" }
        harness.upgradeRunner = runner
        #expect(harness.run("upgrade", "--relaunch").code == 1)
        #expect(runner.lines == [Self.open])
    }

    @Test func manualRelaunches() {
        let runner = RecordingRunner()
        #expect(harness(latest: Self.newer, caskroom: false, runner: runner).run("upgrade", "--relaunch").code == 1)
        #expect(runner.lines == [Self.open])
    }

    @Test func heldLockDoesNotRelaunch() throws {
        let runner = RecordingRunner()
        let harness = harness(latest: Self.newer, runner: runner)
        let lock = URL(fileURLWithPath: harness.database).deletingLastPathComponent().appendingPathComponent("upgrade.lock")
        try FileManager.default.createDirectory(at: lock.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = Darwin.open(lock.path, O_CREAT | O_RDWR, 0o644)
        defer { close(descriptor) }
        #expect(flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        let result = harness.run("upgrade", "--relaunch")
        #expect(result.code == 1)
        #expect(result.err.contains("already running"))
        #expect(runner.lines.isEmpty)
    }

    @Test func successfulUpgradeRelaunchesOnce() {
        let runner = RecordingRunner()
        #expect(harness(latest: Self.newer, runner: runner).run("upgrade", "--relaunch").code == 0)
        #expect(runner.lines.filter { $0 == Self.open }.count == 1)
    }

    @Test func failedStepRelaunchesOnce() {
        let runner = RecordingRunner(failingOn: "upgrade --cask")
        #expect(harness(latest: Self.newer, runner: runner).run("upgrade", "--relaunch").code == 1)
        #expect(runner.lines.filter { $0 == Self.open }.count == 1)
    }
}
