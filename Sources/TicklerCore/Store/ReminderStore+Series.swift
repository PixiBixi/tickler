import Foundation
import GRDB

/// What a caller provides to create a series: the rule, its first date and bound, and the template of every occurrence.
/// The template's `dueAt` is ignored; a series has no trigger and no deadline.
public struct SeriesDraft: Sendable {
    public var rule: SeriesRule
    public var anchorAt: Date
    public var until: Date?
    public var template: ReminderDraft

    public init(rule: SeriesRule, anchorAt: Date, until: Date?, template: ReminderDraft) {
        self.rule = rule
        self.anchorAt = anchorAt
        self.until = until
        self.template = template
    }
}

public extension ReminderStore {
    /// Inserts the series and its occurrences up to the horizon, in one transaction.
    @discardableResult
    func addSeries(_ draft: SeriesDraft) throws -> (series: Series, first: Reminder) {
        guard draft.template.trigger == nil else { throw StoreError.invalid("a repeating reminder cannot wait for an event") }
        guard draft.template.deadline == nil else { throw StoreError.invalid("a repeating reminder has no deadline") }
        try Self.requireStorable(draft.anchorAt, draft.until)
        if let until = draft.until, until < draft.anchorAt {
            throw StoreError.invalid("the end of the series is before its start")
        }
        let stamp = now()
        let calendar = calendar
        // The anchor is the first date the rule gives, so `anchorAt` and a `--for` bound start from a real occurrence.
        let anchor = SeriesGenerator.first(SeriesPattern(rule: draft.rule, anchor: draft.anchorAt), calendar: calendar) ?? draft.anchorAt
        let result = try database.pool.write { db -> (Series, Reminder) in
            var id = ReminderID.generate()
            while try Series.exists(db, key: id) {
                id = ReminderID.generate()
            }
            let template = draft.template
            let links = try String(decoding: JSONEncoder().encode(template.links), as: UTF8.self)
            let claudeArgs = try Self.storedClaudeArgs(template.claudeArgs)
            let resumePrompt = try Self.storedPrompt(template.resumePrompt)
            let series = Series(
                id: id, rule: draft.rule.canonical, anchorAt: anchor, until: draft.until, status: .active,
                title: template.title, notes: template.notes, links: links, sessionId: template.sessionId, cwd: template.cwd,
                resumePrompt: resumePrompt, autoRun: template.autoRun?.rawValue, fresh: template.fresh,
                durationMinutes: template.durationMinutes, fixed: template.fixed, generatedThrough: nil, createdAt: stamp, updatedAt: stamp,
                claudeArgs: claudeArgs
            )
            try series.insert(db)
            _ = try Self.topUp(db, now: stamp, calendar: calendar)
            guard let first = try Reminder.filter(Column("seriesId") == id).order(Column("occurrenceAt")).fetchOne(db) else {
                throw StoreError.invalid("the rule gives no date before the end of the series")
            }
            return try (Series.fetchOne(db, key: id) ?? series, first)
        }
        onChange()
        return (result.0, result.1)
    }

    /// Creates the occurrences each active series lacks up to its horizon, ends the bounded ones, then skips
    /// missed occurrences. True when it wrote anything.
    @discardableResult
    func topUpSeries() throws -> Bool {
        let stamp = now()
        let calendar = calendar
        let changed = try database.pool.write { db in try Self.topUp(db, now: stamp, calendar: calendar) }
        if changed {
            onChange()
        }
        return changed
    }

    func series(_ id: String) throws -> Series? {
        try database.pool.read { db in try Series.fetchOne(db, key: id) }
    }

    func series(for ids: Set<String>) throws -> [String: Series] {
        let found = try database.pool.read { db in try Series.filter(keys: ids).fetchAll(db) }
        return Dictionary(uniqueKeysWithValues: found.map { ($0.id, $0) })
    }

