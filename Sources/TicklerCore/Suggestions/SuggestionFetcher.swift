import Foundation

/// One list to ask one server for.
public struct SuggestionSource: Hashable, Sendable {
    public var tool: ExternalTool
    public var host: String
    public var kind: SuggestionKind

    public init(tool: ExternalTool, host: String, kind: SuggestionKind) {
        self.tool = tool
        self.host = host
        self.kind = kind
    }
}

/// Asks glab, gh and jira for the user's open items. One page of 100 each.
public struct SuggestionFetcher: Sendable {
    static let jiraQuery = #"assignee = currentUser() AND statusCategory = "In Progress""#
    /// A list takes longer to answer than a single status.
    static let timeout: TimeInterval = 30

    let runner: CommandRunning

    public init(runner: CommandRunning) {
        self.runner = runner
    }

    /// What `tools` can be asked: GitLab per host glab is logged in to, Jira on its configured server.
    public static func sources(tools: Set<ExternalTool>, gitlabHosts: Set<String>, jiraHost: String?) -> [SuggestionSource] {
        var sources: [SuggestionSource] = []
        if tools.contains(.glab) {
            sources += gitlabHosts.sorted().flatMap { host in
                [SuggestionKind.review, .authored].map { SuggestionSource(tool: .glab, host: host, kind: $0) }
            }
        }
        if tools.contains(.gh) {
            sources += [SuggestionKind.review, .authored].map { SuggestionSource(tool: .gh, host: "github.com", kind: $0) }
        }
        if tools.contains(.jira), let jiraHost {
            sources.append(SuggestionSource(tool: .jira, host: jiraHost, kind: .assigned))
        }
        return sources
    }

    public func fetch(_ source: SuggestionSource) async throws -> [SuggestionItem] {
        switch source.tool {
        case .glab: try await mergeRequests(source)
        case .gh: try await pullRequests(source)
        case .jira: try await issues(source)
        }
    }

    private func run(_ tool: ExternalTool, _ arguments: [String]) async throws -> Data {
        try await runner.run(tool.rawValue, arguments, timeout: Self.timeout)
    }

    // MARK: GitLab

    private func mergeRequests(_ source: SuggestionSource) async throws -> [SuggestionItem] {
        var query = "scope=created_by_me"
        if source.kind == .review {
            query = try await "scope=all&reviewer_username=\(username(on: source.host))"
        }
        let data = try await run(.glab, ["api", "--hostname", source.host, "merge_requests?\(query)&state=opened&per_page=100"])
        return try SuggestionParser.mergeRequests(data, source: source)
    }

    private func username(on host: String) async throws -> String {
        let data = try await run(.glab, ["api", "--hostname", host, "user"])
        let name = try ToolCheck.account(of: .glab, from: data)
        guard SuggestionParser.isGitLabUsername(name) else { throw LiveError.unreadable("glab account") }
        return name
    }

    // MARK: GitHub

    private func pullRequests(_ source: SuggestionSource) async throws -> [SuggestionItem] {
        let filter = source.kind == .review ? "--review-requested=@me" : "--author=@me"
        let data = try await run(.gh, [
            "search", "prs", filter, "--state=open", "--limit", "100", "--json", "url,title,isDraft,updatedAt,number,repository,author",
        ])
        return try SuggestionParser.pullRequests(data, source: source)
    }

    // MARK: Jira

    private func issues(_ source: SuggestionSource) async throws -> [SuggestionItem] {
        do {
            // Naming `project` in the query makes jira-cli drop its own default project filter.
            let data = try await run(.jira, [
                "issue", "list", "-q", "project IS NOT EMPTY AND \(Self.jiraQuery)", "--paginate", "100", "--raw",
            ])
            return try SuggestionParser.issues(data, source: source)
        } catch let LiveError.failed(_, message) where message.contains("No result found") {
            // jira-cli reports an empty list as a failure.
            return []
        }
    }
}
