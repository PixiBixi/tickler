import Foundation
import GRDB
import Testing
@testable import TicklerCore

/// #118: old schedule and run rows go, whatever something still reads stays.
struct ScheduleLogPruneTests {
    private let cutoff = Fixture.now.addingTimeInterval(-90 * 86400)
    private let old = Fixture.now.addingTimeInterval(-120 * 86400)
    private let older = Fixture.now.addingTimeInterval(-150 * 86400)

    private func reminder(_ store: ReminderStore, _ title: String = "r") throws -> Reminder {
        try store.add(Fixture.draft(title, at: "2026-10-06 09:30"))
    }

    private func finishedRun(_ store: ReminderStore, _ id: String, at date: Date) throws -> String {
        let run = try #require(try store.startRun(id, at: date))
        let result = RunResult(
            state: .succeeded, verdict: .ok, headline: "ok", figures: [], nextStep: nil,
            output: "out", error: nil, sessionId: nil, denials: 0, costUsd: nil, durationMs: 1
        )
        _ = try store.finishRun(run.id, result, at: date)
        return run.id
    }

    private func runIds(_ store: ReminderStore) throws -> Set<String> {
        try store.database.pool.read { db in try Set(String.fetchAll(db, sql: "SELECT id FROM run")) }
    }

    private func move(_ id: String, at date: Date, seen: Bool) -> ScheduleMove {
        ScheduleMove(reminderId: id, from: date, to: date.addingTimeInterval(3600), reason: .meeting, at: date, seen: seen)
    }

    @Test func keepsTheLastRunOfListedRemindersOnly() throws {
        let store = try Fixture.store()
        let open = try reminder(store)
        let done = try reminder(store)
        try store.markDone(done.id)
        let hidden = try reminder(store)
        try store.markDone(hidden.id)
        // 100 more recent done reminders push `hidden` out of the list the app shows.
        for index in 0 ..< ReminderStore.shownDoneLimit {
            try store.markDone(store.add(Fixture.draft("d\(index)", at: "2026-10-06 09:30")).id)
        }
        try store.database.pool.write { db in
            try db.execute(sql: "UPDATE reminder SET doneAt = ? WHERE id = ?", arguments: [old, hidden.id])
        }
        let keptOpen = try finishedRun(store, open.id, at: old)
        let droppedOpen = try finishedRun(store, open.id, at: older)
        let keptDone = try finishedRun(store, done.id, at: old)
        let droppedHidden = try finishedRun(store, hidden.id, at: old)
        let recent = try finishedRun(store, hidden.id, at: Fixture.now)
        let running = try #require(try store.startRun(done.id, at: older)).id
        try store.database.pool.write { db in try ReminderStore.pruneScheduleLogs(olderThan: cutoff, in: db) }
        let left = try runIds(store)
        #expect(left == [keptOpen, keptDone, recent, running])
        #expect(!left.contains(droppedOpen) && !left.contains(droppedHidden))
        #expect(try store.lastRuns(for: [open.id, done.id])[open.id]?.id == keptOpen)
    }

    @Test func keepsUnseenMovesAndRecentOnes() throws {
        let store = try Fixture.store()
        let created = try reminder(store)
        try store.database.pool.write { db in
            _ = try move(created.id, at: old, seen: true).inserted(db)
            _ = try move(created.id, at: old, seen: false).inserted(db)
            _ = try move(created.id, at: Fixture.now, seen: true).inserted(db)
        }
        try store.database.pool.write { db in try ReminderStore.pruneScheduleLogs(olderThan: cutoff, in: db) }
        let left = try store.database.pool.read { db in try ScheduleMove.fetchAll(db) }
        #expect(left.count == 2)
        #expect(left.contains { !$0.seen && $0.at == old })
        #expect(left.contains { $0.seen && $0.at == Fixture.now })
    }

    @Test func keepsConflictsThatHaveNotEnded() throws {
        let store = try Fixture.store()
        let created = try reminder(store)
        let ended = DateInterval(start: old, end: old.addingTimeInterval(3600))
        let running = DateInterval(start: old, end: Fixture.now.addingTimeInterval(3600))
        _ = try store.recordConflicts(
            [ScheduleConflict(reminderId: created.id, interval: ended), ScheduleConflict(reminderId: created.id, interval: running)],
            at: old
        )
        try store.database.pool.write { db in try ReminderStore.pruneScheduleLogs(olderThan: cutoff, in: db) }
        let kept = try store.database.pool.read { db in try String.fetchAll(
            db,
            sql: #"SELECT reminderId FROM scheduleConflict WHERE "end" > ?"#,
            arguments: [Fixture.now]
        ) }
        #expect(kept == [created.id])
        let count = try store.database.pool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM scheduleConflict") }
        #expect(count == 1)
    }

