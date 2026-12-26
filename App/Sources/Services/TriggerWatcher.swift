import Foundation
import TicklerCore

/// Fires the triggers of waiting reminders. Runs only while the app does: the deadline covers the rest.
@MainActor
final class TriggerWatcher {
    static let interval: TimeInterval = 300
    /// A routine call this soon after a finished check is skipped.
    static let recentCheck: TimeInterval = 30

    private var timer: Timer?
    private var checking = false
    private var pending = false
    private var lastCompleted: Date?
    private var failures = FailureLatch()

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.triggerWatcher.check() }
        }
        timer?.tolerance = Self.interval / 10
        check()
    }

    /// One check at a time: a slow glab must not stack fetches of the same links. `newWaiting` (a reminder started
    /// waiting) reruns once after a check in progress; a routine call (timer, wake) is covered by it, or by one that just ended.
    func check(newWaiting: Bool = false) {
        let model = AppModel.shared
        guard !model.isDemo, let store = model.store else { return }
        if checking {
            pending = pending || newWaiting
            return
        }
        // #103: on wake the overdue timer and the wake handler both call in; the second must not refetch everything.
        if !newWaiting, let lastCompleted, Date().timeIntervalSince(lastCompleted) < Self.recentCheck {
            return
        }
        let waiting = model.open.filter(\.isWaiting)
        guard !waiting.isEmpty else { return }
        checking = true
        Task {
            // Only the links the trigger reads: a Jira link on a `merged` reminder is not worth a fetch.
            let reach = model.liveStatus.reach()
            let statuses = await model.liveStatus.fetchNow(waiting.flatMap { reminder in
                model.links(of: reminder).filter { link in reminder.parsedTrigger?.supports(link.kind) == true }
            }, reach: reach)
            let checked = Set(waiting.map(\.id))
            var fired = false
            var failure: String?
            // The current reminders, not the snapshot: a trigger edited or cleared during the fetch must not fire.
            for reminder in model.open where reminder.isWaiting && checked.contains(reminder.id) {
                guard let trigger = reminder.parsedTrigger,
                      case let .fired(reason) = TriggerEvaluator.evaluate(
                          trigger, links: model.links(of: reminder), statuses: statuses, reach: reach
                      )
                else { continue }
                do {
                    fired = try store.fire(reminder.id, expected: trigger, reason: reason, at: Date()) || fired
                } catch {
                    failure = String(describing: error)
                }
            }
            checking = false
            lastCompleted = Date()
            report(failure)
            if fired {
                model.reload()
                // A fired reminder is overdue and not yet notified: the catch-up path notifies it now.
                model.requestReconcile(catchUp: true)
            }
            if pending {
                pending = false
                check(newWaiting: true)
            }
        }
    }

    /// A failed write shows once, not at every check, until a check goes through without one.
    private func report(_ failure: String?) {
        if let message = failures.pass(failure) {
            AppModel.shared.showError(message)
        }
    }
}
