import Foundation
import GRDB
import os

public enum StoreError: Error, Equatable, CustomStringConvertible {
    case notFound(String)
    case autoRunNeedsPrompt
    case autoRunNeedsFolder
    case invalid(String)

    public var description: String {
        switch self {
        case let .notFound(id): "no reminder with id \(id)"
        case .autoRunNeedsPrompt: "auto-run needs a resume prompt"
        case .autoRunNeedsFolder: "auto-run needs a session folder"
        case let .invalid(message): message
        }
    }
}

/// Every read and write of reminders goes through here, from the CLI and from the app.
public final class ReminderStore: Sendable {
    /// Done reminders the app lists; `pruneScheduleLogs` keeps the last run of each.
    public static let shownDoneLimit = 100

    public let database: TicklerDatabase
    let calendar: Calendar
    let now: @Sendable () -> Date
    let onChange: @Sendable () -> Void

    public init(
        database: TicklerDatabase,
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = { Date() },
        onChange: @escaping @Sendable () -> Void = { ChangeNotifier.post() }
    ) {
        self.database = database
        self.calendar = calendar
        self.now = now
        self.onChange = onChange
    }

    /// Runs `body` on a store that holds its changes, then posts one if it wrote, even when `body` throws.
    /// #105: an add and its placement post once, after the placement, or the app replans the reminder as an old one.
    public func batchingChanges<T>(_ body: (ReminderStore) throws -> T) rethrows -> T {
        let wrote = OSAllocatedUnfairLock(initialState: false)
        let held = ReminderStore(database: database, calendar: calendar, now: now, onChange: { wrote.withLock { $0 = true } })
        defer {
            if wrote.withLock({ $0 }) {
                onChange()
            }
        }
        return try body(held)
    }

    // MARK: Reads

    public func get(_ id: String) throws -> Reminder? {
        try database.pool.read { db in try Reminder.fetchOne(db, key: id) }
    }

    public func require(_ id: String) throws -> Reminder {
        guard let reminder = try get(id) else { throw StoreError.notFound(id) }
        return reminder
    }

    /// Any status: a deleted import still counts as imported.
    public func find(externalRef: String) throws -> Reminder? {
        try database.pool.read { db in try Reminder.filter(Column("externalRef") == externalRef).fetchOne(db) }
    }

    public func links(for id: String) throws -> [ReminderLink] {
        try database.pool.read { db in
            try ReminderLink.filter(Column("reminderId") == id).order(Column("position")).fetchAll(db)
        }
    }

    public func links(for ids: [String]) throws -> [String: [ReminderLink]] {
        let all = try database.pool.read { db in
            try ReminderLink.filter(ids.contains(Column("reminderId"))).order(Column("position")).fetchAll(db)
        }
        return Dictionary(grouping: all, by: \.reminderId)
    }

