import Foundation
import Testing
@testable import TicklerCore

struct TriggerTests {
    @Test func parsesEveryForm() {
        #expect(Trigger("merged") == .merged)
        #expect(Trigger(" Pipeline-Green ") == .pipelineGreen)
        #expect(Trigger("pipeline-failed") == .pipelineFailed)
        #expect(Trigger("approved") == .approved)
        #expect(Trigger("jira:done") == .jiraDone)
        #expect(Trigger("JIRA:Done") == .jiraDone)
        #expect(Trigger("jira:In Review") == .jiraStatus("In Review"))
        #expect(Trigger("jira: In Review ") == .jiraStatus("In Review"))
    }

    @Test func rejectsUnknownForms() {
        #expect(Trigger("") == nil)
        #expect(Trigger("green") == nil)
        #expect(Trigger("jira:") == nil)
        #expect(Trigger("jira:  ") == nil)
        #expect(Trigger("jira:a\nb") == nil)
        // The name is copied into the resume message: no escape sequence, no invisible character.
        #expect(Trigger("jira:In\u{1B}[31m Review") == nil)
        #expect(Trigger("jira:In\u{200B}Review") == nil)
        #expect(Trigger("jira:In\u{202E}Review") == nil)
    }

    @Test func rawValueRoundTrips() {
        let all: [Trigger] = [.merged, .pipelineGreen, .pipelineFailed, .approved, .jiraDone, .jiraStatus("In Review")]
        for trigger in all {
            #expect(Trigger(trigger.rawValue) == trigger)
        }
        #expect(Trigger.jiraStatus("In Review").rawValue == "jira:In Review")
    }

    @Test func supportedLinkKinds() {
        #expect(Trigger.merged.supports(.gitlabMR))
        #expect(Trigger.approved.supports(.githubPR))
        #expect(!Trigger.pipelineGreen.supports(.jira))
        #expect(Trigger.jiraDone.supports(.jira))
        #expect(!Trigger.jiraStatus("x").supports(.gitlabMR))
        #expect(!Trigger.merged.supports(.slack))
    }

    @Test func defaultDeadlineSkipsWeekends() {
        // Fixture.now is Thursday 2026-10-01 10:45: Fri 2, Mon 5, Tue 6.
        #expect(Trigger.defaultDeadline(after: Fixture.now, calendar: Fixture.calendar) == Fixture.date("2026-10-06 09:30"))
        #expect(Trigger.defaultDeadline(after: Fixture.date("2026-10-02 18:00"), calendar: Fixture.calendar)
            == Fixture.date("2026-10-07 09:30"))
        #expect(Trigger.defaultDeadline(after: Fixture.date("2026-10-03 12:00"), calendar: Fixture.calendar)
            == Fixture.date("2026-10-07 09:30"))
    }

    @Test func defaultDeadlineFollowsSchedule() {
        let schedule = WorkSchedule(
            workingDays: [2, 4], start: TimeOfDay(minutes: 10 * 60), end: TimeOfDay(minutes: 18 * 60), defaultDurationMinutes: 15
        )
        // From Thursday 2026-10-01: Mon 5, Wed 7, Mon 12.
        #expect(Trigger.defaultDeadline(after: Fixture.now, calendar: Fixture.calendar, schedule: schedule)
            == Fixture.date("2026-10-12 10:00"))
    }
}
