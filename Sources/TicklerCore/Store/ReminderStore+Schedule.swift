import Foundation
import GRDB

public extension ReminderStore {
    /// One transaction. A row whose `dueAt` is not `from`, or that is no longer open, is skipped.
    /// `reason` nil writes the placement without a move row. `rescheduleCount` is never touched.
    /// `expecting` is the reminders the planner read: a row whose planning fields changed since is skipped.
    /// `alongside` runs in the same transaction, so readers see it with the placements (#117).
    @discardableResult
    func place(
        _ placements: [Placement],
        expecting: [String: Reminder] = [:],
        reason: (Placement) -> MoveReason?,
        alongside: (Database) throws -> Void = { _ in },
        at date: Date
    ) throws -> [ScheduleMove] {
        let (moves, wrote) = try database.pool.write { db in
            var inserted: [ScheduleMove] = []
            var wrote = false
            for placement in placements {
                guard var reminder = try Reminder.fetchOne(db, key: placement.reminderId),
                      reminder.status == .open, reminder.dueAt == placement.from,
                      expecting[placement.reminderId].map({ Self.sameDecision($0, reminder) }) ?? true else { continue }
                reminder = Self.placed(reminder, by: placement, at: date)
                try reminder.update(db)
                wrote = true
                guard let why = reason(placement) else { continue }
                let move = ScheduleMove(reminderId: placement.reminderId, from: placement.from, to: placement.to, reason: why, at: date)
                try inserted.append(move.inserted(db))
            }
            try alongside(db)
            return (inserted, wrote)
        }
        if wrote {
            onChange()
        }
        return moves
    }

    /// The row `place` writes; `ScheduleRunner` fingerprints the same result before the write.
    static func placed(_ reminder: Reminder, by placement: Placement, at date: Date) -> Reminder {
        var reminder = reminder
        // A row from an older CLI has no anchor: keep its original time so it cannot drift later.
        if reminder.notBefore == nil {
            reminder.notBefore = placement.from
        }
        reminder.dueAt = placement.to
        reminder.notifiedAt = nil
        reminder.updatedAt = date
        return reminder
    }

    private static func sameDecision(_ read: Reminder, _ current: Reminder) -> Bool {
        read.dueAt == current.dueAt && read.fixed == current.fixed && read.autoRun == current.autoRun
            && read.firedAt == current.firedAt && read.notBefore == current.notBefore
            && read.durationMinutes == current.durationMinutes && read.deadline == current.deadline
    }

    /// Replaces the busy copy and stamps its age, in one transaction. Unchanged intervals only restamp the age.
    /// Returns whether the intervals changed.
    @discardableResult
    func replaceBusy(_ intervals: [DateInterval], at date: Date) throws -> Bool {
        try database.pool.write { db in
            let wanted = Set(intervals)
            let changed = try Set(Self.busy(in: db)) != wanted
            if changed {
                try db.execute(sql: "DELETE FROM busyInterval")
                for interval in wanted {
                    try db.execute(
                        sql: #"INSERT INTO busyInterval ("start", "end") VALUES (?, ?)"#,
                        arguments: [interval.start, interval.end]
                    )
                }
            }
            try Self.setSetting(Self.busySnapshotKey, ISO8601DateFormatter().string(from: date), in: db)
            return changed
        }
    }

    func busy() throws -> [DateInterval] {
        try database.pool.read { db in try Self.busy(in: db) }
    }

    private static func busy(in db: Database) throws -> [DateInterval] {
        try Row.fetchAll(db, sql: #"SELECT "start", "end" FROM busyInterval ORDER BY "start", "end""#).map { row in
            DateInterval(start: row["start"], end: row["end"])
        }
    }

    func moves(since: Date, includeMigration: Bool = false) throws -> [ScheduleMove] {
        try database.pool.read { db in
            var request = ScheduleMove.filter(Column("at") >= since)
            if !includeMigration {
                request = request.filter(Column("reason") != MoveReason.migration.rawValue)
            }
            return try request.order(Column("at"), Column("id")).fetchAll(db)
        }
    }

