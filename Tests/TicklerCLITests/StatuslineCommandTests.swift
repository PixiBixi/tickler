import Foundation
import Testing
@testable import TicklerCLI
@testable import TicklerCore

struct StatuslineCommandTests {
    private let mr = "https://gitlab.com/group/project/-/merge_requests/412"
    private let session = #"{"session_id": "s", "cwd": "/work/platform/charts", "workspace": {"current_dir": "/work/platform/charts"}}"#

    private func cli(stdin: String? = nil) -> CLIHarness {
        var cli = CLIHarness()
        cli.stdin = stdin ?? session
        cli.gitRoot = { $0.hasPrefix("/work/platform") ? "/work/platform" : ($0.hasPrefix("/work/other") ? "/work/other" : nil) }
        return cli
    }

    private func add(_ cli: CLIHarness, _ title: String, at: String, cwd: String = "/work/platform", extra: [String] = []) {
        var early = cli
        early.clock = CLIHarness.now.addingTimeInterval(-3 * 86400)
        let result = early.run(["add", title, "--at", at, "--session", "s1", "--cwd", cwd] + extra)
        #expect(result.code == 0)
    }

    @Test func unusableStdinAndNoReminderIsEmpty() {
        for stdin in ["", "not json", "[]", "{}"] {
            let result = cli(stdin: stdin).run("statusline")
            #expect(result.code == 0)
            #expect(result.out.isEmpty)
            #expect(result.err.isEmpty)
        }
    }

    @Test func nothingDueIsEmpty() {
        let cli = cli()
        add(cli, "tomorrow", at: "2026-10-02 09:00")
        let result = cli.run("statusline")
        #expect(result.code == 0)
        #expect(result.out.isEmpty)
        #expect(result.err.isEmpty)
    }

    @Test func oneDueTodayIsCounted() {
        let cli = cli()
        add(cli, "later today", at: "2026-10-01 17:30")
        #expect(cli.run("statusline").out == "⏰ 1\n")
    }

    @Test func overdueIsCountedApart() {
        let cli = cli()
        add(cli, "late one", at: "2026-10-01 08:00")
        add(cli, "later today", at: "2026-10-01 17:30")
        let result = cli.run("statusline")
        #expect(result.out == "⏰ 2 (1 overdue)\n")
        #expect(!result.out.contains("late one"))
    }

    @Test func aWaitingReminderIsIgnored() {
        let cli = cli()
        add(cli, "wait for merge", at: "2026-10-01 17:30", extra: ["--link", mr, "--when", "merged"])
        #expect(cli.run("statusline").out.isEmpty)
    }

    @Test func anotherRepositoryIsIgnored() {
        let cli = cli()
        add(cli, "elsewhere", at: "2026-10-01 17:30", cwd: "/work/other")
        add(cli, "elsewhere late", at: "2026-10-01 08:00", cwd: "/work/other")
        #expect(cli.run("statusline").out.isEmpty)
    }

    @Test func aDoneReminderIsIgnored() throws {
        let cli = cli()
        add(cli, "finished", at: "2026-10-01 17:30")
        let id = try #require(try cli.store().list(ReminderFilter(due: .all)).first?.id)
        #expect(cli.run("done", id).code == 0)
        #expect(cli.run("statusline").out.isEmpty)
    }

    @Test(arguments: ["", "not json", "[]", "{}"])
    func unusableStdinFallsBackToTheCurrentDirectory(stdin: String) {
        let cli = cli(stdin: stdin)
        add(cli, "later today", at: "2026-10-01 17:30", cwd: "/work/current")
        var run = cli
        run.gitRoot = { _ in nil }
        let result = run.run("statusline")
        #expect(result.code == 0)
        #expect(result.err.isEmpty)
        // No usable folder falls back to the current directory, /work/current, where the reminder lives.
        #expect(result.out == "⏰ 1\n")
    }

    @Test func cwdFlagReplacesStdin() {
        let cli = cli(stdin: "this must not be read")
        add(cli, "later today", at: "2026-10-01 17:30")
        add(cli, "late one", at: "2026-10-01 08:00", cwd: "/work/other")
        #expect(cli.run("statusline", "--cwd", "/work/platform/charts").out == "⏰ 1\n")
        #expect(cli.run("statusline", "--cwd", "/work/other").out == "⏰ 1 (1 overdue)\n")
        #expect(cli.run("statusline", "--cwd", "/nowhere").out.isEmpty)
    }

    @Test func gitLookupsShareOneSecond() {
        let calls = NotifyCounter()
        var cli = cli()
        for index in 0 ..< 4 {
            add(cli, "r\(index)", at: "2026-10-01 17:3\(index)", cwd: "/work/slow\(index)")
        }
        cli.gitRoot = { folder in
            guard folder.hasPrefix("/work/slow") else { return "/work/platform" }
            calls.bump()
            Thread.sleep(forTimeInterval: 0.6)
            return nil
        }
        #expect(cli.run("statusline", "--cwd", "/work/platform").code == 0)
        // Four slow folders, 0.6 s each: the one-second budget stops the lookups after the second.
        #expect(calls.count == 2)
    }

    @Test func aMissingDatabaseIsEmptyAndIsNotCreated() {
        var cli = cli()
        cli.database = FileManager.default.temporaryDirectory.appendingPathComponent("absent-\(UUID().uuidString)/t.sqlite").path
        let result = cli.run("statusline")
        #expect(result.code == 0)
        #expect(result.out.isEmpty)
        #expect(result.err.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: cli.database))
    }

    @Test func aBrokenDatabaseIsEmptyAndSucceeds() throws {
        var cli = cli()
        cli.database = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString).sqlite").path
        try Data("this is not sqlite".utf8).write(to: URL(fileURLWithPath: cli.database))
        let result = cli.run("statusline")
        #expect(result.code == 0)
        #expect(result.out.isEmpty)
        #expect(result.err.isEmpty)
    }

    @Test func itNeverWritesNorNotifies() throws {
        let notified = NotifyCounter()
        var cli = cli()
        add(cli, "later today", at: "2026-10-01 17:30")
        let before = try Data(contentsOf: URL(fileURLWithPath: cli.database))
        cli.notifyChange = { notified.bump() }
        _ = cli.run("statusline")
        #expect(notified.isUntouched)
        #expect(try Data(contentsOf: URL(fileURLWithPath: cli.database)) == before)
    }
}

private final class NotifyCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func bump() { lock.withLock { value += 1 } }
    var isUntouched: Bool { lock.withLock { value == 0 } }
    var count: Int { lock.withLock { value } }
}
