import Foundation
import GRDB
import Testing
@testable import TicklerCore

/// Fixed clock: Thursday 2026-10-01 10:45 in Paris.
enum Fixture {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    static let now = date("2026-10-01 10:45")

    static func markScheduleMigrated(_ store: ReminderStore) throws {
        try store.database.pool.write { db in try ReminderStore.markScheduleMigrated(in: db) }
    }

    static func date(_ value: String) -> Date {
        StrictDate.parse(value, calendar: calendar)!
    }

    static func temporaryDatabasePath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("tickler-tests-\(UUID().uuidString)")
            .appendingPathComponent("tickler.sqlite").path
    }

    static func store(path: String = temporaryDatabasePath(), now: Date = Fixture.now) throws -> ReminderStore {
        try ReminderStore(database: TicklerDatabase(path: path), calendar: calendar, now: { now }, onChange: {})
    }

    static func draft(_ title: String, at due: String, notes: String = "", cwd: String? = nil) -> ReminderDraft {
        ReminderDraft(title: title, notes: notes, dueAt: date(due), cwd: cwd)
    }
}

struct ReminderStoreTests {
    @Test func addThenGetRoundTrips() throws {
        let store = try Fixture.store()
        let draft = ReminderDraft(
            title: "OPS-2204: check le dashboard CTO",
            notes: "Epic https://acme.atlassian.net/browse/OPS-2204",
            dueAt: Fixture.date("2026-10-01 11:00"),
            links: ["https://grafana.example.com/d/rollout-readiness"],
            sessionId: "5b26f281-1806-47aa-8842-0e264f7b9d35",
            cwd: "/Users/you/src/platform-services",
            source: .claude
        )
        let added = try store.add(draft)
        #expect(added.id.count == 6)
        #expect(added.status == .open)
        #expect(added.originalDueAt == added.dueAt)
        #expect(added.createdAt == Fixture.now)

        let fetched = try #require(try store.get(added.id))
        #expect(fetched == added)
        #expect(fetched.project == "platform-services")
        #expect(try store.links(for: added.id).map(\.label) == ["OPS-2204", "rollout-readiness"])
    }

    @Test func resumePromptDropsControlAndFormatCharacters() {
        #expect(ReminderStore.normalized("a\u{1B}[31mb\u{200B}c\u{202E}d\u{7}") == "a[31mbcd")
        #expect(ReminderStore.normalized("\u{1B}\u{200B}") == nil)
    }

