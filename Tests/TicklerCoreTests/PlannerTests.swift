import Foundation
import Testing
@testable import TicklerCore

private func reminder(
    _ id: String,
    at due: String,
    status: Reminder.Status = .open,
    notified: Bool = false,
    title: String = "t"
) -> Reminder {
    let date = Fixture.date(due)
    return Reminder(
        id: id, title: title, notes: "", dueAt: date, originalDueAt: date, rescheduleCount: 0, status: status,
        sessionId: nil, cwd: nil, source: .claude, externalRef: nil, notifiedAt: notified ? Fixture.now : nil,
        doneAt: nil, createdAt: Fixture.now, updatedAt: Fixture.now
    )
}

private func link(_ id: String, _ url: String) -> ReminderLink {
    let (kind, label) = LinkExtractor.classify(URL(string: url)!)
    return ReminderLink(reminderId: id, position: 0, url: url, kind: kind, label: label)
}

struct NotificationPlannerTests {
    @Test func schedulesFutureOpenRemindersOnly() {
        let reminders = [
            reminder("past01", at: "2026-10-01 09:30"),
            reminder("next01", at: "2026-10-01 11:00"),
            reminder("done01", at: "2026-10-01 12:00", status: .done),
        ]
        let plan = NotificationPlanner.plan(reminders: reminders, links: [:], pendingIds: [], now: Fixture.now)
        #expect(plan.add.map(\.reminder.id) == ["next01"])
        #expect(plan.remove.isEmpty)
    }

    @Test func keepsAlreadyPendingAndRemovesStale() {
        let current = reminder("keep01", at: "2026-10-01 11:00")
        let keepId = NotificationPlanner.requestId(for: current, links: [])
        let plan = NotificationPlanner.plan(
            reminders: [current], links: [:], pendingIds: [keepId, "gone01@1790000000"], now: Fixture.now
        )
        #expect(plan.add.isEmpty)
        #expect(plan.remove == ["gone01@1790000000"])
    }

    @Test func rescheduleReplacesTheRequest() {
        let before = reminder("move01", at: "2026-10-01 11:00")
        var after = before
        after.dueAt = Fixture.date("2026-10-01 12:00")
        let plan = NotificationPlanner.plan(
            reminders: [after], links: [:], pendingIds: [NotificationPlanner.requestId(for: before, links: [])], now: Fixture.now
        )
        #expect(plan.add.map(\.id) == [NotificationPlanner.requestId(for: after, links: [])])
        #expect(plan.remove == [NotificationPlanner.requestId(for: before, links: [])])
    }

    @Test func capsToTheNearest() {
        let reminders = (0 ..< 70).map { index in
            reminder(
                "r\(index)",
                at: StrictDate.format(Fixture.now.addingTimeInterval(Double(70 - index) * 3600), calendar: Fixture.calendar)
            )
        }
        let plan = NotificationPlanner.plan(reminders: reminders, links: [:], pendingIds: [], now: Fixture.now, limit: 64)
        #expect(plan.add.count == 64)
        #expect(!plan.add.contains { $0.reminder.id == "r0" })
        #expect(plan.add.first?.reminder.id == "r69")
    }

    @Test func categoryFollowsLinks() {
        let withTicket = reminder("tick01", at: "2026-10-01 11:00")
        let links = ["tick01": [
            link("tick01", "https://acme.atlassian.net/browse/OPS-1"),
            link("tick01", "https://acme.slack.com/archives/C1/p1"),
        ]]
        let plan = NotificationPlanner.plan(reminders: [withTicket], links: links, pendingIds: [], now: Fixture.now)
        #expect(plan.add.first?.category == .ticketSlack)
    }

    @Test func catchUpIgnoresNotifiedAndStillPending() {
        let shown = reminder("seen01", at: "2026-10-01 08:00", notified: true)
        let pending = reminder("pend01", at: "2026-10-01 09:00")
        let missed = reminder("miss01", at: "2026-10-01 10:00")
        let future = reminder("futu01", at: "2026-10-01 12:00")
        let result = NotificationPlanner.catchUp(
            reminders: [shown, pending, missed, future],
            alreadyShownIds: [NotificationPlanner.requestId(for: pending, links: [])],
            now: Fixture.now
        )
        #expect(result == .individual([missed]))
    }

