import Foundation
import GRDB

public struct ReminderLink: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "link"

    public var reminderId: String
    public var position: Int
    public var url: String
    public var kind: LinkKind
    public var label: String
    /// Typed with `--link`: a notes change never removes it. Rows from before the flag count as explicit (#99).
    public var explicit: Bool

    public init(reminderId: String, position: Int, url: String, kind: LinkKind, label: String, explicit: Bool = false) {
        self.reminderId = reminderId
        self.position = position
        self.url = url
        self.kind = kind
        self.label = label
        self.explicit = explicit
    }
}
