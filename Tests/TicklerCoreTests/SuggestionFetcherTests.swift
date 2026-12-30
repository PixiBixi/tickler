import Foundation
import os
import Testing
@testable import TicklerCore

/// Answers by the first argument that matches, and records the command lines.
private final class ListRunner: CommandRunning {
    private let answers: [String: String]
    private let failure: LiveError?
    private let recorded = OSAllocatedUnfairLock(initialState: [[String]]())

    init(_ answers: [String: String] = [:], failure: LiveError? = nil) {
        self.answers = answers
        self.failure = failure
    }

    var calls: [[String]] {
        recorded.withLock { $0 }
    }

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        recorded.withLock { $0.append([tool] + arguments) }
        if let failure {
            throw failure
        }
        let key = answers.keys.first { key in arguments.contains { $0.hasPrefix(key) } }
        return Data((key.flatMap { answers[$0] } ?? "[]").utf8)
    }
}

struct SuggestionFetcherTests {
    private let gitlab = SuggestionSource(tool: .glab, host: "gitlab.example.com", kind: .authored)

    @Test func sourcesFollowTheToolsAndHosts() {
        let sources = SuggestionFetcher.sources(tools: [.glab, .jira], gitlabHosts: ["gitlab.example.com"], jiraHost: "jira.example.com")
        #expect(sources.map(\.kind) == [.review, .authored, .assigned])
        #expect(SuggestionFetcher.sources(tools: [.jira], gitlabHosts: [], jiraHost: nil).isEmpty)
        #expect(SuggestionFetcher.sources(tools: [.gh], gitlabHosts: [], jiraHost: nil).map(\.host) == ["github.com", "github.com"])
    }

    @Test func mergeRequestsOfAnotherHostAreLeftOut() async throws {
        let runner = ListRunner(["merge_requests": """
        [{"web_url":"https://gitlab.example.com/acme/ingress/-/merge_requests/4?x=1","title":"Add probe","draft":false,
          "updated_at":"2026-09-30T08:00:00.000+02:00","author":{"username":"sam"}},
         {"web_url":"https://evil.example.net/acme/ingress/-/merge_requests/5","title":"Other",
          "updated_at":"2026-09-30T08:00:00Z"}]
        """])
        let items = try await SuggestionFetcher(runner: runner).fetch(gitlab)
        #expect(items.map(\.url) == ["https://gitlab.example.com/acme/ingress/-/merge_requests/4"])
        #expect(items.first?.author == "sam")
        #expect(items.first?.updatedAt == Fixture.date("2026-09-30 08:00"))
        #expect(runner.calls == [[
            "glab", "api", "--hostname", "gitlab.example.com", "merge_requests?scope=created_by_me&state=opened&per_page=100",
        ]])
    }

    @Test func reviewRequestsAskWhoIsLoggedInFirst() async throws {
        let runner = ListRunner(["user": #"{"username":"sam.doe"}"#])
        _ = try await SuggestionFetcher(runner: runner).fetch(SuggestionSource(tool: .glab, host: gitlab.host, kind: .review))
        #expect(runner.calls.last?.last == "merge_requests?scope=all&reviewer_username=sam.doe&state=opened&per_page=100")
    }

    @Test func aStrangeUsernameNeverReachesTheQuery() async {
        let runner = ListRunner(["user": #"{"username":"sam&scope=all"}"#])
        await #expect(throws: LiveError.self) {
            try await SuggestionFetcher(runner: runner).fetch(SuggestionSource(tool: .glab, host: "gitlab.example.com", kind: .review))
        }
        #expect(runner.calls.count == 1)
    }

    @Test func pullRequestsAreSearchedByAuthorOrReviewer() async throws {
        let runner = ListRunner(["search": """
        [{"url":"https://github.com/acme/ingress/pull/12","title":"Fix","isDraft":true,"updatedAt":"2026-09-30T08:00:00Z"}]
        """])
        let fetcher = SuggestionFetcher(runner: runner)
        let items = try await fetcher.fetch(SuggestionSource(tool: .gh, host: "github.com", kind: .review))
        #expect(items.map(\.draft) == [true])
        _ = try await fetcher.fetch(SuggestionSource(tool: .gh, host: "github.com", kind: .authored))
        #expect(runner.calls[0].contains("--review-requested=@me"))
        #expect(runner.calls[1].contains("--author=@me"))
    }

    @Test(arguments: [
        (#"{"login":"renovate","is_bot":true}"#, true), (#"{"login":"renovate","type":"Bot","is_bot":false}"#, true),
        (#"{"login":"dependabot[bot]"}"#, true), (#"{"login":"app/dependabot"}"#, true),
        (#"{"login":"sam","type":"User","is_bot":false}"#, false),
    ])
    func pullRequestsOfBotsAreFlagged(author: String, bot: Bool) async throws {
        let runner = ListRunner(["search": """
        [{"url":"https://github.com/acme/ingress/pull/12","title":"Bump","isDraft":false,"updatedAt":"2026-09-30T08:00:00Z",
          "author":\(author)}]
        """])
        let items = try await SuggestionFetcher(runner: runner).fetch(SuggestionSource(tool: .gh, host: "github.com", kind: .review))
        #expect(items.map(\.bot) == [bot])
        #expect(runner.calls.first?.last?.hasSuffix(",author") == true)
    }

    @Test(arguments: [
        (#"{"username":"renovate","bot":true}"#, true), (#"{"username":"project_42_bot_0a1b"}"#, true),
        (#"{"username":"group_7_bot"}"#, true), (#"{"username":"sam"}"#, false),
    ])
    func mergeRequestsOfBotsAreFlagged(author: String, bot: Bool) async throws {
        let runner = ListRunner(["merge_requests": """
        [{"web_url":"https://gitlab.example.com/acme/ingress/-/merge_requests/4","title":"Bump",
          "updated_at":"2026-09-30T08:00:00Z","author":\(author)}]
        """])
        let items = try await SuggestionFetcher(runner: runner).fetch(gitlab)
        #expect(items.map(\.bot) == [bot])
    }

    @Test func jiraIssuesLinkToTheConfiguredServer() async throws {
        let runner = ListRunner(["issue": """
        [{"key":"OPS-7","fields":{"summary":"Rotate","updated":"2026-09-30T08:00:00.000+0200"}}]
        """])
        let source = SuggestionSource(tool: .jira, host: "acme.atlassian.net", kind: .assigned)
        let items = try await SuggestionFetcher(runner: runner).fetch(source)
        #expect(items.map(\.url) == ["https://acme.atlassian.net/browse/OPS-7"])
        #expect(items.first?.updatedAt == Fixture.date("2026-09-30 08:00"))
    }

    @Test func anEmptyJiraListIsNotAFailure() async throws {
        let empty = LiveError.failed(tool: "jira", message: "No result found for given query in project \"OPS\"")
        let source = SuggestionSource(tool: .jira, host: "acme.atlassian.net", kind: .assigned)
        #expect(try await SuggestionFetcher(runner: ListRunner(failure: empty)).fetch(source).isEmpty)
        let refused = LiveError.failed(tool: "jira", message: "401 Unauthorized")
        await #expect(throws: refused) { try await SuggestionFetcher(runner: ListRunner(failure: refused)).fetch(source) }
    }

    @Test func anUnexpectedAnswerThrows() async {
        let runner = ListRunner(["merge_requests": #"{"message":"401 Unauthorized"}"#])
        await #expect(throws: LiveError.unreadable("merge requests")) { try await SuggestionFetcher(runner: runner).fetch(gitlab) }
    }
}
