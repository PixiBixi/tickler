import Foundation
import GRDB

/// A change to a series: its rule, its time (a new anchor), its bound (`.some(nil)` removes it) and its template.
/// The template takes title, notes, resume prompt, auto-run, fresh, fixed, duration and claude flags; a date, trigger or deadline is
/// refused.
public struct SeriesChanges: Sendable {
    public var rule: SeriesRule?
    public var anchorAt: Date?
    public var until: Date??
    public var template: ReminderChanges

    public init(rule: SeriesRule? = nil, anchorAt: Date? = nil, until: Date?? = nil, template: ReminderChanges = ReminderChanges()) {
        self.rule = rule
        self.anchorAt = anchorAt
        self.until = until
        self.template = template
    }
}

public extension ReminderStore {
    /// The series of a reminder id, or the id itself when it names a series.
    func seriesId(forReminderOrSeries id: String) throws -> String {
        try database.pool.read { db in
            if try Series.exists(db, key: id) {
                return id
            }
            guard let reminder = try Reminder.fetchOne(db, key: id) else { throw StoreError.notFound(id) }
            guard let seriesId = reminder.seriesId else { throw StoreError.invalid("\(id) does not repeat") }
            return seriesId
        }
    }

    /// Changes the series, then its future open occurrences that were not edited on their own.
    /// A new rule or time replaces them from the next match after now; other changes rewrite them in place.
    @discardableResult
    func editSeries(_ id: String, _ changes: SeriesChanges) throws -> Series {
        let template = changes.template
        guard template.dueAt == nil, template.trigger == nil, template.deadline == nil else {
            throw StoreError.invalid("a series edit takes no date, trigger or deadline")
        }
        try Self.requireStorable(changes.anchorAt, changes.until.flatMap(\.self))
        let stamp = now()
        let calendar = calendar
        let saved = try database.pool.write { db -> Series in
            guard var series = try Series.fetchOne(db, key: id) else { throw StoreError.notFound(id) }
            guard series.status != .stopped else { throw StoreError.invalid("series \(id) is stopped") }
            // The template must pass the checks a one-occurrence edit runs (prompt and folder for auto-run, duration, fixed).
            _ = try Self.applying(template, to: Self.occurrence(of: series, id: id, at: series.anchorAt, now: stamp))
            try Self.applyTemplate(template, to: &series)
            if let until = changes.until {
                series.until = until
            }
            let future = Self.futureOccurrences(of: id, after: stamp)
            if changes.rule != nil || changes.anchorAt != nil {
                try Self.replan(&series, changes, now: stamp, calendar: calendar)
                try Self.softDelete(future, db: db, now: stamp)
            } else {
                try Self.rewrite(
                    future,
                    from: series,
                    resetPlacement: template.fixed != nil || template.durationMinutes != nil,
                    db: db,
                    now: stamp
                )
                if let until = series.until {
                    try Self.softDelete(future.filter(Column("occurrenceAt") > until), db: db, now: stamp)
                }
            }
            _ = try Self.rewindToBound(db, &series)
            if series.status == .ended, series.until.map({ $0 > (series.generatedThrough ?? series.anchorAt) }) ?? true {
                series.status = .active
            }
            series.updatedAt = stamp
            try series.update(db)
            _ = try Self.topUp(db, now: stamp, calendar: calendar)
            return try Series.fetchOne(db, key: id) ?? series
        }
        onChange()
        return saved
    }

    /// Stops generating and removes the future open occurrences that were not edited on their own; the rest stays.
    func stopSeries(_ id: String) throws {
        let stamp = now()
        try database.pool.write { db in
            guard var series = try Series.fetchOne(db, key: id) else { throw StoreError.notFound(id) }
            series.status = .stopped
            series.updatedAt = stamp
            try series.update(db)
            try Self.softDelete(Self.futureOccurrences(of: id, after: stamp), db: db, now: stamp)
        }
        onChange()
    }

