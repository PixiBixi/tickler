import Foundation
import GRDB

/// Every field an edit can change; nil leaves the field as it is.
public struct ReminderChanges: Sendable, Equatable {
    public var title: String?
    public var notes: String?
    /// A date different from the stored one is a reschedule.
    public var dueAt: Date?
    /// An empty string removes it.
    public var resumePrompt: String?
    /// `.some(nil)` removes it; a new trigger forgets the previous firing.
    public var trigger: Trigger??
    /// `.some(nil)` removes it.
    public var autoRun: AutoRunMode??
    public var fresh: Bool?
    public var fixed: Bool?
    public var durationMinutes: Int?
    /// `.some(nil)` removes it.
    public var deadline: Date??
    /// `.some(nil)` goes back to the app's default.
    public var availability: Reminder.Availability??
    /// Typed `ClaudeArgs` entries replacing the stored ones; an empty list removes them.
    public var claudeArgs: [String]?

    public init(
        title: String? = nil,
        notes: String? = nil,
        dueAt: Date? = nil,
        resumePrompt: String? = nil,
        trigger: Trigger?? = nil,
        autoRun: AutoRunMode?? = nil,
        fresh: Bool? = nil,
        fixed: Bool? = nil,
        durationMinutes: Int? = nil,
        deadline: Date?? = nil,
        availability: Reminder.Availability?? = nil,
        claudeArgs: [String]? = nil
    ) {
        self.title = title
        self.notes = notes
        self.dueAt = dueAt
        self.resumePrompt = resumePrompt
        self.trigger = trigger
        self.autoRun = autoRun
        self.fresh = fresh
        self.fixed = fixed
        self.durationMinutes = durationMinutes
        self.deadline = deadline
        self.availability = availability
        self.claudeArgs = claudeArgs
    }
}

public extension ReminderStore {
    /// Applies every change in one transaction with one change post, after checking the merged result (#27).
    /// `validate` sees the reminder and links the edit leaves; throwing from it writes nothing.
    /// Nothing different from the stored row writes nothing.
    @discardableResult
    func edit(
        _ id: String,
        _ changes: ReminderChanges,
        validate: (Reminder, [ReminderLink]) throws -> Void = { _, _ in }
    ) throws -> Reminder {
        let stamp = now()
        let (reminder, wrote) = try database.pool.write { db -> (Reminder, Bool) in
            guard let before = try Reminder.fetchOne(db, key: id) else { throw StoreError.notFound(id) }
            let after = try Self.applying(changes, to: before)
            let current = try ReminderLink.filter(Column("reminderId") == id).order(Column("position")).fetchAll(db)
            let links = after.notes == before.notes ? current : LinkExtractor.linksAfterNotesChange(
                reminderId: id, newNotes: after.notes, current: current
            )
            try validate(after, links)
            guard after != before || links != current else { return (before, false) }
            var saved = after
            saved.updatedAt = stamp
            saved.detached = before.seriesId != nil
            try saved.update(db)
            if links != current {
                try ReminderLink.filter(Column("reminderId") == id).deleteAll(db)
                for link in links {
                    try link.insert(db)
                }
            }
            return (saved, true)
        }
        if wrote {
            onChange()
        }
        return reminder
    }

    /// The reminder the changes produce, or the rule it breaks. The date moves last, so it sees the new pinning.
    internal static func applying(_ changes: ReminderChanges, to before: Reminder) throws -> Reminder {
        try requireStorable(changes.dueAt, changes.deadline.flatMap(\.self))
        var after = before
        try applyText(changes, to: &after)
        if let claudeArgs = changes.claudeArgs {
            after.claudeArgs = try storedClaudeArgs(claudeArgs)
        }
        try applySchedule(changes, to: &after)
        if let trigger = changes.trigger {
            after.trigger = trigger?.rawValue
            if trigger != nil {
                after.firedAt = nil
                after.firedReason = nil
            }
        }
        if let autoRun = changes.autoRun {
            after.autoRun = autoRun?.rawValue
        }
        if let dueAt = changes.dueAt, dueAt != before.dueAt {
            rescheduled(&after, to: dueAt)
        }
        try requireConsistent(after, changes)
        return after
    }

    /// Moves the due date. Clears `notifiedAt` so the new time gets its own notification.
    /// A flexible reminder also gets `notBefore`, so the planner keeps it from sliding earlier.
    internal static func rescheduled(_ reminder: inout Reminder, to dueAt: Date) {
        if !reminder.holdsItsTime {
            reminder.notBefore = dueAt
        }
        reminder.dueAt = dueAt
        reminder.rescheduleCount += 1
        reminder.notifiedAt = nil
        reminder.detached = reminder.seriesId != nil
        if reminder.status == .done {
            reminder.status = .open
            reminder.doneAt = nil
            reminder.skipped = false
        }
    }

    private static func applyText(_ changes: ReminderChanges, to reminder: inout Reminder) throws {
        if let title = changes.title {
            reminder.title = title
        }
        if let notes = changes.notes {
            reminder.notes = notes
        }
        if let prompt = changes.resumePrompt {
            reminder.resumePrompt = try storedPrompt(prompt)
        }
        if let fresh = changes.fresh {
            reminder.fresh = fresh
        }
        if let availability = changes.availability {
            reminder.availability = availability
        }
    }

    private static func applySchedule(_ changes: ReminderChanges, to reminder: inout Reminder) throws {
        if let fixed = changes.fixed {
            reminder.fixed = fixed
        }
        if let minutes = changes.durationMinutes {
            guard minutes > 0 else { throw StoreError.invalid("duration must be positive") }
            reminder.durationMinutes = minutes
        }
        if let deadline = changes.deadline {
            reminder.deadline = deadline
        }
    }

    /// Checked on the merged state, so the order of the changes never matters.
    private static func requireConsistent(_ reminder: Reminder, _ changes: ReminderChanges) throws {
        if changes.fixed == false {
            if reminder.autoRun != nil {
                throw StoreError.invalid("fixed by auto-run")
            }
            if reminder.firedAt != nil {
                throw StoreError.invalid("fixed by its fired trigger")
            }
        }
        if changes.autoRun != nil || changes.resumePrompt != nil, reminder.autoRun != nil {
            try requireRunnable(reminder)
        }
    }

    /// A background run needs a resume prompt and a session folder.
    private static func requireRunnable(_ reminder: Reminder) throws {
        guard reminder.resumePrompt != nil else { throw StoreError.autoRunNeedsPrompt }
        guard let cwd = reminder.cwd, !cwd.isEmpty else { throw StoreError.autoRunNeedsFolder }
    }
}