    public func list(_ filter: ReminderFilter) throws -> [Reminder] {
        let current = now()
        var request = Reminder.filter(Column("status") == filter.status.rawValue)
        switch filter.due {
        case .all:
            break
        case .overdue:
            request = request.filter(Column("dueAt") < current)
        case .today:
            let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: current))!
            request = request.filter(Column("dueAt") < startOfTomorrow)
        case .week:
            request = request.filter(Column("dueAt") < current.addingTimeInterval(7 * 86400))
        }
        let order = filter.status == .done ? Column("doneAt").desc : Column("dueAt").asc
        request = request.order(order, Column("createdAt"))
        // The project is derived from cwd in Swift, so the SQL LIMIT only applies without it.
        if filter.project == nil, let limit = filter.limit {
            request = request.limit(limit)
        }
        let reminders = try database.pool.read { db in try request.fetchAll(db) }
        guard let project = filter.project else { return reminders }
        let matching = reminders.filter { $0.project == project }
        return filter.limit.map { Array(matching.prefix($0)) } ?? matching
    }

    // MARK: Writes

    @discardableResult
    public func add(_ draft: ReminderDraft) throws -> Reminder {
        let stamp = now()
        try Self.requireStorable(draft.dueAt, draft.notBefore, draft.deadline)
        let claudeArgs = try Self.storedClaudeArgs(draft.claudeArgs)
        let resumePrompt = try Self.storedPrompt(draft.resumePrompt)
        let reminder = try database.pool.write { db in
            var id = ReminderID.generate()
            while try Reminder.exists(db, key: id) {
                id = ReminderID.generate()
            }
            let reminder = Reminder(
                id: id, title: draft.title, notes: draft.notes, dueAt: draft.dueAt, originalDueAt: draft.dueAt,
                rescheduleCount: 0, status: .open, sessionId: draft.sessionId, cwd: draft.cwd,
                resumePrompt: resumePrompt, source: draft.source,
                externalRef: draft.externalRef, notifiedAt: nil, doneAt: nil, createdAt: stamp, updatedAt: stamp,
                trigger: draft.trigger?.rawValue, autoRun: draft.autoRun?.rawValue, fresh: draft.fresh,
                durationMinutes: draft.durationMinutes, fixed: draft.fixed, notBefore: draft.notBefore,
                deadline: draft.deadline, availability: draft.availability, claudeArgs: claudeArgs
            )
            try reminder.insert(db)
            for link in LinkExtractor.links(reminderId: id, notes: draft.notes, explicit: draft.links) {
                try link.insert(db)
            }
            return reminder
        }
        onChange()
        return reminder
    }

    /// Closes an open reminder. Any other row comes back untouched, checked in the write: one already done keeps
    /// its `doneAt`, a deleted one stays deleted.
    @discardableResult
    public func markDone(_ id: String) throws -> Reminder {
        try mutate(id, onlyIf: { $0.status == .open }, Self.close)
    }

    /// Records that a link was seen unfinished. `updatedAt` stays: nothing the user sees changed.
    @discardableResult
    public func armAutoClose(_ id: String, evaluated links: [ReminderLink]) throws -> Bool {
        let stamp = now()
        let changed = try database.pool.write { db -> Bool in
            guard let reminder = try Reminder.fetchOne(db, key: id), AutoCloseEvaluator.isEligible(reminder),
                  reminder.autoCloseArmedAt == nil, try Self.holds(db, id, links)
            else { return false }
            return try Reminder.filter(Column("id") == id).updateAll(db, Column("autoCloseArmedAt").set(to: stamp)) > 0
        }
        if changed {
            onChange()
        }
        return changed
    }

    /// Closes a reminder whose links finished, only if it may still close and holds the links that were evaluated.
    @discardableResult
    public func autoClose(_ id: String, evaluated links: [ReminderLink]) throws -> Bool {
        let stamp = now()
        let changed = try database.pool.write { db -> Bool in
            guard var reminder = try Reminder.fetchOne(db, key: id), AutoCloseEvaluator.canClose(reminder),
                  try Self.holds(db, id, links)
            else { return false }
            Self.close(&reminder, at: stamp)
            reminder.autoClosedAt = stamp
            reminder.updatedAt = stamp
            try reminder.update(db)
            return true
        }
        if changed {
            onChange()
        }
        return changed
    }

    private static func holds(_ db: Database, _ id: String, _ links: [ReminderLink]) throws -> Bool {
        let current = try ReminderLink.filter(Column("reminderId") == id).fetchAll(db)
        return Set(current.map(\.url)) == Set(links.map(\.url))
    }

    private static func close(_ reminder: inout Reminder, at stamp: Date) {
        reminder.status = .done
        reminder.doneAt = stamp
    }

    /// Moves the due date, even to the same one; see `rescheduled`.
    @discardableResult
    public func reschedule(_ id: String, to dueAt: Date) throws -> Reminder {
        try Self.requireStorable(dueAt)
        return try mutate(id) { reminder, _ in Self.rescheduled(&reminder, to: dueAt) }
    }

    /// Edits title and notes; a changed date is a reschedule. Notes rebuild the links, explicit ones stay.
    /// `resumePrompt`: nil leaves it, an empty string clears it.
    @discardableResult
    public func update(
        _ id: String,
        title: String? = nil,
        notes: String? = nil,
        dueAt: Date? = nil,
        resumePrompt: String? = nil
    ) throws -> Reminder {
        try edit(id, ReminderChanges(title: title, notes: notes, dueAt: dueAt, resumePrompt: resumePrompt))
    }

    /// The column value of typed claude flags, checked against the allowlist; nil when none.
    public static func storedClaudeArgs(_ entries: [String]) throws -> String? {
        do {
            return try ClaudeArgs.encode(ClaudeArgs.canonical(entries))
        } catch {
            throw StoreError.invalid("--claude-arg: \(error)")
        }
    }

    /// Refuses a date past `StorableDate.latest` before any write: the row could never be read back.
    static func requireStorable(_ dates: Date?...) throws {
        guard dates.allSatisfy({ $0.map(StorableDate.contains) ?? true }) else {
            throw StoreError.invalid("the date is too far in the future (after year 9998)")
        }
    }

    /// Far above any real prompt, and below what a terminal, an argv or a `claude://` link carries.
    public static let maxPromptScalars = 8000

    /// `normalized`, refused when too long: a cut prompt would run half an instruction.
    public static func storedPrompt(_ prompt: String?) throws -> String? {
        let line = normalized(prompt)
        guard (line?.unicodeScalars.count ?? 0) <= maxPromptScalars else {
            throw StoreError.invalid("the prompt is too long (more than \(maxPromptScalars) characters): put the detail in a file it names")
        }
        return line
    }

    /// One line, no control or format characters, trimmed; nothing left means no prompt.
    /// It is typed into Claude Code, so a leading `/` or `!` (slash command, bash mode) gets a `Resume: ` prefix.
    public static func normalized(_ prompt: String?) -> String? {
        let joined = (prompt ?? "").split(whereSeparator: \.isNewline).joined(separator: " ")
        let kept = joined.unicodeScalars.filter { $0.properties.generalCategory != .control && $0.properties.generalCategory != .format }
        let line = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return nil }
        return line.hasPrefix("/") || line.hasPrefix("!") ? "Resume: " + line : line
    }

    /// Soft delete: the row stays for the calendar sync to clean up its event.
    /// A deleted occurrence is detached: it tells the user's deletion from the ones a series edit makes, which may be refilled.
    public func delete(_ id: String) throws {
        try mutate(id) { reminder, _ in
            reminder.status = .deleted
            reminder.detached = reminder.seriesId != nil
        }
    }

    /// Undoes `delete`: the reminder is open again, or done if it was closed before, and nothing else changes.
    @discardableResult
    public func restore(_ id: String) throws -> Reminder {
        let current = try require(id)
        guard current.status == .deleted else { throw StoreError.invalid("\(id) is not deleted") }
        return try mutate(id, onlyIf: { $0.status == .deleted }, { reminder, _ in
            reminder.status = reminder.doneAt == nil ? .open : .done
        })
    }

    /// Sets, replaces or (nil) removes the trigger. A new trigger forgets the previous firing.
    @discardableResult
    public func setTrigger(_ id: String, _ trigger: Trigger?) throws -> Reminder {
        try edit(id, ReminderChanges(trigger: .some(trigger)))
    }

    /// Sets or (nil) removes the background run. A mode needs a resume prompt and a session folder to run in.
    @discardableResult
    public func setAutoRun(_ id: String, _ mode: AutoRunMode?) throws -> Reminder {
        try edit(id, ReminderChanges(autoRun: .some(mode)))
    }

    /// Makes a waiting reminder due at `date`. Only an open reminder still waiting for `trigger` changes, so a second firing
    /// or a trigger replaced meanwhile is a no-op.
    /// Not a reschedule: `rescheduleCount` and `originalDueAt` stay.
    @discardableResult
    public func fire(_ id: String, expected trigger: Trigger, reason: String, at date: Date) throws -> Bool {
        let stamp = now()
        let changed = try database.pool.write { db in
            try Reminder
                .filter(Column("id") == id && Column("status") == Reminder.Status.open.rawValue && Column("trigger") == trigger.rawValue)
                .updateAll(
                    db,
                    Column("dueAt").set(to: date),
                    Column("notifiedAt").set(to: nil),
                    Column("trigger").set(to: nil),
                    Column("firedAt").set(to: date),
                    Column("firedReason").set(to: reason),
                    Column("updatedAt").set(to: stamp)
                )
        }
        if changed > 0 {
            onChange()
        }
        return changed > 0
    }

    /// Records that these reminders were notified, as read when the decision was made: one rescheduled, snoozed, fired
    /// or closed since keeps `notifiedAt` empty, so its new time still gets a notification and a catch-up.
    public func markNotified(_ reminders: [Reminder], at date: Date) throws {
        guard !reminders.isEmpty else { return }
        try database.pool.write { db in
            for reminder in reminders {
                _ = try Reminder
                    .filter(
                        Column("id") == reminder.id && Column("dueAt") == reminder.dueAt
                            && Column("status") == Reminder.Status.open.rawValue
                    )
                    .updateAll(db, Column("notifiedAt").set(to: date))
            }
        }
    }

    // MARK: Runs

    public func runs(for id: String) throws -> [AutoRun] {
        try database.pool.read { db in
            try AutoRun.filter(Column("reminderId") == id).order(Column("startedAt").desc, Column("rowid").desc).fetchAll(db)
        }
    }

    public func lastRuns(for ids: [String]) throws -> [String: AutoRun] {
        try newestRuns(for: ids)
    }

    /// The newest run of each reminder that is not in progress.
    public func lastFinishedRuns(for ids: [String]) throws -> [String: AutoRun] {
        try newestRuns(for: ids, where: "r.state <> '\(AutoRun.State.running.rawValue)'")
    }

    /// #111: the newest row per reminder is picked in SQL, so older outputs are never read. `condition` is a fixed string.
    private func newestRuns(for ids: [String], where condition: String = "1") throws -> [String: AutoRun] {
        let newest = """
        rowid = (SELECT r.rowid FROM run r WHERE r.reminderId = run.reminderId AND \(condition)
        ORDER BY r.startedAt DESC, r.rowid DESC LIMIT 1)
        """
        let latest = try database.pool.read { db in
            try AutoRun.filter(ids.contains(Column("reminderId"))).filter(sql: newest).fetchAll(db)
        }
        return Dictionary(uniqueKeysWithValues: latest.map { ($0.reminderId, $0) })
    }

    /// Opens a run for the reminder as it is now; nil when one is already running or the reminder is gone.
    /// An automatic run passes the due date it was decided on: nil unless the reminder is still open, auto-run
    /// and due then, checked in the reserving write so a snooze meanwhile is never run early (#76).
    public func startRun(_ reminderId: String, at date: Date, expectingDueAt expected: Date? = nil) throws -> AutoRun? {
        let run = try database.pool.write { db -> AutoRun? in
            guard let reminder = try Reminder.fetchOne(db, key: reminderId) else { throw StoreError.notFound(reminderId) }
            if let expected, reminder.status != .open || reminder.autoRun == nil || reminder.dueAt != expected {
                return nil
            }
            let running = try AutoRun
                .filter(Column("reminderId") == reminderId && Column("state") == AutoRun.State.running.rawValue)
                .fetchCount(db)
            guard running == 0 else { return nil }
            let run = try AutoRun(
                id: Self.newRunId(db), reminderId: reminderId, forDueAt: reminder.dueAt, sessionId: reminder.continuedSessionId,
                mode: reminder.autoRunMode ?? .read, startedAt: date, state: .running
            )
            try run.insert(db)
            return run
        }
        if run != nil {
            onChange()
        }
        return run
    }

    /// Records a due run that did not start (Mac asleep, session busy...), so it is not retried.
    /// Same guard as `startRun` (#76): nil, and nothing written, unless the reminder is still open, auto-run and due at `expected`.
    @discardableResult
    public func recordSkipped(_ reminderId: String, reason: String, at date: Date, expectingDueAt expected: Date) throws -> AutoRun? {
        let run = try database.pool.write { db -> AutoRun? in
            guard let reminder = try Reminder.fetchOne(db, key: reminderId) else { throw StoreError.notFound(reminderId) }
            guard reminder.status == .open, reminder.autoRun != nil, reminder.dueAt == expected else { return nil }
            let run = try AutoRun(
                id: Self.newRunId(db), reminderId: reminderId, forDueAt: reminder.dueAt, sessionId: reminder.continuedSessionId,
                mode: reminder.autoRunMode ?? .read, startedAt: date, endedAt: date, state: .skipped, error: reason
            )
            try run.insert(db)
            return run
        }
        if run != nil {
            onChange()
        }
        return run
    }

    /// Stores the outcome of a running run; false when it already ended. A session id the reminder lacked is kept.
    @discardableResult
    public func finishRun(_ runId: String, _ result: RunResult, at date: Date) throws -> Bool {
        let state: AutoRun.State = switch result.state {
        case .succeeded: .succeeded
        case .failed: .failed
        case .cancelled: .cancelled
        }
        let figures = try String(decoding: JSONEncoder().encode(result.figures), as: UTF8.self)
        let changed = try database.pool.write { db -> Bool in
            let updated = try AutoRun
                .filter(Column("id") == runId && Column("state") == AutoRun.State.running.rawValue)
                .updateAll(
                    db,
                    Column("endedAt").set(to: date),
                    Column("state").set(to: state.rawValue),
                    Column("verdict").set(to: result.verdict?.rawValue),
                    Column("headline").set(to: result.headline),
                    Column("figures").set(to: figures),
                    Column("nextStep").set(to: result.nextStep),
                    Column("output").set(to: result.output),
                    Column("error").set(to: result.error),
                    Column("denials").set(to: result.denials),
                    Column("costUsd").set(to: result.costUsd),
                    Column("durationMs").set(to: result.durationMs)
                )
            guard updated > 0 else { return false }
            if let sessionId = result.sessionId, let run = try AutoRun.fetchOne(db, key: runId) {
                _ = try Reminder
                    .filter(Column("id") == run.reminderId && Column("sessionId") == nil)
                    .updateAll(db, Column("sessionId").set(to: sessionId))
            }
            return true
        }
        if changed {
            onChange()
        }
        return changed
    }

    /// Marks every run left `running` (the app quit or crashed) as failed; returns how many.
    @discardableResult
    public func interruptRunning(at date: Date) throws -> Int {
        let count = try database.pool.write { db in
            try AutoRun
                .filter(Column("state") == AutoRun.State.running.rawValue)
                .updateAll(
                    db,
                    Column("state").set(to: AutoRun.State.failed.rawValue),
                    Column("error").set(to: "Interrupted"),
                    Column("endedAt").set(to: date)
                )
        }
        if count > 0 {
            onChange()
        }
        return count
    }

    private static func newRunId(_ db: Database) throws -> String {
        var id = ReminderID.generate()
        while try AutoRun.exists(db, key: id) {
            id = ReminderID.generate()
        }
        return id
    }

    /// `onlyIf` is checked on the row read in the write: when it fails nothing is written or posted.
    @discardableResult
    private func mutate(
        _ id: String, onlyIf applies: (Reminder) -> Bool = { _ in true }, _ change: (inout Reminder, Date) -> Void
    ) throws -> Reminder {
        let stamp = now()
        let (updated, wrote) = try database.pool.write { db -> (Reminder, Bool) in
            guard var reminder = try Reminder.fetchOne(db, key: id) else { throw StoreError.notFound(id) }
            guard applies(reminder) else { return (reminder, false) }
            change(&reminder, stamp)
            reminder.updatedAt = stamp
            try reminder.update(db)
            return (reminder, true)
        }
        if wrote {
            onChange()
        }
        return updated
    }
}
