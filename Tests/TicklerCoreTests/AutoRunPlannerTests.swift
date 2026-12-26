import Foundation
import Testing
@testable import TicklerCore

private func autoReminder(
    _ id: String, at due: String = "2026-10-01 10:00", session: String? = "s-\(UUID().uuidString)", mode: String? = "read",
    trigger: String? = nil, status: Reminder.Status = .open
) -> Reminder {
    let date = Fixture.date(due)
    var reminder = Reminder(
        id: id, title: "t", notes: "", dueAt: date, originalDueAt: date, rescheduleCount: 0, status: status,
        sessionId: session, cwd: "/tmp", source: .claude, externalRef: nil, notifiedAt: nil,
        doneAt: nil, createdAt: Fixture.now, updatedAt: Fixture.now
    )
    reminder.autoRun = mode
    reminder.trigger = trigger
    return reminder
}

private func run(_ reminder: Reminder, state: AutoRun.State, forDueAt: Date? = nil) -> AutoRun {
    AutoRun(
        id: "run-\(reminder.id)", reminderId: reminder.id, forDueAt: forDueAt ?? reminder.dueAt, sessionId: reminder.sessionId,
        mode: .read, startedAt: Fixture.now, state: state
    )
}

private func decide(
    _ reminders: [Reminder], lastRuns: [String: AutoRun] = [:], terminal: Set<String> = [], auto: Set<String> = []
) -> [AutoRunDecision] {
    AutoRunPlanner.decide(
        reminders: reminders, backgroundRunsAllowed: true,
        lastRuns: lastRuns, terminalSessions: terminal, autoRunSessions: auto, now: Fixture.now
    )
}

struct AutoRunPlannerTests {
    @Test func startsWhenDue() {
        let due = autoReminder("a")
        #expect(decide([due]) == [.start(due)])
    }

    /// A fresh run starts a new session: the creating one being open in a terminal or busy does not hold it back.
    @Test func freshIgnoresTheCreatingSession() {
        var first = autoReminder("a", session: "s-1")
        first.fresh = true
        var second = autoReminder("b", session: "s-1")
        second.fresh = true
        #expect(decide([first, second], terminal: ["s-1"], auto: ["s-1"]) == [.start(first), .start(second)])
    }

    @Test func notBeforeDue() {
        #expect(decide([autoReminder("a", at: "2026-10-01 11:00")]).isEmpty)
    }