    /// The earliest open occurrence of the series.
    func nextOccurrence(of seriesId: String) throws -> Reminder? {
        try database.pool.read { db in
            try Reminder
                .filter(Column("seriesId") == seriesId && Column("status") == Reminder.Status.open.rawValue)
                .order(Column("occurrenceAt"))
                .fetchOne(db)
        }
    }

    func activeSeries() throws -> [Series] {
        try database.pool.read { db in
            try Series.filter(Column("status") == Series.Status.active.rawValue).order(Column("createdAt")).fetchAll(db)
        }
    }

    internal static func topUp(_ db: Database, now: Date, calendar: Calendar) throws -> Bool {
        var changed = false
        // An ended series past its bound comes from a bound edit made before `rewindToBound` existed.
        let candidates = Series.filter(
            Column("status") == Series.Status.active.rawValue
                || (Column("status") == Series.Status.ended.rawValue && Column("until") < Column("generatedThrough"))
        )
        for var series in try candidates.fetchAll(db) {
            if try rewindToBound(db, &series) {
                try series.update(db)
                changed = true
            }
            guard series.status == .active else { continue }
            changed = try generate(db, series, now: now, calendar: calendar) || changed
        }
        let seriesIds = try String.fetchAll(
            db, sql: "SELECT DISTINCT seriesId FROM reminder WHERE seriesId IS NOT NULL AND status = ?",
            arguments: [Reminder.Status.open.rawValue]
        )
        for id in seriesIds {
            changed = try skipMissed(db, seriesId: id, now: now) || changed
        }
        return changed
    }

    /// Inserts the missing occurrences of one series, in the caller's transaction with the `generatedThrough` it read.
    /// Of the dates already past only the latest gets a row: `skipMissed` would close the earlier ones at once.
    private static func generate(_ db: Database, _ series: Series, now: Date, calendar: Calendar) throws -> Bool {
        guard let pattern = series.pattern else { return false }
        let horizon = SeriesGenerator.horizon(rule: pattern.rule, anchor: pattern.anchor, now: now, calendar: calendar)
        let dates = SeriesGenerator.dates(pattern, after: series.generatedThrough, through: horizon, calendar: calendar)
        let ended = series.until.map { $0 <= horizon } ?? false
        guard !dates.isEmpty || ended else { return false }
        try Series.filter(Column("id") == series.id).updateAll(
            db,
            Column("generatedThrough").set(to: dates.last ?? series.generatedThrough),
            Column("status").set(to: (ended ? Series.Status.ended : series.status).rawValue),
            Column("updatedAt").set(to: now)
        )
        let wanted = dates.lastIndex { $0 <= now }.map { Array(dates[$0...]) } ?? dates
        let taken = try takenDates(db, series.id, wanted, calendar: calendar)
        for date in wanted where !taken.contains(where: { $0.wholeDay ? calendar.isDate($0.at, inSameDayAs: date) : $0.at == date }) {
            try insertOccurrence(db, of: series, at: date, now: now)
        }
        return true
    }

