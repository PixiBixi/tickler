import Foundation

/// The reminder a suggestion becomes. `title` is Tickler's own text: the remote title must never get in.
public enum SuggestionDraft {
    /// The user's own MR or PR waits for its approval; a review or an issue is just due.
    public static func make(
        _ suggestion: Suggestion, title: String, now: Date, calendar: Calendar, schedule: WorkSchedule
    ) -> ReminderDraft {
        let item = suggestion.item
        let trigger: Trigger? = item.kind == .authored ? .approved : nil
        let due = trigger == nil ? now : Trigger.defaultDeadline(after: now, calendar: calendar, schedule: schedule)
        return ReminderDraft(
            title: title, notes: "", dueAt: due, links: [item.url], source: .human, trigger: trigger,
            durationMinutes: schedule.defaultDurationMinutes, fixed: false, notBefore: due
        )
    }
}