    @Test func catchUpSummarizesBeyondThree() {
        let missed = (0 ..< 4).map { reminder("m\($0)", at: "2026-10-01 0\($0 + 5):00") }
        let result = NotificationPlanner.catchUp(reminders: missed, alreadyShownIds: [], now: Fixture.now)
        #expect(result == .summary(missed))
        #expect(NotificationPlanner.catchUp(reminders: [], alreadyShownIds: [], now: Fixture.now) == .none)
    }
}

struct NotificationCategoryTests {
    @Test(arguments: [
        ([String](), NotificationCategory.plain),
        (["https://acme.atlassian.net/browse/OPS-1"], .ticket),
        (["https://acme.slack.com/archives/C1/p1"], .slack),
        (["https://gitlab.com/a/b/-/merge_requests/1"], .link),
        (["https://acme.atlassian.net/browse/OPS-1", "https://gitlab.com/a/b/-/merge_requests/1"], .ticketLink),
        (["https://acme.slack.com/archives/C1/p1", "https://gitlab.com/a/b/-/merge_requests/1"], .slack),
    ])
    func category(urls: [String], expected: NotificationCategory) {
        #expect(NotificationCategory.for(links: urls.map { link("x", $0) }) == expected)
    }

    @Test func targetsPickTheFirstOfEachKind() {
        let links = [
            link("x", "https://gitlab.com/a/b/-/merge_requests/1"),
            link("x", "https://acme.atlassian.net/browse/OPS-1"),
            link("x", "https://acme.atlassian.net/browse/OPS-2"),
        ]
        let targets = LinkTargets(links: links)
        #expect(targets.ticket?.label == "OPS-1")
        #expect(targets.slack == nil)
        #expect(targets.other?.label == "b !1")
    }
}

struct CalendarPlannerTests {
    let calendarId = "cal-claude"

    func mapping(_ reminder: Reminder, calendar: String? = nil, hash: String? = nil) -> CalendarMapping {
        CalendarMapping(
            reminderId: reminder.id, eventIdentifier: "ev-\(reminder.id)", calendarId: calendar ?? calendarId,
            syncedHash: hash ?? CalendarPlanner.contentHash(reminder, links: [])
        )
    }

    func plan(_ reminders: [Reminder], _ mappings: [CalendarMapping]) -> [CalendarAction] {
        CalendarPlanner.plan(reminders: reminders, links: [:], mappings: mappings, calendarId: calendarId, now: Fixture.now)
    }

    @Test func createsMissingEvents() {
        let fresh = reminder("new001", at: "2026-10-02 09:30")
        #expect(plan([fresh], []) == [.create(fresh, hash: CalendarPlanner.contentHash(fresh, links: []))])
    }

    @Test func leavesUnchangedEventsAlone() {
        let same = reminder("same01", at: "2026-10-02 09:30")
        #expect(plan([same], [mapping(same)]).isEmpty)
    }