    /// #77: past its fallback deadline with the event pending, a waiting reminder notifies instead: the prompt may assume the event.
    @Test func notWhileWaitingForTrigger() {
        let waiting = autoReminder("a", trigger: "mr-merged")
        #expect(waiting.isWaiting)
        #expect(decide([waiting]).isEmpty)
        #expect(AutoRunPlanner.nextDue(
            reminders: [autoReminder("b", at: "2026-10-01 11:00", trigger: "mr-merged")], backgroundRunsAllowed: true,
            lastRuns: [:],
            now: Fixture.now
        ) == nil)
    }

    /// The event fired before the deadline: due at the firing, it runs then, and not again at the old deadline.
    @Test func firedBeforeItsDeadlineRunsAtTheFiring() {
        var fired = autoReminder("a", at: "2026-10-01 10:30")
        fired.firedAt = fired.dueAt
        fired.firedReason = "MR !412 merged"
        fired.originalDueAt = Fixture.date("2026-10-01 12:00")
        #expect(decide([fired]) == [.start(fired)])
        #expect(decide([fired], lastRuns: ["a": run(fired, state: .succeeded)]).isEmpty)
    }

    @Test func notWithoutAutoRunOrWhenDone() {
        #expect(decide([autoReminder("a", mode: nil), autoReminder("b", status: .done)]).isEmpty)
    }

    @Test func onceForDueDate() {
        let due = autoReminder("a")
        #expect(decide([due], lastRuns: ["a": run(due, state: .succeeded)]).isEmpty)
    }

    @Test func rescheduledRunsAgain() {
        var due = autoReminder("a")
        let old = run(due, state: .succeeded)
        due.dueAt = Fixture.date("2026-10-01 10:30")
        #expect(decide([due], lastRuns: ["a": old]) == [.start(due)])
    }

    @Test func interruptedRunCountsForDueDate() {
        let due = autoReminder("a")
        #expect(decide([due], lastRuns: ["a": run(due, state: .failed)]).isEmpty)
    }

    @Test func cancelledCountsForDueDate() {
        let due = autoReminder("a")
        #expect(decide([due], lastRuns: ["a": run(due, state: .cancelled)]).isEmpty)
    }

    @Test func runningCountsEvenForAnotherDueDate() {
        let due = autoReminder("a")
        let running = run(due, state: .running, forDueAt: Fixture.date("2026-10-01 09:00"))
        #expect(AutoRunPlanner.hasRun(due, lastRun: running))
        #expect(decide([due], lastRuns: ["a": running]).isEmpty)
    }

    @Test func skipsLiveTerminalSession() {
        let due = autoReminder("a", session: "s1")
        #expect(decide([due], terminal: ["s1"]) == [.skip(due)])
    }

    @Test func waitsForOwnRunOnSession() {
        let due = autoReminder("a", session: "s1")
        #expect(decide([due], terminal: ["s1"], auto: ["s1"]).isEmpty)
    }

    @Test func oneRunPerSession() {
        let first = autoReminder("b", at: "2026-10-01 09:00", session: "s1")
        let second = autoReminder("a", at: "2026-10-01 10:00", session: "s1")
        #expect(decide([second, first]) == [.start(first)])
    }

    @Test func noSessionStarts() {
        let one = autoReminder("a", session: nil)
        let two = autoReminder("b", session: nil)
        #expect(decide([one, two]) == [.start(one), .start(two)])
    }

    /// #102: after a weekend with the app closed, every due run would start at once.
    @Test func startsAtMostTheCap() {
        let reminders = ["a", "b", "c"].map { autoReminder($0, session: nil) }
        #expect(AutoRunPlanner.maxConcurrentRuns == 2)
        #expect(decide(reminders) == [.start(reminders[0]), .start(reminders[1])])
    }

    @Test func runningRunsTakeTheirSlots() {
        let reminders = ["a", "b", "c"].map { autoReminder($0, session: nil) }
        let decided = AutoRunPlanner.decide(
            reminders: reminders, backgroundRunsAllowed: true,
            lastRuns: [:], terminalSessions: [], autoRunSessions: [], running: ["x"], now: Fixture.now
        )
        #expect(decided == [.start(reminders[0])])
        let full = AutoRunPlanner.decide(
            reminders: reminders, backgroundRunsAllowed: true,
            lastRuns: [:], terminalSessions: [], autoRunSessions: [], running: ["x", "y"], now: Fixture.now
        )
        #expect(full.isEmpty)
    }

    /// The reminder of a run in progress is never decided again, even before its run is reloaded.
    @Test func aRunningReminderIsNotDecidedAgain() {
        let reminders = ["a", "b"].map { autoReminder($0, session: nil) }
        let decided = AutoRunPlanner.decide(
            reminders: reminders, backgroundRunsAllowed: true,
            lastRuns: [:], terminalSessions: [], autoRunSessions: [], running: ["a"], now: Fixture.now
        )
        #expect(decided == [.start(reminders[1])])
    }

    /// A skip starts nothing: it is not held back by the cap.
    @Test func skipsAreNotCapped() {
        let busy = autoReminder("a", session: "s1")
        let others = ["b", "c"].map { autoReminder($0, session: nil) }
        let decided = AutoRunPlanner.decide(
            reminders: [busy] + others, backgroundRunsAllowed: true,
            lastRuns: [:], terminalSessions: ["s1"], autoRunSessions: [], running: ["x", "y"],
            now: Fixture.now
        )
        #expect(decided == [.skip(busy)])
    }

    /// Without the owner's consent nothing starts and nothing is skipped, so no run is recorded for the due date.
    @Test func nothingIsDecidedWhileBackgroundRunsAreOff() {
        let due = autoReminder("a", session: "s1")
        let later = autoReminder("b", at: "2026-10-01 11:00")
        let off = AutoRunPlanner.decide(
            reminders: [due, later], backgroundRunsAllowed: false,
            lastRuns: [:], terminalSessions: ["s1"], autoRunSessions: [], now: Fixture.now
        )
        #expect(off.isEmpty)
        #expect(AutoRunPlanner.nextDue(reminders: [due, later], backgroundRunsAllowed: false, lastRuns: [:], now: Fixture.now) == nil)
        // Allowed later, the still-due run starts.
        #expect(decide([due]) == [.start(due)])
    }

    @Test func backgroundRunsAreOffByDefault() {
        #expect(!AutoRunPlanner.backgroundRunsAllowedByDefault)
    }

    @Test func nextDueIgnoresRan() {
        let ran = autoReminder("a", at: "2026-10-01 11:00")
        let later = autoReminder("b", at: "2026-10-01 12:00")
        let sooner = autoReminder("c", at: "2026-10-01 11:30", trigger: "mr-merged")
        let past = autoReminder("d", at: "2026-10-01 10:00")
        let next = AutoRunPlanner.nextDue(
            reminders: [ran, later, sooner, past], backgroundRunsAllowed: true,
            lastRuns: ["a": run(ran, state: .succeeded)], now: Fixture.now
        )
        #expect(next == later.dueAt)
        #expect(AutoRunPlanner.nextDue(reminders: [], backgroundRunsAllowed: true, lastRuns: [:], now: Fixture.now) == nil)
    }
}
