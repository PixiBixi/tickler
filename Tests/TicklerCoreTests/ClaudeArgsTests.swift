import Foundation
import GRDB
import Testing
@testable import TicklerCore

struct ClaudeArgsTests {
    let home = "/Users/someone"

    @Test func acceptsTheAllowlistInEveryShape() throws {
        let entries = ["--chrome", "--model=opus", "--model opus", "--add-dir=~/src", "--add-dir /tmp/a b", " --chrome "]
        #expect(try ClaudeArgs.canonical(entries, home: home) == [
            "--chrome",
            "--model=opus",
            "--add-dir=/Users/someone/src",
            "--add-dir=/tmp/a b",
        ])
        #expect(try ClaudeArgs.canonical(["--model=claude-opus-4-5[1m]"], home: home) == ["--model=claude-opus-4-5[1m]"])
    }

    @Test(arguments: [
        "--add-dir=/",
        "--add-dir=~",
        "--add-dir=~/",
        "--add-dir=/Users/someone",
        "--add-dir=/Users/someone/",
        "--add-dir=//",
    ])
    func refusesTheDiskAndTheHomeFolder(entry: String) {
        #expect(throws: ClaudeArgsError.self) { try ClaudeArgs.canonical([entry], home: home) }
    }

    @Test func aStoredHomeFolderIsDropped() {
        let stored = #"["--add-dir=/","--add-dir=/Users/someone","--add-dir=/Users/someone/src"]"#
        let decoded = ClaudeArgs.decode(stored, home: home)
        #expect(decoded.valid == ["--add-dir=/Users/someone/src"])
        #expect(decoded.dropped == ["--add-dir=/", "--add-dir=/Users/someone"])
    }

    @Test func emptyEntriesMeanNone() throws {
        #expect(try ClaudeArgs.canonical([""], home: home).isEmpty)
        #expect(try ClaudeArgs.canonical(["", "--chrome"], home: home) == ["--chrome"])
    }

    @Test(arguments: [
        "--dangerously-skip-permissions", "--permission-mode=bypassPermissions", "--allowedTools=Bash", "--settings=/tmp/s.json",
        "--mcp-config=/tmp/m.json", "-p", "chrome", "--chrome=yes", "--model", "--model=-x", "--model=op us", "--model=a;rm",
        "--add-dir=relative", "--add-dir=-/x", "--add-dir=~other/x", "--add-dir", "--add-dir=/tmp/a\nb", "--model=opus\u{0}",
    ])
    func refusesAnythingElse(entry: String) {
        #expect(throws: ClaudeArgsError.self) { try ClaudeArgs.canonical([entry], home: home) }
    }

    @Test func refusalNamesTheAllowedFlags() {
        #expect(throws: ClaudeArgsError.notAllowed("--permission-mode=plan")) {
            try ClaudeArgs.canonical(["--permission-mode=plan"], home: home)
        }
        #expect(ClaudeArgsError.notAllowed("-x").description.contains(ClaudeArgs.usage))
    }

    @Test func refusesTwoModels() {
        #expect(throws: ClaudeArgsError.self) { try ClaudeArgs.canonical(["--model=opus", "--model=sonnet"], home: home) }
        #expect((try? ClaudeArgs.canonical(["--model=opus", "--model=opus"], home: home)) == ["--model=opus"])
    }

    @Test func argvSplitsTheValues() {
        #expect(ClaudeArgs.argv(["--chrome", "--model=opus", "--add-dir=/tmp/a b"]) == [
            "--chrome",
            "--model",
            "opus",
            "--add-dir",
            "/tmp/a b",
        ])
    }

    @Test func storedJSONIsRevalidated() {
        let stored = #"["--chrome","--dangerously-skip-permissions","--model=opus","--add-dir=rel"]"#
        let decoded = ClaudeArgs.decode(stored)
        #expect(decoded.valid == ["--chrome", "--model=opus"])
        #expect(decoded.dropped == ["--dangerously-skip-permissions", "--add-dir=rel"])
        #expect(ClaudeArgs.decode("not json").valid.isEmpty)
        #expect(ClaudeArgs.decode(nil).valid.isEmpty)
        #expect(ClaudeArgs.encode([]) == nil)
        #expect(ClaudeArgs.encode(["--chrome"]) == #"["--chrome"]"#)
    }

    @Test func reminderLaunchArgumentsDropAHandEditedRow() throws {
        let store = try Fixture.store()
        let created = try store.add(Fixture.draft("timesheet", at: "2026-10-02 10:00", cwd: "/tmp/p"))
        try store.database.pool.write { db in
            try db.execute(
                sql: "UPDATE reminder SET claudeArgs = ? WHERE id = ?",
                arguments: [#"["--chrome","--permission-mode=bypassPermissions"]"#, created.id]
            )
        }
        let read = try store.require(created.id)
        #expect(read.claudeArguments == ["--chrome"])
        #expect(read.claudeLaunchArguments == ["--chrome"])
    }

    // MARK: Store

    @Test func migratesFromV10WithNoArgs() throws {
        let path = Fixture.temporaryDatabasePath()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        let queue = try DatabaseQueue(path: path)
        try TicklerDatabase.migrator.migrate(queue, upTo: "v10-availability")
        try queue.write { db in
            try db.execute(sql: """
            INSERT INTO reminder (id, title, notes, dueAt, originalDueAt, rescheduleCount, status, source, createdAt, updatedAt)
            VALUES ('abc234', 'old', '', '2026-10-02 08:00:00.000', '2026-10-02 08:00:00.000', 0, 'open', 'claude',
                    '2026-10-01 08:00:00.000', '2026-10-01 08:00:00.000')
            """)
        }
        try queue.close()
        let old = try Fixture.store(path: path).require("abc234")
        #expect(old.claudeArgs == nil)
        #expect(old.claudeArguments.isEmpty)
    }

    @Test func addAndEditRoundTrip() throws {
        let store = try Fixture.store()
        var draft = Fixture.draft("timesheet", at: "2026-10-02 10:00", cwd: "/tmp/p")
        draft.claudeArgs = ["--chrome", "--model opus"]
        let created = try store.add(draft)
        #expect(try store.require(created.id).claudeArguments == ["--chrome", "--model=opus"])
        let edited = try store.edit(created.id, ReminderChanges(claudeArgs: ["--add-dir=/tmp/x"]))
        #expect(edited.claudeArguments == ["--add-dir=/tmp/x"])
        let cleared = try store.edit(created.id, ReminderChanges(claudeArgs: []))
        #expect(cleared.claudeArgs == nil)
    }

    @Test func storeRefusesAFlagOffTheAllowlist() throws {
        let store = try Fixture.store()
        var draft = Fixture.draft("timesheet", at: "2026-10-02 10:00")
        draft.claudeArgs = ["--dangerously-skip-permissions"]
        #expect(throws: StoreError.self) { try store.add(draft) }
        let created = try store.add(Fixture.draft("ok", at: "2026-10-02 10:00"))
        #expect(throws: StoreError.self) { try store.edit(created.id, ReminderChanges(claudeArgs: ["--settings=/x"])) }
        #expect(try store.require(created.id).claudeArgs == nil)
    }

    @Test func seriesCarryTheArgsToEveryOccurrence() throws {
        let store = try Fixture.store()
        var template = Fixture.draft("timmi", at: "2026-10-02 17:00", cwd: "/tmp/p")
        template.claudeArgs = ["--chrome"]
        let (series, first) = try store.addSeries(
            SeriesDraft(rule: .daily, anchorAt: Fixture.date("2026-10-02 17:00"), until: nil, template: template)
        )
        #expect(first.claudeArguments == ["--chrome"])
        try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(claudeArgs: ["--model=opus"])))
        let next = try #require(try store.nextOccurrence(of: series.id))
        #expect(next.claudeArguments == ["--model=opus"])
        #expect(throws: StoreError.self) {
            try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(claudeArgs: ["--mcp-config=/x"])))
        }
    }
}