    @Test func fullRunPrunesAndTouchedRunDoesNot() throws {
        let store = try Fixture.store()
        let created = try reminder(store)
        try store.database.pool.write { db in _ = try move(created.id, at: old, seen: true).inserted(db) }
        let moveCount = { try store.database.pool.read { db in try ScheduleMove.fetchCount(db) } }
        // No calendar copy: the run only places the touched reminder.
        _ = try ScheduleRunner.run(store: store, now: Fixture.now, calendar: Fixture.calendar, cause: .routine, touched: created.id)
        #expect(try moveCount() == 1)
        try store.replaceBusy([], at: Fixture.now.addingTimeInterval(-60))
        _ = try ScheduleRunner.run(store: store, now: Fixture.now, calendar: Fixture.calendar, cause: .routine)
        #expect(try moveCount() == 0)
    }

    private func deletedLongAgo(_ store: ReminderStore, _ id: String, extra: String = "") throws {
        try store.delete(id)
        try store.database.pool.write { db in
            try db.execute(sql: "UPDATE reminder SET updatedAt = ?\(extra) WHERE id = ?", arguments: [old, id])
        }
    }

    @Test func purgesOldDeletedRowsNothingStillNeeds() throws {
        let store = try Fixture.store()
        let gone = try reminder(store, "gone")
        let recent = try reminder(store, "recent")
        let mapped = try reminder(store, "mapped")
        let imported = try reminder(store, "imported")
        let open = try reminder(store, "open")
        let done = try reminder(store, "done")
        try store.markDone(done.id)
        let (series, first) = try store.addSeries(SeriesStoreTests.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let editedAway = try #require(try store.database.pool.read { db in
            try Reminder.filter(Column("seriesId") == series.id && Column("id") != first.id).fetchOne(db)
        })
        try deletedLongAgo(store, gone.id)
        try store.delete(recent.id)
        try deletedLongAgo(store, mapped.id)
        try store.updateMappings(
            saving: [CalendarMapping(reminderId: mapped.id, eventIdentifier: "ev", calendarId: "c", syncedHash: "h")], deleting: []
        )
        try deletedLongAgo(store, imported.id, extra: ", externalRef = 'apple:1'")
        try deletedLongAgo(store, first.id)
        // What a series edit deletes holds no date: it is not detached.
        try deletedLongAgo(store, editedAway.id, extra: ", detached = 0")
        try store.database.pool.write { db in
            try db.execute(sql: "UPDATE reminder SET updatedAt = ? WHERE id IN (?, ?)", arguments: [old, open.id, done.id])
            try ReminderStore.purgeDeleted(olderThan: cutoff, in: db)
        }
        let left = try store.database.pool.read { db in try Set(String.fetchAll(db, sql: "SELECT id FROM reminder")) }
        #expect(!left.contains(gone.id) && !left.contains(editedAway.id))
        #expect(left.isSuperset(of: [recent.id, mapped.id, imported.id, first.id, open.id, done.id]))
    }

    @Test func fullRunPurgesDeletedRows() throws {
        let store = try Fixture.store()
        let gone = try reminder(store)
        try deletedLongAgo(store, gone.id)
        try store.replaceBusy([], at: Fixture.now.addingTimeInterval(-60))
        _ = try ScheduleRunner.run(store: store, now: Fixture.now, calendar: Fixture.calendar, cause: .routine)
        #expect(try store.get(gone.id) == nil)
    }

    @Test func indexesTheConflictEnd() throws {
        let store = try Fixture.store()
        let plan = try store.database.pool.read { db in
            try Row.fetchAll(db, sql: #"EXPLAIN QUERY PLAN SELECT reminderId FROM scheduleConflict WHERE "end" > 0"#)
                .map { $0["detail"] as String }
        }
        #expect(plan.contains { $0.contains("USING") && $0.contains("INDEX") && $0.contains("end") })
    }

    @Test func indexAddsToAnOlderFile() throws {
        let path = Fixture.temporaryDatabasePath()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        let queue = try DatabaseQueue(path: path)
        try TicklerDatabase.migrator.migrate(queue, upTo: "v6-schedule")
        try queue.close()
        let store = try Fixture.store(path: path)
        #expect(try store.lastRuns(for: []).isEmpty)
    }
}