    @Test func resumePromptOverTheCapIsRefusedNotCut() throws {
        let store = try Fixture.store()
        let fits = String(repeating: "a", count: ReminderStore.maxPromptScalars)
        let added = try store.add(ReminderDraft(title: "r", dueAt: Fixture.date("2026-10-06 09:30"), resumePrompt: fits))
        #expect(added.resumePrompt == fits)
        #expect(throws: StoreError.self) {
            try store.add(ReminderDraft(title: "r", dueAt: Fixture.date("2026-10-06 09:30"), resumePrompt: fits + "a"))
        }
        #expect(throws: StoreError.self) { try store.edit(added.id, ReminderChanges(resumePrompt: fits + "a")) }
        #expect(try store.require(added.id).resumePrompt == fits)
        var series = SeriesStoreTests.seriesDraft(.daily, from: "2026-10-02 09:45")
        series.template.resumePrompt = fits + "a"
        #expect(throws: StoreError.self) { try store.addSeries(series) }
    }

    @Test func resumePromptNeverStartsAsSlashCommandOrBashMode() {
        #expect(ReminderStore.normalized("/clear") == "Resume: /clear")
        #expect(ReminderStore.normalized("!ls -la") == "Resume: !ls -la")
        #expect(ReminderStore.normalized("\u{200B}/cmd") == "Resume: /cmd")
        #expect(ReminderStore.normalized("compare /tmp and !x") == "compare /tmp and !x")
    }

    @Test func resumePromptIsSanitizedOnUpdateToo() throws {
        let store = try Fixture.store()
        let reminder = try store.add(Fixture.draft("x", at: "2026-10-02 09:00"))
        #expect(try store.update(reminder.id, resumePrompt: "/exit").resumePrompt == "Resume: /exit")
    }

    @Test func resumePromptIsOneLineAndClearsWhenEmpty() throws {
        let store = try Fixture.store()
        var draft = Fixture.draft("Compare", at: "2026-10-02 09:30")
        draft.resumePrompt = "  compare\nws-ports "
        let reminder = try store.add(draft)
        #expect(reminder.resumePrompt == "compare ws-ports")
        #expect(try store.get(reminder.id)?.resumePrompt == "compare ws-ports")
        #expect(try store.update(reminder.id, title: "Other").resumePrompt == "compare ws-ports")
        #expect(try store.update(reminder.id, resumePrompt: "").resumePrompt == nil)
    }

    @Test func findsByExternalRef() throws {
        let store = try Fixture.store()
        var draft = Fixture.draft("Imported", at: "2026-10-02 09:00")
        draft.externalRef = "x-apple-reminder://ABC"
        let added = try store.add(draft)
        #expect(try store.find(externalRef: "x-apple-reminder://ABC")?.id == added.id)
        #expect(try store.find(externalRef: "other") == nil)
    }

    @Test func getUnknownReturnsNil() throws {
        #expect(try Fixture.store().get("zzzzzz") == nil)
    }

    @Test func rescheduleKeepsOriginalDueAndCounts() throws {
        let store = try Fixture.store()
        let added = try store.add(Fixture.draft("a", at: "2026-10-01 11:00"))
        _ = try store.reschedule(added.id, to: Fixture.date("2026-10-01 12:00"))
        let twice = try store.reschedule(added.id, to: Fixture.date("2026-10-02 09:30"))
        #expect(twice.dueAt == Fixture.date("2026-10-02 09:30"))
        #expect(twice.originalDueAt == Fixture.date("2026-10-01 11:00"))
        #expect(twice.rescheduleCount == 2)
    }

    @Test func rescheduleClearsNotifiedAt() throws {
        let store = try Fixture.store()
        let added = try store.add(Fixture.draft("a", at: "2026-10-01 09:00"))
        try store.markNotified([added], at: Fixture.now)
        let moved = try store.reschedule(added.id, to: Fixture.date("2026-10-01 12:00"))
        #expect(moved.notifiedAt == nil)
    }

    @Test func markNotifiedSkipsAReminderChangedSinceItWasRead() throws {
        let store = try Fixture.store()
        let read = try store.add(Fixture.draft("a", at: "2026-10-01 09:00"))
        // Snoozed while the notification was being decided on the old time.
        _ = try store.reschedule(read.id, to: Fixture.date("2026-10-02 10:00"))
        try store.markNotified([read], at: Fixture.now)
        #expect(try store.require(read.id).notifiedAt == nil)
        let current = try store.require(read.id)
        try store.markNotified([current], at: Fixture.now)
        #expect(try store.require(read.id).notifiedAt == Fixture.now)
    }

    @Test func doneAndDeletedLeaveTheOpenList() throws {
        let store = try Fixture.store()
        let first = try store.add(Fixture.draft("done one", at: "2026-10-01 11:00"))
        let second = try store.add(Fixture.draft("deleted one", at: "2026-10-01 12:00"))
        let third = try store.add(Fixture.draft("kept", at: "2026-10-01 13:00"))
        let done = try store.markDone(first.id)
        #expect(done.doneAt == Fixture.now)
        try store.delete(second.id)

        #expect(try store.list(ReminderFilter(due: .all)).map(\.id) == [third.id])
        #expect(try store.list(ReminderFilter(due: .all, status: .done)).map(\.id) == [first.id])
        #expect(try store.get(second.id)?.status == .deleted)
    }

    @Test func operationsOnUnknownIdThrowNotFound() throws {
        let store = try Fixture.store()
        #expect(throws: StoreError.notFound("zzzzzz")) { try store.markDone("zzzzzz") }
        #expect(throws: StoreError.notFound("zzzzzz")) { try store.reschedule("zzzzzz", to: Fixture.now) }
    }

    @Test func dueScopes() throws {
        let store = try Fixture.store()
        let yesterday = try store.add(Fixture.draft("yesterday", at: "2026-09-30 15:00"))
        let earlier = try store.add(Fixture.draft("earlier today", at: "2026-10-01 09:30"))
        let later = try store.add(Fixture.draft("later today", at: "2026-10-01 23:30"))
        let tomorrow = try store.add(Fixture.draft("tomorrow", at: "2026-10-02 09:30"))
        let nextWeek = try store.add(Fixture.draft("in 8 days", at: "2026-10-09 09:30"))

        #expect(try store.list(ReminderFilter(due: .today)).map(\.id) == [yesterday.id, earlier.id, later.id])
        #expect(try store.list(ReminderFilter(due: .overdue)).map(\.id) == [yesterday.id, earlier.id])
        #expect(try store.list(ReminderFilter(due: .week)).map(\.id) == [yesterday.id, earlier.id, later.id, tomorrow.id])
        #expect(try store.list(ReminderFilter(due: .all)).count == 5)
        _ = nextWeek
    }

    @Test func projectFilterUsesLastPathComponent() throws {
        let store = try Fixture.store()
        let probe = try store.add(Fixture.draft("probe", at: "2026-10-01 11:00", cwd: "/x/monitoring/prober"))
        _ = try store.add(Fixture.draft("other", at: "2026-10-01 12:00", cwd: "/x/other-project"))
        _ = try store.add(Fixture.draft("no folder", at: "2026-10-01 13:00"))
        #expect(try store.list(ReminderFilter(due: .all, project: "prober")).map(\.id) == [probe.id])
    }

    @Test func updatingNotesRebuildsLinksAndKeepsExplicitOnes() throws {
        let store = try Fixture.store()
        let added = try store.add(ReminderDraft(
            title: "t",
            notes: "old https://acme.atlassian.net/browse/OPS-1",
            dueAt: Fixture.date("2026-10-01 11:00"),
            links: ["https://github.com/o/r/pull/1"]
        ))
        _ = try store.update(added.id, notes: "new https://acme.atlassian.net/browse/OPS-2")
        #expect(try store.links(for: added.id).map(\.label) == ["OPS-2", "r #1"])
    }

    @Test func aLinkStoredBeforeTheExplicitFlagSurvivesANotesChange() throws {
        let path = Fixture.temporaryDatabasePath()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        let queue = try DatabaseQueue(path: path)
        try TicklerDatabase.migrator.migrate(queue, upTo: "v6-schedule")
        let mr = "https://gitlab.com/acme/app/-/merge_requests/412"
        try queue.write { db in
            try db.execute(sql: """
            INSERT INTO reminder (id, title, notes, dueAt, originalDueAt, rescheduleCount, status, source, createdAt, updatedAt)
            VALUES ('abc234', 'old', 'see \(mr)', '2026-10-02 08:00:00.000', '2026-10-02 08:00:00.000', 0, 'open', 'human',
                    '2026-10-01 08:00:00.000', '2026-10-01 08:00:00.000')
            """)
            try db.execute(
                sql: "INSERT INTO link (reminderId, position, url, kind, label) VALUES ('abc234', 0, ?, 'gitlabMR', 'app !412')",
                arguments: [mr]
            )
        }
        try queue.close()
        let store = try Fixture.store(path: path)
        #expect(try store.links(for: "abc234").map(\.explicit) == [true])
        _ = try store.update("abc234", notes: "done")
        #expect(try store.links(for: "abc234").map(\.url) == [mr])
    }

    @Test func notifiesOnEveryWrite() throws {
        let counter = Counter()
        let store = try ReminderStore(
            database: TicklerDatabase(path: Fixture.temporaryDatabasePath()),
            calendar: Fixture.calendar,
            now: { Fixture.now },
            onChange: { counter.increment() }
        )
        let added = try store.add(Fixture.draft("a", at: "2026-10-01 11:00"))
        _ = try store.markDone(added.id)
        #expect(counter.value == 2)
    }

    /// #105: held writes post once at the end, even when the batch throws after writing; none when nothing was written.
    @Test func batchingPostsOnceAfterTheBatch() throws {
        let counter = Counter()
        let store = try ReminderStore(
            database: TicklerDatabase(path: Fixture.temporaryDatabasePath()),
            calendar: Fixture.calendar,
            now: { Fixture.now },
            onChange: { counter.increment() }
        )
        try store.batchingChanges { held in
            let added = try held.add(Fixture.draft("a", at: "2026-10-01 11:00"))
            _ = try held.markDone(added.id)
            #expect(counter.value == 0)
        }
        #expect(counter.value == 1)
        #expect(throws: StoreError.self) {
            try store.batchingChanges { held in
                _ = try held.add(Fixture.draft("b", at: "2026-10-01 11:00"))
                throw StoreError.invalid("after the write")
            }
        }
        #expect(counter.value == 2)
        store.batchingChanges { _ in }
        #expect(counter.value == 2)
    }

    @Test func twoWritersOnTheSameFileBothLand() async throws {
        let path = Fixture.temporaryDatabasePath()
        let app = try Fixture.store(path: path)
        let cli = try Fixture.store(path: path)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0 ..< 20 {
                let writer = index.isMultiple(of: 2) ? app : cli
                group.addTask { _ = try writer.add(Fixture.draft("r\(index)", at: "2026-10-01 11:00")) }
            }
            try await group.waitForAll()
        }
        #expect(try app.list(ReminderFilter(due: .all)).count == 20)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int {
        lock.withLock { count }
    }

    func increment() {
        lock.withLock { count += 1 }
    }
}

