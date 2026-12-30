import Foundation
import Testing
@testable import TicklerCore

struct AutoCloseTests {
    private static let mr = "https://gitlab.com/acme/app/-/merge_requests/412"
    private static let issue = "https://acme.atlassian.net/browse/OPS-7"
    private let reach = LiveReach(enabledTools: Set(ExternalTool.allCases), gitlabHosts: ["gitlab.com"])

    private func added(_ store: ReminderStore, notes: String = "\(mr) \(issue)", prompt: String? = nil) throws -> Reminder {
        var draft = Fixture.draft("follow up", at: "2026-10-06 09:30", notes: notes)
        draft.resumePrompt = prompt
        return try store.add(draft)
    }

    /// Added, then seen open by a pass.
    private func armed(_ store: ReminderStore, notes: String = "\(mr) \(issue)") throws -> Reminder {
        let reminder = try added(store, notes: notes)
        #expect(try store.armAutoClose(reminder.id, evaluated: store.links(for: reminder.id)))
        return try store.require(reminder.id)
    }

    private func merged(_ state: String = "merged") -> LiveStatus {
        .mergeRequest(MergeRequestStatus(
            iid: 412, title: "t", state: state, draft: false, approvalsRequired: 0, approvalsGiven: 0, approvedBy: [],
            userHasApproved: false, userCanApprove: false, mergeStatus: "", hasConflicts: false, discussionsResolved: true,
            webURL: Self.mr
        ))
    }

    private func ticket(_ category: TicketStatus.Category = .done) -> LiveStatus {
        .ticket(TicketStatus(key: "OPS-7", summary: "s", status: "x", category: category))
    }

    private var finished: [String: LiveStatus] {
        [Self.mr: merged(), Self.issue: ticket()]
    }

    private func isFinished(
        _ reminder: Reminder,
        _ store: ReminderStore,
        statuses: [String: LiveStatus]? = nil,
        reach other: LiveReach? = nil
    ) throws -> Bool {
        try AutoCloseEvaluator.isFinished(
            reminder, links: store.links(for: reminder.id), statuses: statuses ?? finished, reach: other ?? reach
        )
    }

    @Test(arguments: ["merged", "closed"])
    func finishedWhenEveryLinkIs(state: String) throws {
        let store = try Fixture.store()
        let reminder = try armed(store)
        #expect(try isFinished(reminder, store, statuses: [Self.mr: merged(state), Self.issue: ticket()]))
    }

    @Test func anOpenOrUnansweredLinkKeepsItOpen() throws {
        let store = try Fixture.store()
        let reminder = try armed(store)
        #expect(try !isFinished(reminder, store, statuses: [Self.mr: merged("opened"), Self.issue: ticket()]))
        #expect(try !isFinished(reminder, store, statuses: [Self.mr: merged(), Self.issue: ticket(.inProgress)]))
        #expect(try !isFinished(reminder, store, statuses: [Self.mr: merged()]))
    }

    @Test func aDisabledToolKeepsItOpen() throws {
        let store = try Fixture.store()
        let reminder = try armed(store)
        let noJira = LiveReach(enabledTools: [.glab], gitlabHosts: ["gitlab.com"])
        #expect(try !isFinished(reminder, store, reach: noJira))
    }

    @Test func linksThatAreNotLiveTargetsAreIgnored() throws {
        let store = try Fixture.store()
        let mixed = try armed(store, notes: "\(Self.mr) https://example.com/page")
        #expect(try isFinished(mixed, store))
        let none = try armed(store, notes: "https://example.com/page")
        #expect(try !isFinished(none, store))
    }

    @Test func reminderWithSomethingLeftToDoIsNotEligible() throws {
        let store = try Fixture.store()
        let base = try added(store)
        #expect(AutoCloseEvaluator.isEligible(base))
        let changes: [(inout Reminder) -> Void] = [
            { $0.status = .done },
            { $0.status = .deleted },
            { $0.seriesId = "s1" },
            { $0.trigger = "merged" },
            { $0.firedAt = Fixture.now },
            { $0.resumePrompt = "rebase" },
            { $0.autoRun = "read" },
            { $0.autoClosedAt = Fixture.now },
        ]
        for change in changes {
            var reminder = base
            change(&reminder)
            #expect(!AutoCloseEvaluator.isEligible(reminder))
        }
    }

    @Test func autoCloseMarksItDone() throws {
        let store = try Fixture.store()
        let reminder = try armed(store)
        #expect(try store.autoClose(reminder.id, evaluated: store.links(for: reminder.id)))
        let closed = try store.require(reminder.id)
        #expect(closed.status == .done)
        #expect(closed.doneAt != nil)
        #expect(closed.autoClosedAt == closed.doneAt)
    }

    @Test func autoCloseSkipsAReminderChangedSinceTheCheck() throws {
        let store = try Fixture.store()
        let relinked = try armed(store)
        let evaluated = try store.links(for: relinked.id)
        _ = try store.update(relinked.id, notes: "https://gitlab.com/acme/app/-/merge_requests/413")
        #expect(try !store.autoClose(relinked.id, evaluated: evaluated))
        let prompted = try armed(store)
        _ = try store.update(prompted.id, resumePrompt: "rebase")
        #expect(try !store.autoClose(prompted.id, evaluated: store.links(for: prompted.id)))
        let done = try armed(store)
        try store.markDone(done.id)
        #expect(try !store.autoClose(done.id, evaluated: store.links(for: done.id)))
        #expect(try store.require(done.id).autoClosedAt == nil)
    }

    @Test func aReopenedReminderIsNotClosedAgain() throws {
        let store = try Fixture.store()
        let reminder = try armed(store)
        let links = try store.links(for: reminder.id)
        try store.autoClose(reminder.id, evaluated: links)
        let reopened = try store.reschedule(reminder.id, to: Fixture.date("2026-10-07 09:30"))
        #expect(reopened.status == .open)
        #expect(!AutoCloseEvaluator.isEligible(reopened))
        #expect(try !store.autoClose(reminder.id, evaluated: links))
    }

    @Test func createdOnFinishedLinksStaysOpen() throws {
        let store = try Fixture.store()
        let reminder = try added(store)
        let links = try store.links(for: reminder.id)
        #expect(AutoCloseEvaluator.allFinished(links: links, statuses: finished, reach: reach) == true)
        #expect(try !isFinished(reminder, store))
        #expect(try !store.autoClose(reminder.id, evaluated: links))
        #expect(try store.require(reminder.id).status == .open)
    }

    @Test func seenOpenThenFinishedCloses() throws {
        let store = try Fixture.store()
        let reminder = try added(store)
        let links = try store.links(for: reminder.id)
        let open = [Self.mr: merged("opened"), Self.issue: ticket()]
        #expect(AutoCloseEvaluator.allFinished(links: links, statuses: open, reach: reach) == false)
        #expect(try store.armAutoClose(reminder.id, evaluated: links))
        #expect(try !store.armAutoClose(reminder.id, evaluated: links))
        let seen = try store.require(reminder.id)
        #expect(seen.autoCloseArmedAt != nil)
        #expect(seen.updatedAt == reminder.updatedAt)
        #expect(try isFinished(seen, store))
        #expect(try store.autoClose(reminder.id, evaluated: links))
    }

    @Test func armingNeedsEveryTrackedLinkFetched() throws {
        let store = try Fixture.store()
        let links = try store.links(for: added(store).id)
        #expect(AutoCloseEvaluator.allFinished(links: links, statuses: [Self.mr: merged("opened")], reach: reach) == nil)
    }
}
