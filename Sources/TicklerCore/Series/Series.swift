import Foundation
import GRDB

/// A repeat rule and the template its occurrences (ordinary reminders with `seriesId`) are made from.
public struct Series: Codable, Hashable, Sendable, Identifiable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "series"

    public enum Status: String, Codable, Sendable {
        case active
        case stopped
        /// Past its `until`: nothing left to generate.
        case ended
    }

    public var id: String
    /// `SeriesRule.canonical`.
    public var rule: String
    /// The first occurrence; its time of day is every occurrence's.
    public var anchorAt: Date
    public var until: Date?
    public var status: Status
    public var title: String
    public var notes: String
    /// JSON array of the explicit link URLs.
    public var links: String
    public var sessionId: String?
    public var cwd: String?
    public var resumePrompt: String?
    public var autoRun: String?
    public var fresh: Bool
    public var durationMinutes: Int
    public var fixed: Bool
    /// The last occurrence date created.
    public var generatedThrough: Date?
    public var createdAt: Date
    public var updatedAt: Date
    /// JSON array of the `ClaudeArgs` entries every occurrence gets; nil when none.
    public var claudeArgs: String? = nil // swiftlint:disable:this implicit_optional_initialization

    public var parsedRule: SeriesRule? {
        SeriesRule(canonical: rule)
    }

    public var pattern: SeriesPattern? {
        parsedRule.map { SeriesPattern(rule: $0, anchor: anchorAt, until: until) }
    }

    public var explicitLinks: [String] {
        (try? JSONDecoder().decode([String].self, from: Data(links.utf8))) ?? []
    }
}
