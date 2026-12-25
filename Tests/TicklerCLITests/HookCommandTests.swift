import Foundation
import GRDB
import Testing
@testable import TicklerCLI
@testable import TicklerCore

struct HookCommandTests {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("hook-home-\(UUID().uuidString)")
    var settings: URL {
        home.appendingPathComponent(".claude/settings.json")
    }

    private func cli(stdin: String = "", path: String? = nil) -> CLIHarness {
        var cli = CLIHarness()
        cli.environment = ["HOME": home.path, "PATH": path ?? "/nonexistent"]
        cli.stdin = stdin
        cli.gitRoot = { $0.hasPrefix("/work/platform") ? "/work/platform" : nil }
        cli.folderExists = { _ in true }
        return cli
    }

    private func context(_ result: CLIResult) throws -> String {
        let object = try result.jsonObject()
        let output = try #require(object["hookSpecificOutput"] as? [String: Any])
        #expect(output["hookEventName"] as? String == "SessionStart")
        return try #require(output["additionalContext"] as? String)
    }

    @Test func sessionStartPrintsTheDigestForTheStdinFolder() throws {
        let cli = cli(stdin: #"{"session_id": "s", "cwd": "/work/platform/charts", "source": "startup"}"#)
        _ = cli.run("add", "check the rollout", "--at", "2026-10-01 17:30", "--session", "s1", "--cwd", "/work/platform")
        let result = cli.run("hook", "session-start")
        #expect(result.code == 0)
        let text = try context(result)
        #expect(text.contains("Tickler reminders for platform"))
        #expect(text.contains("- today 17:30: [check the rollout](tickler://open/"))
        #expect(try result.jsonObject()["systemMessage"] as? String == "Tickler: 1 today in platform")
    }

    @Test func hookReadsCachedCheck() throws {
        let cli = cli(stdin: #"{"cwd": "/work/platform"}"#)
        let current = ReleaseVersion.current
        let latest = try #require(ReleaseVersion("\(current.major).\(current.minor + 1).0"))
        let check = UpdateCheck(checkedAt: Date(), latest: latest, channel: .manual)
        var environment = cli.environment
        environment["TICKLER_DB"] = cli.database
        try UpdateFiles.writeCheck(check, environment: environment)
        let result = cli.run("hook", "session-start")
        #expect(try context(result) == "Tickler \(latest) available: run tickler upgrade")
    }

    @Test func nothingToSayPrintsNothing() {
        let result = cli(stdin: #"{"cwd": "/work/platform"}"#).run("hook", "session-start")
        #expect(result.code == 0)
        #expect(result.out.isEmpty)
    }

    @Test func garbageStdinFallsBackToTheCurrentDirectory() throws {
        var cli = cli(stdin: "not json")
        cli.gitRoot = { $0 == "/work/current" ? "/work/current" : nil }
        _ = cli.run("add", "from the current folder", "--at", "2026-10-01 17:30", "--session", "s1", "--cwd", "/work/current")
        let result = cli.run("hook", "session-start")
        #expect(result.code == 0)
        #expect(result.err.isEmpty)
        #expect(try context(result).contains("today 17:30: [from the current folder]"))
    }

    @Test func aMissingDatabaseIsNotCreated() {
        var cli = cli(stdin: "{}")
        cli.database = FileManager.default.temporaryDirectory.appendingPathComponent("absent-\(UUID().uuidString)/t.sqlite").path
        let result = cli.run("hook", "session-start")
        #expect(result.code == 0)
        #expect(result.out.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: (cli.database as NSString).deletingLastPathComponent))
    }

    @Test func sessionStartNeverWritesNorNotifies() throws {
        let notified = HookNotifyCounter()
        var cli = cli(stdin: #"{"cwd": "/work/platform/charts"}"#)
        _ = cli.run("add", "check the rollout", "--at", "2026-10-01 17:30", "--session", "s1", "--cwd", "/work/platform")
        let series = cli.run("add", "standup", "--at", "2026-10-02 09:00", "--every", "weekday", "--fixed", "--cwd", "/work/platform")
        #expect(series.code == 0)
        let before = try Data(contentsOf: URL(fileURLWithPath: cli.database))
        cli.notifyChange = { notified.bump() }
        cli.clock = CLIHarness.now.addingTimeInterval(3 * 86400)
        let result = cli.run("hook", "session-start")
        #expect(try context(result).contains("check the rollout"))
        #expect(notified.isUntouched)
        #expect(try Data(contentsOf: URL(fileURLWithPath: cli.database)) == before)
    }

    @Test func aDatabaseOfAnOlderVersionIsStillRead() throws {
        var cli = cli(stdin: #"{"cwd": "/work/platform/charts"}"#)
        try FileManager.default.createDirectory(
            atPath: (cli.database as NSString).deletingLastPathComponent, withIntermediateDirectories: true
        )
        let queue = try DatabaseQueue(path: cli.database)
        try TicklerDatabase.migrator.migrate(queue, upTo: "v1")
        try queue.write { db in
            try db.execute(sql: """
            INSERT INTO reminder (id, title, notes, dueAt, originalDueAt, rescheduleCount, status, source, cwd, createdAt, updatedAt)
            VALUES ('abc234', 'from v1', '', '2026-10-01 17:30:00.000', '2026-10-01 17:30:00.000', 0, 'open', 'claude',
                    '/work/platform', '2026-10-01 08:00:00.000', '2026-10-01 08:00:00.000')
            """)
        }
        try queue.close()
        cli.clock = CLIHarness.now
        #expect(try context(cli.run("hook", "session-start")).contains("[from v1](tickler://open/abc234)"))
    }

    @Test func aBrokenDatabaseStillExitsZeroSilently() {
        var cli = cli(stdin: "{}")
        cli.database = "/dev/null/nope/tickler.sqlite"
        let result = cli.run("hook", "session-start")
        #expect(result.code == 0)
        #expect(result.out.isEmpty)
        #expect(result.err.isEmpty)
    }

    @Test func installStatusUninstall() throws {
        let bin = home.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let tickler = bin.appendingPathComponent("tickler")
        try "#!/bin/sh\n".write(to: tickler, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tickler.path)
        let cli = cli(path: bin.path)
        #expect(cli.run("hook", "status").out == "not installed\t\(settings.path)\n")
        #expect(cli.run("hook", "install").out == "installed\t\(settings.path)\n")
        #expect(try String(contentsOf: settings, encoding: .utf8).contains("\(tickler.path) hook session-start"))
        #expect(cli.run("hook", "install").out == "up to date\t\(settings.path)\n")
        #expect(cli.run("hook", "status").out == "installed\t\(settings.path)\n")
        #expect(cli.run("hook", "uninstall").out == "removed\t\(settings.path)\n")
        #expect(cli.run("hook", "uninstall").out == "not installed\t\(settings.path)\n")
    }

    @Test func installWithoutTicklerOnPathFails() {
        let result = cli().run("hook", "install")
        #expect(result.code == 1)
        #expect(result.err.contains("PATH"))
    }
}

private final class HookNotifyCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func bump() { lock.withLock { value += 1 } }
    var isUntouched: Bool { lock.withLock { value == 0 } }
}