struct ReminderStoreSyncTests {
    @Test func syncCandidatesIncludeOpenAndMapped() throws {
        let store = try Fixture.store()
        let open = try store.add(Fixture.draft("open", at: "2026-10-01 11:00"))
        let doneMapped = try store.add(Fixture.draft("done mapped", at: "2026-10-01 12:00"))
        let doneUnmapped = try store.add(Fixture.draft("done unmapped", at: "2026-10-01 13:00"))
        try store.markDone(doneMapped.id)
        try store.markDone(doneUnmapped.id)
        let mapping = CalendarMapping(reminderId: doneMapped.id, eventIdentifier: "ev", calendarId: "c", syncedHash: "h")
        try store.updateMappings(saving: [mapping], deleting: [])

        #expect(try store.syncCandidates().map(\.id) == [open.id, doneMapped.id])
        try store.updateMappings(saving: [], deleting: [doneMapped.id])
        #expect(try store.calendarMappings().isEmpty)
    }

    @Test func updateMappingsSavesAndDeletesInOneCall() throws {
        let store = try Fixture.store()
        let ids = try ["a", "b", "c"].map { try store.add(Fixture.draft($0, at: "2026-10-01 11:00")).id }
        func mapping(_ index: Int, _ hash: String) -> CalendarMapping {
            CalendarMapping(reminderId: ids[index], eventIdentifier: "ev\(index)", calendarId: "c", syncedHash: hash)
        }
        try store.updateMappings(saving: [mapping(0, "1"), mapping(1, "1")], deleting: [])
        try store.updateMappings(saving: [mapping(1, "2"), mapping(2, "1")], deleting: [ids[0], "missing"])

        let hashes = try Dictionary(uniqueKeysWithValues: store.calendarMappings().map { ($0.reminderId, $0.syncedHash) })
        #expect(hashes == [ids[1]: "2", ids[2]: "1"])
    }

