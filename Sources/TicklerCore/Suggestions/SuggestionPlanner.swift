import Foundation

/// Which fetched items to propose, and which only to count.
public enum SuggestionPlanner {
    /// An item quiet for longer is counted, not suggested.
    static let window: TimeInterval = 14 * 86400
    static let stalledAfter: TimeInterval = 5 * 86400

    public static func plan(
        items: [SuggestionItem], openLinks: [ReminderLink], dismissed: Set<String>, now: Date
    ) -> SuggestionPlan {
        var seen = identities(openLinks).union(identities(dismissed.map(link)))
        var suggestions: [Suggestion] = []
        var old: [SuggestionItem] = []
        // Sorted before the duplicates go: an item both to review and assigned stays a review.
        for item in items.sorted(by: precedes) where !item.draft && !item.bot && seen.insert(item.target.identity).inserted {
            let age = now.timeIntervalSince(item.updatedAt)
            if age <= window {
                suggestions.append(Suggestion(item: item, stalled: age >= stalledAfter))
            } else if item.kind != .review {
                old.append(item)
            }
        }
        return SuggestionPlan(suggestions: suggestions, stale: summaries(old))
    }

    private static func precedes(_ lhs: SuggestionItem, _ rhs: SuggestionItem) -> Bool {
        if lhs.kind != rhs.kind {
            return lhs.kind < rhs.kind
        }
        if lhs.updatedAt != rhs.updatedAt {
            return lhs.updatedAt > rhs.updatedAt
        }
        return lhs.url < rhs.url
    }

    private static func link(_ url: String) -> ReminderLink {
        let kind = URL(string: url).map { LinkExtractor.classify($0).kind } ?? .other
        return ReminderLink(reminderId: "", position: 0, url: url, kind: kind, label: "", explicit: true)
    }

    private static func identities(_ links: [ReminderLink]) -> Set<String> {
        Set(links.compactMap { LiveTarget(link: $0)?.identity })
    }

    private static func summaries(_ items: [SuggestionItem]) -> [StaleSummary] {
        Dictionary(grouping: items) { "\($0.target.tool.rawValue):\($0.target.host)" }
            .sorted { $0.key < $1.key }
            .compactMap { _, group in
                group.first.map { first in
                    StaleSummary(tool: first.target.tool, host: first.target.host, count: group.count, url: listURL(group))
                }
            }
    }

    /// The web list of the user's open items. `LiveTarget` already checked the host.
    private static func listURL(_ group: [SuggestionItem]) -> URL? {
        guard let target = group.first?.target else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = target.host
        switch target {
        case .gitlabMR:
            components.path = "/dashboard/merge_requests"
            components.queryItems = group.compactMap(\.author).first.map { [URLQueryItem(name: "author_username", value: $0)] }
        case .githubPR:
            components.path = "/pulls"
        case .jira:
            components.path = "/issues/"
            components.queryItems = [URLQueryItem(name: "jql", value: SuggestionFetcher.jiraQuery)]
        }
        return components.url
    }
}