    private static func futureOccurrences(of seriesId: String, after now: Date) -> QueryInterfaceRequest<Reminder> {
        Reminder.filter(
            Column("seriesId") == seriesId && Column("status") == Reminder.Status.open.rawValue
                && Column("detached") == false && Column("occurrenceAt") > now
        )
    }

    /// Soft delete, as `delete` does: the calendar sync removes their events.
    private static func softDelete(_ request: QueryInterfaceRequest<Reminder>, db: Database, now: Date) throws {
        try request.updateAll(db, Column("status").set(to: Reminder.Status.deleted.rawValue), Column("updatedAt").set(to: now))
    }

    private static func applyTemplate(_ changes: ReminderChanges, to series: inout Series) throws {
        if let title = changes.title {
            series.title = title
        }
        if let notes = changes.notes {
            series.notes = notes
        }
        if let prompt = changes.resumePrompt {
            series.resumePrompt = try storedPrompt(prompt)
        }
        if let autoRun = changes.autoRun {
            series.autoRun = autoRun?.rawValue
        }
        if let fresh = changes.fresh {
            series.fresh = fresh
        }
        if let fixed = changes.fixed {
            series.fixed = fixed
        }
        if let minutes = changes.durationMinutes {
            series.durationMinutes = minutes
        }
        if let claudeArgs = changes.claudeArgs {
            series.claudeArgs = try storedClaudeArgs(claudeArgs)
        }
    }

    /// New rule: the anchor becomes the first match after now, and generation restarts from it.
    /// New time alone: the anchor keeps its day and generation restarts after now.
    private static func replan(_ series: inout Series, _ changes: SeriesChanges, now: Date, calendar: Calendar) throws {
        guard let rule = changes.rule ?? series.parsedRule else { throw StoreError.invalid("series \(series.id) has no valid rule") }
        // `--at` alone keeps the anchor's day: moving it to the next (clamped) match would turn a 31st into a 28th for good.
        if let at = changes.anchorAt, changes.rule == nil {
            series.anchorAt = Self.time(of: at, on: series.anchorAt, calendar: calendar)
            series.generatedThrough = series.anchorAt > now ? nil : now
            return
        }
        let base = changes.anchorAt ?? series.anchorAt
        let far = calendar.date(byAdding: .year, value: 2, to: max(now, base))!
        let start = base > now ? nil : now
        guard let anchor = SeriesGenerator.dates(SeriesPattern(rule: rule, anchor: base), after: start, through: far, calendar: calendar)
            .first
        else { throw StoreError.invalid("the rule gives no date") }
        series.rule = rule.canonical
        series.anchorAt = anchor
        series.generatedThrough = nil
    }

    private static func time(of source: Date, on day: Date, calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: source)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day) ?? source
    }

    private static func rewrite(
        _ request: QueryInterfaceRequest<Reminder>, from series: Series, resetPlacement: Bool, db: Database, now: Date
    ) throws {
        for var reminder in try request.fetchAll(db) {
            let notesChanged = reminder.notes != series.notes
            reminder.title = series.title
            reminder.notes = series.notes
            reminder.resumePrompt = series.resumePrompt
            reminder.autoRun = series.autoRun
            reminder.fresh = series.fresh
            reminder.fixed = series.fixed
            reminder.durationMinutes = series.durationMinutes
            reminder.claudeArgs = series.claudeArgs
            if resetPlacement, let occurrence = reminder.occurrenceAt {
                reminder.dueAt = occurrence
                reminder.notBefore = series.fixed ? nil : occurrence
                reminder.notifiedAt = nil
            }
            reminder.updatedAt = now
            try reminder.update(db)
            if notesChanged {
                try ReminderLink.filter(Column("reminderId") == reminder.id).deleteAll(db)
                for link in LinkExtractor.links(reminderId: reminder.id, notes: series.notes, explicit: series.explicitLinks) {
                    try link.insert(db)
                }
            }
        }
    }
}
