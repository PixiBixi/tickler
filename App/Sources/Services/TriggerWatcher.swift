import Foundation
import TicklerCore

/// Fires the triggers of waiting reminders and closes finished ones. Runs only while the app does: the deadline covers
/// the rest.
@MainActor
final class TriggerWatcher {
    static let interval: TimeInterval = 300
    /// A routine call this soon after a finished check is skipped.
    static let recentCheck: TimeInterval = 30
    static let closeInterval: TimeInterval = 1800
    /// The first pass after launch: the login shell tools may not answer right away.
    static let firstClose: Duration = .seconds(60)

    private var timer: Timer?
    private var closeTimer: Timer?
    private var closing = false
    private var checking = false
    private var pending = false
    private var lastCompleted: Date?
    private var failures = FailureLatch()

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.triggerWatcher.check() }
        }
        timer?.tolerance = Self.interval / 10
        closeTimer = Timer.scheduledTimer(withTimeInterval: Self.closeInterval, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.triggerWatcher.closeFinished() }
        }
        closeTimer?.tolerance = Self.closeInterval / 10
        Task {
            try? await Task.sleep(for: Self.firstClose)
            closeFinished()
        }
        check()
    }

    /// Arms the reminders with an unfinished link and marks done the armed ones now finished, one pass at a time.
    func closeFinished() {
        let model = AppModel.shared
        guard !closing, !model.isDemo, model.preferences.autoCloseFinished, let store = model.store else { return }
        let candidates = model.open.filter(AutoCloseEvaluator.isEligible)
        let links = candidates.flatMap { AutoCloseEvaluator.trackedLinks(model.links(of: $0)) }
        guard !links.isEmpty else { return }
        closing = true
        Task {
            let reach = model.liveStatus.reach()
            let statuses = await model.liveStatus.fetchNow(links, reach: reach)
            let checked = Set(candidates.map(\.id))
            var closed: [Reminder] = []
            var armed = false
            var failure: String?
            // The current reminders and preference, not the snapshot: both may have changed during the fetch.
            for reminder in model.open where model.preferences.autoCloseFinished && checked.contains(reminder.id) {
                let evaluated = model.links(of: reminder)
                do {
                    if AutoCloseEvaluator.isFinished(reminder, links: evaluated, statuses: statuses, reach: reach) {
                        if try store.autoClose(reminder.id, evaluated: evaluated) {
                            closed.append(reminder)
                        }
                    } else if AutoCloseEvaluator.allFinished(links: evaluated, statuses: statuses, reach: reach) == false {
                        armed = try store.armAutoClose(reminder.id, evaluated: evaluated) || armed
                    }
                } catch {
                    failure = String(describing: error)
                }
            }
            closing = false
            // Only a failure is reported here: a clean pass must not re-arm the trigger check's latch.
            if let failure {
                model.showError(failure)
            }
            // The next pass reads the armed date from the model.
            if armed || !closed.isEmpty {
                model.reload()
            }
            guard !closed.isEmpty else { return }
            for reminder in closed {
                await model.notifications.removeDelivered(reminderId: reminder.id)
            }
            model.requestReconcile()
            await model.notifications.announceClosed(closed)
        }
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
