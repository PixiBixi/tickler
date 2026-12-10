import Foundation
import GRDB
import Testing
@testable import TicklerCore

struct SeriesStoreTests {
    @Test func migratesFromV8WithNoSeries() throws {
        let path = Fixture.temporaryDatabasePath()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        let queue = try DatabaseQueue(path: path)
        try TicklerDatabase.migrator.migrate(queue, upTo: "v8-schedule-log-index")
        try queue.write { db in
            try db.execute(sql: """
            INSERT INTO reminder (id, title, notes, dueAt, originalDueAt, rescheduleCount, status, source, createdAt, updatedAt)
            VALUES ('abc234', 'old', '', '2026-10-02 08:00:00.000', '2026-10-02 08:00:00.000', 0, 'open', 'claude',
                    '2026-10-01 08:00:00.000', '2026-10-01 08:00:00.000')
            """)
        }
        try queue.close()
        let old = try Fixture.store(path: path).require("abc234")
        #expect(old.seriesId == nil)
        #expect(old.occurrenceAt == nil)
        #expect(old.detached == false)
        #expect(old.skipped == false)
    }

    @Test func seriesRoundTrips() throws {
        let store = try Fixture.store()
        let series = Series(
            id: "ser234", rule: "mon,thu", anchorAt: Fixture.date("2026-10-05 09:45"), until: nil, status: .active,
            title: "Revue IRM", notes: "", links: "[]", sessionId: nil, cwd: "/tmp/p", resumePrompt: "go", autoRun: "read",
            fresh: true, durationMinutes: 15, fixed: true, generatedThrough: nil, createdAt: Fixture.now, updatedAt: Fixture.now
        )
        try store.database.pool.write { db in try series.insert(db) }
        let read = try store.database.pool.read { db in try Series.fetchOne(db, key: "ser234") }
        #expect(read == series)
        #expect(read?.parsedRule == .weekdays([2, 5]))
    }

    @Test func rescheduleReopensSkipped() throws {
        let store = try Fixture.store()
        let added = try store.add(Fixture.draft("x", at: "2026-10-01 09:00"))
        try store.database.pool.write { db in
            try db.execute(
                sql: "UPDATE reminder SET status = 'done', skipped = 1, doneAt = ? WHERE id = ?",
                arguments: [Fixture.now, added.id]
            )
        }
        let reopened = try store.reschedule(added.id, to: Fixture.date("2026-10-02 09:00"))
        #expect(reopened.status == .open)
        #expect(reopened.skipped == false)
        #expect(reopened.doneAt == nil)
    }
}