    func markMovesSeen(reminderId: String) throws {
        try database.pool.write { db in
            try db.execute(sql: "UPDATE scheduleMove SET seen = 1 WHERE reminderId = ?", arguments: [reminderId])
        }
        onChange()
    }

    /// Unpinning is refused while auto-run or a fired trigger holds the time; see `edit`.
    @discardableResult
    func setFixed(_ id: String, _ fixed: Bool) throws -> Reminder {
        try edit(id, ReminderChanges(fixed: fixed))
    }

    /// Nil goes back to the app's default.
    @discardableResult
    func setAvailability(_ id: String, _ availability: Reminder.Availability?) throws -> Reminder {
        try edit(id, ReminderChanges(availability: .some(availability)))
    }

    @discardableResult
    func setDuration(_ id: String, minutes: Int) throws -> Reminder {
        try edit(id, ReminderChanges(durationMinutes: minutes))
    }

    @discardableResult
    func setDeadline(_ id: String, _ deadline: Date?) throws -> Reminder {
        try edit(id, ReminderChanges(deadline: .some(deadline)))
    }

    /// Returns only the conflicts never recorded before (key: reminder, start, end).
    func recordConflicts(_ conflicts: [ScheduleConflict], at date: Date) throws -> [ScheduleConflict] {
        try database.pool.write { db in
            try conflicts.filter { conflict in
                let before = db.totalChangesCount
                try db.execute(
                    sql: #"INSERT OR IGNORE INTO scheduleConflict (reminderId, "start", "end", at) VALUES (?, ?, ?, ?)"#,
                    arguments: [conflict.reminderId, conflict.interval.start, conflict.interval.end, date]
                )
                return db.totalChangesCount > before
            }
        }
    }

    /// Deletes the schedule logs and runs older than `cutoff`, keeping what is still read: unseen moves, conflicts that
    /// have not ended, a running run, and the last run of each open reminder or of those in the done list the app shows.
    static func pruneScheduleLogs(olderThan cutoff: Date, in db: Database) throws {
        try db.execute(sql: "DELETE FROM scheduleMove WHERE seen = 1 AND at < ?", arguments: [cutoff])
        try db.execute(sql: #"DELETE FROM scheduleConflict WHERE "end" < ?"#, arguments: [cutoff])
        try db.execute(
            sql: """
            DELETE FROM run WHERE startedAt < :cutoff AND state != 'running' AND rowid NOT IN (
                SELECT (SELECT r.rowid FROM run r WHERE r.reminderId = listed.id ORDER BY r.startedAt DESC, r.rowid DESC LIMIT 1)
                FROM (
                    SELECT id FROM reminder WHERE status = 'open'
                    UNION
                    SELECT id FROM (SELECT id FROM reminder WHERE status = 'done' ORDER BY doneAt DESC, createdAt LIMIT :shown)
                ) AS listed
                WHERE EXISTS (SELECT 1 FROM run r WHERE r.reminderId = listed.id)
            )
            """,
            arguments: ["cutoff": cutoff, "shown": shownDoneLimit]
        )
    }

    /// Drops the soft-deleted rows last touched before `cutoff`. Kept: a row the calendar sync still has an event to
    /// remove for, an import (it must stay imported) and an occurrence deleted on its own, which holds its series date.
    static func purgeDeleted(olderThan cutoff: Date, in db: Database) throws {
        try db.execute(
            sql: """
            DELETE FROM reminder WHERE status = ? AND updatedAt < ? AND externalRef IS NULL
                AND (seriesId IS NULL OR detached = 0)
                AND NOT EXISTS (SELECT 1 FROM calendarEvent WHERE calendarEvent.reminderId = reminder.id)
            """,
            arguments: [Reminder.Status.deleted.rawValue, cutoff]
        )
    }
}