    /// What blocks a date: an occurrence still there at that exact time, or a whole day held by one done or edited
    /// (or deleted) on its own. Rows a series edit deleted block nothing, so a longer bound refills them.
    private static func takenDates(
        _ db: Database, _ seriesId: String, _ dates: [Date], calendar: Calendar
    ) throws -> [(at: Date, wholeDay: Bool)] {
        guard let first = dates.first, let last = dates.last,
              let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) else { return [] }
        let rows = try Row.fetchAll(
            db,
            sql: """
            SELECT occurrenceAt, (status = ? OR detached = 1) AS wholeDay FROM reminder
            WHERE seriesId = ? AND occurrenceAt >= ? AND occurrenceAt < ? AND (status != ? OR detached = 1)
            """,
            arguments: [
                Reminder.Status.done.rawValue, seriesId, calendar.startOfDay(for: first), end, Reminder.Status.deleted.rawValue,
            ]
        )
        return rows.map { (at: $0["occurrenceAt"], wholeDay: $0["wholeDay"]) }
    }

    /// Keeps `generatedThrough` within `until`: the dates past a shortened bound were deleted, so a longer one must
    /// create them again. It goes back to the last occurrence the bound keeps; an ended series with dates left reopens.
    internal static func rewindToBound(_ db: Database, _ series: inout Series) throws -> Bool {
        guard let until = series.until, let through = series.generatedThrough, through > until else { return false }
        series.generatedThrough = try Date.fetchOne(
            db,
            sql: "SELECT MAX(occurrenceAt) FROM reminder WHERE seriesId = ? AND occurrenceAt <= ? AND (status != ? OR detached = 1)",
            arguments: [series.id, until, Reminder.Status.deleted.rawValue]
        )
        if series.status == .ended, series.generatedThrough.map({ $0 < until }) ?? true {
            series.status = .active
        }
        return true
    }

    internal static func insertOccurrence(_ db: Database, of series: Series, at date: Date, now: Date) throws {
        var id = ReminderID.generate()
        while try Reminder.exists(db, key: id) {
            id = ReminderID.generate()
        }
        try occurrence(of: series, id: id, at: date, now: now).insert(db)
        for link in LinkExtractor.links(reminderId: id, notes: series.notes, explicit: series.explicitLinks) {
            try link.insert(db)
        }
    }

    /// The reminder an occurrence of the series is, built from its template.
    internal static func occurrence(of series: Series, id: String, at date: Date, now: Date) -> Reminder {
        Reminder(
            id: id, title: series.title, notes: series.notes, dueAt: date, originalDueAt: date, rescheduleCount: 0, status: .open,
            sessionId: series.sessionId, cwd: series.cwd, resumePrompt: series.resumePrompt,
            source: series.sessionId == nil ? .human : .claude, externalRef: nil, notifiedAt: nil, doneAt: nil,
            createdAt: now, updatedAt: now, autoRun: series.autoRun, fresh: series.fresh, durationMinutes: series.durationMinutes,
            fixed: series.fixed, notBefore: series.fixed ? nil : date, deadline: nil, seriesId: series.id, occurrenceAt: date,
            claudeArgs: series.claudeArgs
        )
    }

    /// Closes as skipped an open occurrence once a later occurrence of its series came due after its own time:
    /// a snoozed or placed one lives until the next occurrence after its new time. One with a background run in progress stays open.
    private static func skipMissed(_ db: Database, seriesId: String, now: Date) throws -> Bool {
        let open = try Reminder
            .filter(Column("seriesId") == seriesId && Column("status") == Reminder.Status.open.rawValue)
            .fetchAll(db)
        // Only the latest occurrence come due matters: one later than both times exists iff the latest is.
        guard let latest = try Date.fetchOne(
            db, sql: "SELECT MAX(occurrenceAt) FROM reminder WHERE seriesId = ? AND status != ? AND occurrenceAt <= ?",
            arguments: [seriesId, Reminder.Status.deleted.rawValue, now]
        ) else { return false }
        var changed = false
        for reminder in open where reminder.dueAt < now && latest > max(reminder.dueAt, reminder.occurrenceAt ?? reminder.dueAt) {
            let running = try AutoRun
                .filter(Column("reminderId") == reminder.id && Column("state") == AutoRun.State.running.rawValue)
                .fetchCount(db)
            guard running == 0 else { continue }
            let updated = try Reminder
                .filter(Column("id") == reminder.id && Column("status") == Reminder.Status.open.rawValue)
                .updateAll(
                    db,
                    Column("status").set(to: Reminder.Status.done.rawValue),
                    Column("skipped").set(to: true),
                    Column("doneAt").set(to: now),
                    Column("updatedAt").set(to: now)
                )
            changed = changed || updated > 0
        }
        return changed
    }
}