    @Test func markDoneOnlyClosesAnOpenReminder() throws {
        let path = Fixture.temporaryDatabasePath()
        let store = try Fixture.store(path: path)
        let later = try Fixture.store(path: path, now: Fixture.now.addingTimeInterval(3600))
        let done = try store.add(Fixture.draft("done", at: "2026-10-02 09:00"))
        let first = try store.markDone(done.id)
        let deleted = try store.add(Fixture.draft("deleted", at: "2026-10-02 09:00"))
        try store.delete(deleted.id)
        #expect(first.doneAt == Fixture.now)
        #expect(try later.markDone(done.id) == first)
        #expect(try later.markDone(deleted.id).status == .deleted)
        #expect(try store.require(deleted.id).doneAt == nil)
    }

    @Test func restoreUndoesADelete() throws {
        let store = try Fixture.store()
        let open = try store.add(Fixture.draft("open", at: "2026-10-02 09:00"))
        try store.delete(open.id)
        let restored = try store.restore(open.id)
        #expect(restored.status == .open)
        #expect(restored.dueAt == open.dueAt && restored.notifiedAt == open.notifiedAt)
        #expect(throws: StoreError.invalid("\(open.id) is not deleted")) { try store.restore(open.id) }
        let closed = try store.add(Fixture.draft("closed", at: "2026-10-02 09:00"))
        let done = try store.markDone(closed.id)
        try store.delete(closed.id)
        let back = try store.restore(closed.id)
        #expect(back.status == .done && back.doneAt == done.doneAt)
        #expect(throws: StoreError.notFound("zzzzzz")) { try store.restore("zzzzzz") }
    }

    @Test func aNewDatabaseIsPrivateToItsOwner() throws {
        let path = Fixture.temporaryDatabasePath()
        let database = try TicklerDatabase(path: path)
        try database.pool.write { db in try db.execute(sql: "INSERT INTO setting (key, value) VALUES ('probe', '1')") }
        _ = try TicklerDatabase(path: path)
        func mode(_ file: String) throws -> Int? {
            try FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int
        }
        #expect(try mode((path as NSString).deletingLastPathComponent) == 0o700)
        for file in [path, path + "-wal", path + "-shm"] where FileManager.default.fileExists(atPath: file) {
            #expect(try mode(file) == 0o600)
        }
        #expect(try mode(path) == 0o600)
    }

    @Test func anExistingDirectoryKeepsItsMode() throws {
        let path = Fixture.temporaryDatabasePath()
        let directory = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(
            atPath: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o755]
        )
        _ = try TicklerDatabase(path: path)
        #expect(try FileManager.default.attributesOfItem(atPath: directory)[.posixPermissions] as? Int == 0o755)
    }

    @Test func theDoneListUsesItsIndex() throws {
        let store = try Fixture.store()
        let plan = try store.database.pool.read { db in
            try Row.fetchAll(
                db, sql: "EXPLAIN QUERY PLAN SELECT * FROM reminder WHERE status = 'done' ORDER BY doneAt DESC, createdAt LIMIT 100"
            ).map { $0["detail"] as String }.joined(separator: "\n")
        }
        #expect(plan.contains("reminder_on_status_doneAt"))
    }
}
