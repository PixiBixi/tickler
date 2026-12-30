import Foundation
import TicklerCore

extension AppModel {
    /// Same path as a new reminder, so the scheduler places it.
    func add(_ suggestion: Suggestion) {
        perform { store in
            // A second click: the first one already linked the item.
            guard self.suggestions.plan.suggestions.contains(where: { $0.id == suggestion.id }) else { return nil }
            let draft = try SuggestionDraft.make(
                suggestion, title: Self.title(for: suggestion), now: Date(), calendar: self.calendar, schedule: store.schedule()
            )
            let reminder = try store.add(draft)
            self.selection = reminder.id
            self.pendingScheduleCause = .reminderAdded
            self.pendingNewReminderId = reminder.id
            return String(localized: "Added for \(Format.dueLabel(reminder.dueAt, now: Date()))")
        }
    }

    /// Tickler's own words and the validated reference: never the remote title, it would reach Claude.
    private static func title(for suggestion: Suggestion) -> String {
        let reference = suggestion.item.target.reference
        return suggestion.item.kind == .review
            ? String(localized: "Review \(reference)") : String(localized: "Follow \(reference)")
    }
}
