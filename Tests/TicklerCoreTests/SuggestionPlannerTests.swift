import Foundation
import Testing
@testable import TicklerCore

struct SuggestionPlannerTests {
    private let now = Fixture.now

    private func mr(_ iid: Int, _ kind: SuggestionKind = .authored, days: Double = 1, draft: Bool = false) -> SuggestionItem {
        SuggestionItem(
            target: .gitlabMR(host: "gitlab.example.com", project: "acme/ingress", iid: iid), kind: kind, title: "Remote \(iid)",
            draft: draft, updatedAt: now.addingTimeInterval(-days * 86400), author: "sam"
        )
    }

    private func plan(_ items: [SuggestionItem], links: [String] = [], dismissed: Set<String> = []) -> SuggestionPlan {
        SuggestionPlanner.plan(
            items: items, openLinks: LinkExtractor.links(reminderId: "a", notes: "", explicit: links), dismissed: dismissed, now: now
        )
    }

    private func ids(_ plan: SuggestionPlan) -> [String] {
        plan.suggestions.map(\.item.target.reference)
    }

    @Test func reviewsComeFirstThenTheMostRecent() {
        let ticket = SuggestionItem(
            target: .jira(host: "acme.atlassian.net", key: "OPS-7"), kind: .assigned, title: "Ticket", updatedAt: now
        )
        let items = [ticket, mr(1, days: 3), mr(2, days: 1), mr(3, .review, days: 9), mr(4, .review, days: 2)]
        #expect(ids(plan(items)) == ["MR !4", "MR !3", "MR !2", "MR !1", "OPS-7"])
    }

    @Test func draftsAreLeftOut() {
        #expect(plan([mr(1, draft: true), mr(2, days: 30, draft: true)]).isEmpty)
    }

    @Test func botItemsAreNeitherSuggestedNorCounted() {
        var recent = mr(1, .review)
        var old = mr(2, days: 30)
        recent.bot = true
        old.bot = true
        #expect(plan([recent, old]).isEmpty)
        #expect(ids(plan([recent, mr(3)])) == ["MR !3"])
    }

    @Test func aLinkOfAnOpenReminderRemovesTheItemWhateverItsForm() {
        let link = "https://gitlab.example.com/Acme/Ingress/-/merge_requests/1/diffs?view=parallel"
        #expect(ids(plan([mr(1), mr(2)], links: [link])) == ["MR !2"])
    }

    @Test func dismissedItemsStayOut() {
        #expect(ids(plan([mr(1), mr(2)], dismissed: [mr(1).url])) == ["MR !2"])
        #expect(plan([mr(1, days: 40)], dismissed: [mr(1).url]).isEmpty)
    }

    @Test func anItemFetchedTwiceIsListedOnceAsAReview() {
        let plan = plan([mr(1), mr(1, .review)])
        #expect(plan.suggestions.map(\.item.kind) == [.review])
    }

    @Test(arguments: [(0.0, false), (4.9, false), (5.0, true), (14.0, true)])
    func stalledFromFiveDays(days: Double, stalled: Bool) {
        #expect(plan([mr(1, days: days)]).suggestions.map(\.stalled) == [stalled])
    }

    @Test func olderItemsAreCountedPerServerWithTheWebList() throws {
        let pull = SuggestionItem(
            target: .githubPR(owner: "acme", repo: "ingress", number: 3), kind: .authored, title: "PR",
            updatedAt: now.addingTimeInterval(-20 * 86400)
        )
        let plan = plan([mr(1, days: 14.1), mr(2, days: 90), pull])
        #expect(plan.suggestions.isEmpty)
        #expect(plan.stale.map(\.count) == [1, 2])
        #expect(plan.stale.map(\.tool) == [.gh, .glab])
        #expect(plan.stale[0].url?.absoluteString == "https://github.com/pulls")
        let list = try #require(plan.stale[1].url)
        #expect(list.absoluteString == "https://gitlab.example.com/dashboard/merge_requests?author_username=sam")
    }

    @Test func oldReviewRequestsAreNeitherSuggestedNorCounted() {
        #expect(plan([mr(1, .review, days: 20)]).isEmpty)
    }

    @Test func oldTicketsLinkToTheJiraSearch() throws {
        let ticket = SuggestionItem(
            target: .jira(host: "acme.atlassian.net", key: "OPS-7"), kind: .assigned, title: "Ticket",
            updatedAt: now.addingTimeInterval(-30 * 86400)
        )
        let url = try #require(plan([ticket]).stale.first?.url)
        #expect(url.host() == "acme.atlassian.net")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == SuggestionFetcher.jiraQuery)
    }
}

struct SuggestionDraftTests {
    private func draft(_ target: LiveTarget, _ kind: SuggestionKind) -> ReminderDraft {
        let item = SuggestionItem(target: target, kind: kind, title: "Remote title", updatedAt: Fixture.now)
        return SuggestionDraft.make(
            Suggestion(item: item, stalled: false), title: "Follow \(target.reference)", now: Fixture.now,
            calendar: Fixture.calendar, schedule: .standard
        )
    }

    @Test func ownMergeRequestWaitsForItsApproval() {
        let draft = draft(.gitlabMR(host: "gitlab.example.com", project: "acme/ingress", iid: 412), .authored)
        #expect(draft.title == "Follow MR !412")
        #expect(draft.notes.isEmpty)
        #expect(draft.links == ["https://gitlab.example.com/acme/ingress/-/merge_requests/412"])
        #expect(draft.trigger == .approved)
        #expect(draft.dueAt == Trigger.defaultDeadline(after: Fixture.now, calendar: Fixture.calendar))
        #expect(draft.notBefore == draft.dueAt)
        #expect(!draft.fixed)
    }

    @Test(arguments: [SuggestionKind.review, .assigned])
    func reviewsAndIssuesAreDueNowWithoutTrigger(kind: SuggestionKind) {
        let draft = draft(.githubPR(owner: "acme", repo: "ingress", number: 12), kind)
        #expect(draft.trigger == nil)
        #expect(draft.dueAt == Fixture.now)
    }

    @Test func referencesComeFromTheLinkParts() {
        #expect(LiveTarget.githubPR(owner: "acme", repo: "ingress", number: 12).reference == "PR #12")
        #expect(LiveTarget.jira(host: "acme.atlassian.net", key: "PE-123").reference == "PE-123")
    }
}
