import Foundation

/// Pure: whether everything a reminder tracks is finished, so the app may close it. `statuses` is keyed by link URL
/// and holds fresh answers only: a failed or skipped fetch is a missing one.
public enum AutoCloseEvaluator {
    /// A trigger (waiting or fired), a prompt or an auto-run means there is something to do once the links finish; a
    /// series has its own rhythm; one closed this way before was reopened by the user and stays open.
    public static func isEligible(_ reminder: Reminder) -> Bool {
        reminder.status == .open && reminder.seriesId == nil && reminder.trigger == nil && reminder.firedAt == nil
            && reminder.resumePrompt == nil && reminder.autoRun == nil && reminder.autoClosedAt == nil
    }

    /// The links whose state Tickler can read; the others do not count.
    public static func trackedLinks(_ links: [ReminderLink]) -> [ReminderLink] {
        links.filter { LiveTarget(link: $0) != nil }
    }

    /// Eligible, and seen unfinished before: a follow-up created on an already merged MR never closes.
    public static func canClose(_ reminder: Reminder) -> Bool {
        isEligible(reminder) && reminder.autoCloseArmedAt != nil
    }

    /// Whether every tracked link is finished; nil when there is none or one of them has no fresh answer.
    public static func allFinished(links: [ReminderLink], statuses: [String: LiveStatus], reach: LiveReach) -> Bool? {
        let tracked = trackedLinks(links)
        let answers = tracked.compactMap { link in
            LiveTarget(link: link).map(reach.canAsk) == true ? statuses[link.url] : nil
        }
        guard !tracked.isEmpty, answers.count == tracked.count else { return nil }
        return answers.allSatisfy(\.isFinished)
    }

    public static func isFinished(
        _ reminder: Reminder,
        links: [ReminderLink],
        statuses: [String: LiveStatus],
        reach: LiveReach
    ) -> Bool {
        canClose(reminder) && allFinished(links: links, statuses: statuses, reach: reach) == true
    }
}
