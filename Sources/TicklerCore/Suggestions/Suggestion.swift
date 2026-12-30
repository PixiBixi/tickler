import Foundation

/// Why an item is the user's business. Declared in the order the suggestions are listed.
public enum SuggestionKind: Int, Sendable, Comparable {
    case review
    case authored
    case assigned

    public static func < (lhs: SuggestionKind, rhs: SuggestionKind) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// An open MR, PR or issue as fetched. `title` is remote text: shown in the list, never stored in a reminder.
public struct SuggestionItem: Hashable, Sendable {
    public var target: LiveTarget
    public var kind: SuggestionKind
    public var title: String
    public var draft: Bool
    public var updatedAt: Date
    /// Opened by a bot (Renovate, Dependabot): never suggested.
    public var bot: Bool
    /// The GitLab username of the author, validated; used for the web list of the user's merge requests.
    public var author: String?

    public init(
        target: LiveTarget, kind: SuggestionKind, title: String, draft: Bool = false, updatedAt: Date,
        author: String? = nil, bot: Bool = false
    ) {
        self.target = target
        self.kind = kind
        self.title = title
        self.draft = draft
        self.updatedAt = updatedAt
        self.author = author
        self.bot = bot
    }

    /// Built from the validated parts, never the URL the server sent.
    public var url: String {
        target.webURL
    }
}

public extension LiveTarget {
    var webURL: String {
        switch self {
        case let .gitlabMR(host, project, iid): "https://\(host)/\(project)/-/merge_requests/\(iid)"
        case let .jira(host, key): "https://\(host)/browse/\(key)"
        case let .githubPR(owner, repo, number): "https://github.com/\(owner)/\(repo)/pull/\(number)"
        }
    }

    /// `MR !412`, `PR #12` or `PE-123`: what a suggested reminder is named after.
    var reference: String {
        switch self {
        case let .gitlabMR(_, _, iid): "MR !\(iid)"
        case let .jira(_, key): key
        case let .githubPR(_, _, number): "PR #\(number)"
        }
    }

    /// One MR, PR or issue whatever its link looks like: GitLab and GitHub paths are case-insensitive.
    var identity: String {
        webURL.lowercased()
    }

    var host: String {
        switch self {
        case let .gitlabMR(host, _, _), let .jira(host, _): host
        case .githubPR: "github.com"
        }
    }
}

public struct Suggestion: Identifiable, Hashable, Sendable {
    public var item: SuggestionItem
    public var stalled: Bool

    public var id: String {
        item.url
    }
}

/// The user's own items quiet for too long: counted rather than listed.
public struct StaleSummary: Identifiable, Hashable, Sendable {
    public var tool: ExternalTool
    public var host: String
    public var count: Int
    public var url: URL?

    public var id: String {
        "\(tool.rawValue):\(host)"
    }
}

public struct SuggestionPlan: Equatable, Sendable {
    public var suggestions: [Suggestion] = []
    public var stale: [StaleSummary] = []

    public init(suggestions: [Suggestion] = [], stale: [StaleSummary] = []) {
        self.suggestions = suggestions
        self.stale = stale
    }

    public var isEmpty: Bool {
        suggestions.isEmpty && stale.isEmpty
    }
}
