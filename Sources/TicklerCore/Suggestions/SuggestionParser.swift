import Foundation

/// Reads the lists. An item whose URL is not on the server that was asked is left out.
enum SuggestionParser {
    private struct MergeRequest: Decodable {
        struct Author: Decodable {
            var username: String?
            var bot: Bool?
        }

        var webURL: String
        var title: String
        var draft: Bool?
        var updatedAt: String
        var author: Author?

        enum CodingKeys: String, CodingKey {
            case webURL = "web_url"
            case title, draft, author
            case updatedAt = "updated_at"
        }
    }

    private struct PullRequest: Decodable {
        struct Author: Decodable {
            var login: String?
            var type: String?
            var isBot: Bool?

            enum CodingKeys: String, CodingKey {
                case login, type
                case isBot = "is_bot"
            }
        }

        var author: Author?
        var url: String
        var title: String
        var isDraft: Bool
        var updatedAt: String
    }

    private struct Issue: Decodable {
        struct Fields: Decodable {
            var summary: String
            var updated: String
        }

        var key: String
        var fields: Fields
    }

    static func isGitLabUsername(_ name: String) -> Bool {
        name.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]{0,254}/) != nil
    }

    /// GitLab's lists may leave `bot` out: access token users are also known by their generated name.
    private static func isBot(_ author: MergeRequest.Author?) -> Bool {
        author?.bot == true || author?.username?.wholeMatch(of: /(project|group)_[0-9]+_bot(_[0-9a-z]+)?/) != nil
    }

    /// gh derives `is_bot` from a missing id, which search results of a bot can carry: the type and login also tell.
    private static func isBot(_ author: PullRequest.Author?) -> Bool {
        guard let author else { return false }
        let login = author.login ?? ""
        return author.isBot == true || author.type == "Bot" || login.hasSuffix("[bot]") || login.hasPrefix("app/")
    }

    static func mergeRequests(_ data: Data, source: SuggestionSource) throws -> [SuggestionItem] {
        try decode([MergeRequest].self, data, "merge requests").compactMap { mr in
            let author = mr.author?.username.flatMap { isGitLabUsername($0) ? $0 : nil }
            var found = item(source, url: mr.webURL, title: mr.title, draft: mr.draft ?? false, updated: mr.updatedAt, author: author)
            found?.bot = isBot(mr.author)
            return found
        }
    }

    static func pullRequests(_ data: Data, source: SuggestionSource) throws -> [SuggestionItem] {
        try decode([PullRequest].self, data, "pull requests").compactMap { pr in
            var found = item(source, url: pr.url, title: pr.title, draft: pr.isDraft, updated: pr.updatedAt)
            found?.bot = isBot(pr.author)
            return found
        }
    }

    static func issues(_ data: Data, source: SuggestionSource) throws -> [SuggestionItem] {
        try decode([Issue].self, data, "issues").compactMap { issue in
            item(source, url: "https://\(source.host)/browse/\(issue.key)", title: issue.fields.summary, updated: issue.fields.updated)
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data, _ what: String) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw LiveError.unreadable(what)
        }
    }

    private static func item(
        _ source: SuggestionSource, url: String, title: String, draft: Bool = false, updated: String, author: String? = nil
    ) -> SuggestionItem? {
        guard let parsed = URL(string: url), let updatedAt = date(updated) else { return nil }
        let link = ReminderLink(
            reminderId: "", position: 0, url: url, kind: LinkExtractor.classify(parsed).kind, label: "", explicit: true
        )
        guard let target = LiveTarget(link: link), target.tool == source.tool, target.host == source.host else { return nil }
        return SuggestionItem(target: target, kind: source.kind, title: title, draft: draft, updatedAt: updatedAt, author: author)
    }

    /// GitLab and GitHub send `Z` or `+01:00`, with or without milliseconds; Jira sends `+0100`.
    static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd'T'HH:mm:ss.SSSZ"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) {
                return date
            }
        }
        return nil
    }
}
