import Foundation
import Testing
@testable import TicklerCore

struct CalendarTitlePrefixTests {
    private let reminder: Reminder = {
        let date = Fixture.date("2026-10-02 09:30")
        return Reminder(
            id: "pref01", title: "check the rollout", notes: "", dueAt: date, originalDueAt: date, rescheduleCount: 0,
            status: .open, sessionId: nil, cwd: nil, source: .claude, externalRef: nil, notifiedAt: nil,
            doneAt: nil, createdAt: Fixture.now, updatedAt: Fixture.now
        )
    }()

    @Test func prefixGoesBeforeTheTitle() {
        #expect(CalendarPlanner.eventTitle(reminder, prefix: "") == "check the rollout")
        #expect(CalendarPlanner.eventTitle(reminder, prefix: "  ") == "check the rollout")
        #expect(CalendarPlanner.eventTitle(reminder, prefix: " [T] ") == "[T] check the rollout")
    }

    @Test func anEmptyPrefixKeepsTheHash() {
        #expect(CalendarPlanner.contentHash(reminder, links: [], titlePrefix: " ") == CalendarPlanner.contentHash(reminder, links: []))
    }

    @Test func aPrefixChangeUpdatesTheEvent() {
        let mapping = CalendarMapping(
            reminderId: reminder.id, eventIdentifier: "ev-pref01", calendarId: "cal",
            syncedHash: CalendarPlanner.contentHash(reminder, links: [])
        )
        let actions = CalendarPlanner.plan(
            reminders: [reminder], links: [:], mappings: [mapping], calendarId: "cal", titlePrefix: "[T]", now: Fixture.now
        )
        #expect(actions == [
            .update(reminder, eventIdentifier: "ev-pref01", hash: CalendarPlanner.contentHash(reminder, links: [], titlePrefix: "[T]")),
        ])
    }
}