    @Test func updatesWhenContentChanged() {
        let old = reminder("edit01", at: "2026-10-02 09:30", title: "old")
        let new = reminder("edit01", at: "2026-10-02 10:30", title: "new")
        #expect(plan([new], [mapping(old)]) == [
            .update(new, eventIdentifier: "ev-edit01", hash: CalendarPlanner.contentHash(new, links: [])),
        ])
    }

    @Test func deletesDoneDeletedAndMissing() {
        let done = reminder("done01", at: "2026-10-02 09:30", status: .done)
        let deleted = reminder("dele01", at: "2026-10-02 09:30", status: .deleted)
        let orphan = CalendarMapping(reminderId: "orph01", eventIdentifier: "ev-orph01", calendarId: calendarId, syncedHash: "x")
        let actions = plan([done, deleted], [mapping(done), mapping(deleted), orphan])
        #expect(Set(actions) == [
            .delete(eventIdentifier: "ev-done01", reminderId: "done01"),
            .delete(eventIdentifier: "ev-dele01", reminderId: "dele01"),
            .delete(eventIdentifier: "ev-orph01", reminderId: "orph01"),
        ])
    }

    @Test func respectsTheWindow() {
        let old = reminder("old001", at: "2026-09-20 09:30")
        let far = reminder("far001", at: "2026-12-15 09:30")
        let recentOverdue = reminder("late01", at: "2026-09-28 09:30")
        let actions = plan([old, far, recentOverdue], [mapping(old)])
        #expect(Set(actions) == [
            .delete(eventIdentifier: "ev-old001", reminderId: "old001"),
            .create(recentOverdue, hash: CalendarPlanner.contentHash(recentOverdue, links: [])),
        ])
    }

    @Test func calendarChangeMovesEvents() {
        let moved = reminder("move01", at: "2026-10-02 09:30")
        let actions = plan([moved], [mapping(moved, calendar: "cal-old")])
        #expect(actions == [
            .delete(eventIdentifier: "ev-move01", reminderId: "move01"),
            .create(moved, hash: CalendarPlanner.contentHash(moved, links: [])),
        ])
    }

    @Test func hashChangesWithLinks() {
        let base = reminder("hash01", at: "2026-10-02 09:30")
        let withLink = CalendarPlanner.contentHash(base, links: [link("hash01", "https://acme.atlassian.net/browse/OPS-1")])
        #expect(withLink != CalendarPlanner.contentHash(base, links: []))
    }

    @Test func freeAddsNothingToTheHash() {
        let base = reminder("hash03", at: "2026-10-02 09:30")
        #expect(CalendarPlanner.contentHash(base, links: [], availability: .free) == CalendarPlanner.contentHash(base, links: []))
        #expect(CalendarPlanner.contentHash(base, links: [], availability: .busy) != CalendarPlanner.contentHash(base, links: []))
    }

    @Test func defaultChangeUpdatesOnlyRemindersOnTheDefault() {
        let onDefault = reminder("dflt01", at: "2026-10-02 09:30")
        var chosen = reminder("own001", at: "2026-10-02 10:30")
        chosen.availability = .free
        let actions = CalendarPlanner.plan(
            reminders: [onDefault, chosen], links: [:], mappings: [mapping(onDefault), mapping(chosen)],
            calendarId: calendarId, defaultAvailability: .busy, now: Fixture.now
        )
        #expect(actions == [
            .update(onDefault, eventIdentifier: "ev-dflt01", hash: CalendarPlanner.contentHash(onDefault, links: [], availability: .busy)),
        ])
    }

    @Test func hashChangesWithDuration() {
        let base = reminder("hash02", at: "2026-10-02 09:30")
        var longer = base
        longer.durationMinutes = 45
        #expect(CalendarPlanner.contentHash(base, links: []) != CalendarPlanner.contentHash(longer, links: []))
    }
}

struct NotificationPlannerReviewTests {
    @Test func aTriggerChangeYieldsANewRequestId() {
        var waiting = reminder("wait01", at: "2026-10-08 09:30")
        let none = NotificationPlanner.requestId(for: waiting, links: [])
        waiting.trigger = "merged"
        let merged = NotificationPlanner.requestId(for: waiting, links: [])
        waiting.trigger = "approved"
        let approved = NotificationPlanner.requestId(for: waiting, links: [])
        #expect(Set([none, merged, approved]).count == 3)
        #expect(NotificationPlanner.requestId(for: waiting, links: []) == approved)
        #expect(NotificationPlanner.reminderId(fromRequestId: merged) == "wait01")
        #expect(NotificationPlanner.isCurrent(requestId: approved, reminder: waiting))
        #expect(!NotificationPlanner.isCurrent(requestId: merged, reminder: waiting))
        let plan = NotificationPlanner.plan(reminders: [waiting], links: [:], pendingIds: [merged], now: Fixture.now)
        #expect(plan.add.map(\.id) == [approved])
        #expect(plan.remove == [merged])
        #expect(NotificationPlanner.plan(reminders: [waiting], links: [:], pendingIds: [approved], now: Fixture.now).add.isEmpty)
    }

    @Test func aFreshlyFiredReminderKeepsItsOwnNotificationBeyondThree() {
        let missed = (0 ..< 4).map { reminder("m\($0)", at: "2026-10-01 0\($0 + 5):00") }
        var fired = reminder("fire01", at: "2026-10-01 10:00")
        fired.firedAt = fired.dueAt
        fired.firedReason = "MR !412 merged"
        #expect(NotificationPlanner.catchUp(reminders: missed + [fired], alreadyShownIds: [], now: Fixture.now)
            == .summaryAndIndividual(summary: missed, individual: [fired]))
        #expect(NotificationPlanner.catchUp(reminders: Array(missed.prefix(1)) + [fired], alreadyShownIds: [], now: Fixture.now)
            == .individual([missed[0], fired]))
    }

    @Test func keepsAPendingRequestThatIsAboutToFire() {
        let due = reminder("wake01", at: "2026-10-01 10:44")
        let id = NotificationPlanner.requestId(for: due, links: [])
        let plan = NotificationPlanner.plan(reminders: [due], links: [:], pendingIds: [id], now: Fixture.now)
        #expect(plan.remove.isEmpty)
        #expect(plan.add.isEmpty)
    }

    @Test func dropsAPastPendingRequestOnceTheReminderIsDone() {
        let due = reminder("wake02", at: "2026-10-01 10:44", status: .done)
        let plan = NotificationPlanner.plan(
            reminders: [due],
            links: [:],
            pendingIds: [NotificationPlanner.requestId(for: due, links: [])],
            now: Fixture.now
        )
        #expect(plan.remove == [NotificationPlanner.requestId(for: due, links: [])])
    }

    @Test func staleDeliveredBanners() {
        let open = reminder("open01", at: "2026-10-01 10:00")
        var moved = reminder("move01", at: "2026-10-01 10:00")
        let oldId = NotificationPlanner.requestId(for: moved, links: [])
        moved.dueAt = Fixture.date("2026-10-01 12:00")
        let done = reminder("done01", at: "2026-10-01 09:00", status: .done)
        let delivered = [
            NotificationPlanner.requestId(for: open, links: []),
            oldId,
            NotificationPlanner.requestId(for: done, links: []),
            "reminder.summary@1",
        ]
        #expect(NotificationPlanner.staleDelivered(deliveredIds: delivered, reminders: [open, moved, done]) == [
            oldId,
            NotificationPlanner.requestId(for: done, links: []),
        ])
        #expect(!NotificationPlanner.isCurrent(requestId: oldId, reminder: moved))
        #expect(NotificationPlanner.isCurrent(requestId: NotificationPlanner.requestId(for: open, links: []), reminder: open))
    }
}

struct AnnouncementTests {
    @Test func announcesEveryNewOpenReminder() {
        let old = reminder("old001", at: "2026-10-02 09:00")
        let fresh = reminder("new001", at: "2026-10-02 10:00")
        var typed = reminder("cli001", at: "2026-10-02 11:00")
        typed.source = .human
        let done = reminder("done01", at: "2026-10-02 12:00", status: .done)
        let found = NotificationPlanner.newlyAdded(previousIds: ["old001"], reminders: [old, fresh, typed, done])
        #expect(found.map(\.id) == ["new001", "cli001"])
    }

    @Test func announcementsAreNeverStale() {
        #expect(NotificationPlanner.staleDelivered(deliveredIds: ["tickler.new@abc"], reminders: []).isEmpty)
    }

    @Test func ignoresUpdateBanners() {
        let ids = ["tickler.update@available-0.24.0", "tickler.update@result-1798000000"]
        #expect(NotificationPlanner.staleDelivered(deliveredIds: ids, reminders: []).isEmpty)
    }
}

struct AutoRunNotificationTests {
    private func auto(_ id: String, at due: String, status: Reminder.Status = .open) -> Reminder {
        var item = reminder(id, at: due, status: status)
        item.autoRun = "read"
        return item
    }

    @Test func autoRunNotScheduled() {
        let item = auto("auto01", at: "2026-10-01 11:00")
        let pending = NotificationPlanner.requestId(for: item, links: [])
        let plan = NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [], now: Fixture.now)
        #expect(plan.add.isEmpty)
        let stale = NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [pending], now: Fixture.now)
        #expect(stale.remove == [pending])
    }

    @Test func autoRunNoCatchUp() {
        let item = auto("auto01", at: "2026-10-01 09:30")
        #expect(NotificationPlanner.catchUp(reminders: [item], alreadyShownIds: [], now: Fixture.now) == .none)
    }

    /// Background runs off: nothing will run, so an auto-run reminder notifies like a plain one, before and after its due date.
    @Test func autoRunNotifiesWhileBackgroundRunsAreOff() {
        var item = auto("auto01", at: "2026-10-01 11:00")
        let pending = NotificationPlanner.requestId(for: item, links: [])
        let off = NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [], now: Fixture.now, backgroundRunsAllowed: false)
        #expect(off.add.map(\.id) == [pending])
        let kept = NotificationPlanner.plan(
            reminders: [item], links: [:], pendingIds: [pending], now: Fixture.now, backgroundRunsAllowed: false
        )
        #expect(kept.add.isEmpty && kept.remove.isEmpty)
        // Allowed again: the run reports instead, the pending request goes.
        let allowed = NotificationPlanner.plan(
            reminders: [item], links: [:], pendingIds: [pending], now: Fixture.now, backgroundRunsAllowed: true
        )
        #expect(allowed.remove == [pending])
        item.dueAt = Fixture.date("2026-10-01 09:30")
        let missed = NotificationPlanner.catchUp(reminders: [item], alreadyShownIds: [], now: Fixture.now, backgroundRunsAllowed: false)
        #expect(missed == .individual([item]))
    }

    /// #77: a waiting auto-run reminder is told at its fallback deadline like a plain one; it runs only once the event fires.
    @Test func waitingAutoRunNotifiesAtItsDeadline() {
        var item = auto("auto01", at: "2026-10-01 11:00")
        item.trigger = "mr-merged"
        let plan = NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [], now: Fixture.now)
        #expect(plan.add.map(\.id) == [NotificationPlanner.requestId(for: item, links: [])])
        #expect(NotificationPlanner.catchUp(reminders: [item], alreadyShownIds: [], now: Fixture.now) == .none)
        item.dueAt = Fixture.date("2026-10-01 10:00")
        #expect(NotificationPlanner.catchUp(reminders: [item], alreadyShownIds: [], now: Fixture.now) == .individual([item]))
    }

    /// The event fired before the deadline: the run reports, so the deadline request and banner go, with nothing in their place.
    @Test func firedAutoRunDropsItsDeadlineNotification() {
        var waiting = auto("auto01", at: "2026-10-01 12:00")
        waiting.trigger = "mr-merged"
        let deadline = NotificationPlanner.requestId(for: waiting, links: [])
        var fired = waiting
        fired.trigger = nil
        fired.dueAt = Fixture.date("2026-10-01 10:30")
        fired.firedAt = fired.dueAt
        fired.firedReason = "MR !412 merged"
        let plan = NotificationPlanner.plan(reminders: [fired], links: [:], pendingIds: [deadline], now: Fixture.now)
        #expect(plan.add.isEmpty)
        #expect(plan.remove == [deadline])
        #expect(NotificationPlanner.catchUp(reminders: [fired], alreadyShownIds: [], now: Fixture.now) == .none)
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [deadline], reminders: [fired]) == [deadline])
    }

    @Test func runNotificationNotStale() {
        let item = auto("auto01", at: "2026-10-01 09:30")
        let id = NotificationPlanner.runRequestId(reminderId: "auto01", runId: "r1")
        #expect(id == "auto01@run@r1")
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: [item]).isEmpty)
        #expect(NotificationPlanner.reminderId(fromRequestId: id) == "auto01")
        #expect(NotificationPlanner.isRunRequestId(id))
        #expect(!NotificationPlanner.isRunRequestId(NotificationPlanner.requestId(for: item, links: [])))
    }

    @Test func runBannerIsNeverRemoved() {
        let item = auto("auto01", at: "2026-10-01 09:30")
        let banner = NotificationPlanner.runRequestId(reminderId: "auto01", runId: "r1")
        let plan = NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [banner, "gone@x@1"], now: Fixture.now)
        #expect(plan.remove == ["gone@x@1"])
    }

    @Test func conflictBannerKeptWhileReminderOpen() {
        let item = reminder("conf01", at: "2026-10-02 14:00")
        let id = NotificationPlanner.conflictRequestId(for: item, start: Fixture.now)
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: [item]).isEmpty)
    }

    @Test func conflictBannerDroppedWhenReminderClosed() {
        var item = reminder("conf01", at: "2026-10-02 14:00")
        item.status = .done
        let id = NotificationPlanner.conflictRequestId(for: item, start: Fixture.now)
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: [item]) == [id])
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: []) == [id])
    }

    /// #98: the banner names the reminder's time, so a move makes it wrong.
    @Test func conflictBannerDroppedWhenReminderMoves() {
        var item = reminder("conf01", at: "2026-10-02 14:00")
        let meeting = Fixture.date("2026-10-02 13:30")
        let id = NotificationPlanner.conflictRequestId(for: item, start: meeting)
        item.dueAt = Fixture.date("2026-10-02 16:00")
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: [item]) == [id])
        #expect(NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [id], now: Fixture.now).remove.isEmpty)
    }

    /// #98: an id from before the reminder's time was in it cannot tell a move, so it goes.
    @Test func legacyConflictBannerIsDropped() {
        let item = reminder("conf01", at: "2026-10-02 14:00")
        let legacy = "conf01@conflict@\(Int(Fixture.date("2026-10-02 13:30").timeIntervalSince1970))"
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [legacy], reminders: [item]) == [legacy])
    }

    @Test func reminderIdParsesConflictId() {
        let item = reminder("conf01", at: "2026-10-02 14:00")
        let id = NotificationPlanner.conflictRequestId(for: item, start: Fixture.now)
        #expect(id == "conf01@conflict@\(Int(Fixture.now.timeIntervalSince1970))@\(Int(item.dueAt.timeIntervalSince1970))")
        #expect(NotificationPlanner.reminderId(fromRequestId: id) == "conf01")
    }

    @Test func runNotificationStaleWhenDone() {
        let item = auto("auto01", at: "2026-10-01 09:30", status: .done)
        let id = NotificationPlanner.runRequestId(reminderId: "auto01", runId: "r1")
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: [item]) == [id])
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id], reminders: []) == [id])
    }
}

/// #89: the request id covers everything baked into the notification content.
struct NotificationContentIdTests {
    private let ticket = link("cont01", "https://acme.atlassian.net/browse/OPS-1")

    private func id(_ item: Reminder, _ links: [ReminderLink] = []) -> String {
        NotificationPlanner.requestId(for: item, links: links)
    }

    @Test func aTitleEditReplacesThePendingRequest() {
        let before = reminder("cont01", at: "2026-10-02 09:30", title: "Old")
        var after = before
        after.title = "New"
        let plan = NotificationPlanner.plan(reminders: [after], links: [:], pendingIds: [id(before)], now: Fixture.now)
        #expect(plan.add.map(\.id) == [id(after)])
        #expect(plan.remove == [id(before)])
    }

    @Test func idFollowsEverythingTheContentShows() {
        let base = reminder("cont01", at: "2026-10-02 09:30")
        var notes = base
        notes.notes = "first line"
        var project = base
        project.cwd = "/Users/me/src/tickler"
        var sameProject = base
        sameProject.cwd = "/tmp/tickler"
        var fired = base
        fired.firedAt = fired.dueAt
        fired.firedReason = "MR !412 merged"
        let ids = [id(base), id(notes), id(project), id(fired), id(base, [ticket])]
        #expect(Set(ids).count == ids.count)
        #expect(id(sameProject) == id(project))
    }

    @Test func idIgnoresWhatTheContentDoesNotShow() {
        var base = reminder("cont01", at: "2026-10-02 09:30")
        base.notes = "one\ntwo"
        var third = base
        third.notes = "one\n\n  two  \nthree"
        var oldFire = base
        oldFire.firedAt = Fixture.now
        oldFire.firedReason = "MR !412 merged"
        let second = link("cont01", "https://acme.atlassian.net/browse/OPS-2")
        #expect(id(third) == id(base))
        #expect(id(oldFire) == id(base))
        #expect(id(base, [ticket, second]) == id(base, [ticket]))
    }

    @Test func idIsStableAcrossLaunches() {
        let item = reminder("cont01", at: "2026-10-02 09:30")
        #expect(id(item) == "cont01@-@\(contentTagOfTheFixture)@\(Int(item.dueAt.timeIntervalSince1970))")
        #expect(NotificationPlanner.reminderId(fromRequestId: id(item)) == "cont01")
    }

    @Test func anEditKeepsTheDeliveredBannerAndItsActions() {
        let before = reminder("cont01", at: "2026-10-01 10:00", title: "Old")
        var after = before
        after.title = "New"
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [id(before)], reminders: [after]).isEmpty)
        #expect(NotificationPlanner.isCurrent(requestId: id(before), reminder: after))
        #expect(NotificationPlanner.catchUp(reminders: [after], alreadyShownIds: [id(before)], now: Fixture.now) == .none)
    }

    @Test func aPendingRequestAboutToFireIsKeptAfterAnEdit() {
        let before = reminder("cont01", at: "2026-10-01 10:44", title: "Old")
        var after = before
        after.title = "New"
        let plan = NotificationPlanner.plan(reminders: [after], links: [:], pendingIds: [id(before)], now: Fixture.now)
        #expect(plan.remove.isEmpty)
        #expect(plan.add.isEmpty)
    }

    @Test func deliveredUnrecordedMatchesTheReminderTime() {
        let shown = reminder("cont01", at: "2026-10-01 10:00")
        let recorded = reminder("cont02", at: "2026-10-01 10:00", notified: true)
        var moved = reminder("cont03", at: "2026-10-01 10:00")
        let movedId = id(moved)
        moved.dueAt = Fixture.date("2026-10-01 10:30")
        let delivered = [id(shown), id(recorded), movedId]
        #expect(NotificationPlanner.deliveredUnrecorded(deliveredIds: delivered, reminders: [shown, recorded, moved]) == ["cont01"])
    }
}

/// #89: ids written before the content tag existed, `<id>@<trigger tag>@<due epoch>`, still around after an upgrade.
struct NotificationLegacyIdTests {
    private let item = reminder("lega01", at: "2026-10-01 10:00")
    private var legacy: String {
        "lega01@-@\(Int(item.dueAt.timeIntervalSince1970))"
    }

    @Test func aLegacyBannerStaysAndCountsAsShown() {
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [legacy], reminders: [item]).isEmpty)
        #expect(NotificationPlanner.isCurrent(requestId: legacy, reminder: item))
        #expect(NotificationPlanner.catchUp(reminders: [item], alreadyShownIds: [legacy], now: Fixture.now) == .none)
        #expect(NotificationPlanner.deliveredUnrecorded(deliveredIds: [legacy], reminders: [item]) == ["lega01"])
    }

    @Test func aLegacyBannerOfAMovedReminderIsStale() {
        var moved = item
        moved.dueAt = Fixture.date("2026-10-01 12:00")
        #expect(NotificationPlanner.staleDelivered(deliveredIds: [legacy], reminders: [moved]) == [legacy])
        #expect(!NotificationPlanner.isCurrent(requestId: legacy, reminder: moved))
    }

    @Test func aLegacyPendingRequestIsReplacedOrLeftToFire() {
        let future = reminder("lega02", at: "2026-10-02 09:30")
        let futureLegacy = "lega02@-@\(Int(future.dueAt.timeIntervalSince1970))"
        let plan = NotificationPlanner.plan(reminders: [future], links: [:], pendingIds: [futureLegacy], now: Fixture.now)
        #expect(plan.add.map(\.id) == [NotificationPlanner.requestId(for: future, links: [])])
        #expect(plan.remove == [futureLegacy])
        let due = NotificationPlanner.plan(reminders: [item], links: [:], pendingIds: [legacy], now: Fixture.now)
        #expect(due.remove.isEmpty)
        #expect(due.add.isEmpty)
    }
}

/// FNV-1a of "t", three empty fields and "reminder.none.none" joined by U+001F, computed outside Swift.
private let contentTagOfTheFixture = "c4dff3d"

struct NotificationTriggerTests {
    private static var isoWeekCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "fr_FR")
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    @Test(arguments: ["2026-10-01T10:45:00+02:00", "2027-01-04T09:30:00+01:00", "2040-01-03T09:30:00+01:00"])
    func matchesExactlyTheDueDateUnderIsoWeeks(_ due: String) throws {
        let calendar = Self.isoWeekCalendar
        let dueAt = try #require(ISO8601DateFormatter().date(from: due))
        let components = NotificationPlanner.triggerComponents(for: dueAt, calendar: calendar)
        let next = calendar.nextDate(after: dueAt.addingTimeInterval(-86400), matching: components, matchingPolicy: .strict)
        #expect(next == dueAt)
        #expect(components.weekOfYear == nil && components.yearForWeekOfYear == nil)
    }
}
