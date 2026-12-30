import CryptoKit
import Foundation
import GRDB

/// Which calendar event mirrors which reminder, as last written by the app.
public struct CalendarMapping: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "calendarEvent"

    public var reminderId: String
    public var eventIdentifier: String
    public var calendarId: String
    public var syncedHash: String

    public init(reminderId: String, eventIdentifier: String, calendarId: String, syncedHash: String) {
        self.reminderId = reminderId
        self.eventIdentifier = eventIdentifier
        self.calendarId = calendarId
        self.syncedHash = syncedHash
    }
}

public enum CalendarAction: Hashable, Sendable {
    case create(Reminder, hash: String)
    case update(Reminder, eventIdentifier: String, hash: String)
    case delete(eventIdentifier: String, reminderId: String)
}

/// One-way sync plan: the app is the source of truth, the calendar is a view of it.
public enum CalendarPlanner {
    public static let pastWindow: TimeInterval = 7 * 86400
    public static let futureWindow: TimeInterval = 60 * 86400

    /// Where an event written for a reminder can sit: the sync window plus a day on each side.
    public static func searchWindow(now: Date) -> DateInterval {
        DateInterval(start: now.addingTimeInterval(-pastWindow - 86400), end: now.addingTimeInterval(futureWindow + 86400))
    }

    /// The event title: the reminder's, behind the prefix chosen in Settings when there is one.
    public static func eventTitle(_ reminder: Reminder, prefix: String) -> String {
        eventTitle(reminder.title, prefix: prefix)
    }

    public static func eventTitle(_ title: String, prefix: String) -> String {
        let prefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        return prefix.isEmpty ? title : "\(prefix) \(title)"
    }

    /// `availability` is the resolved one: a reminder on the default changes its event when the default changes.
    public static func contentHash(
        _ reminder: Reminder, links: [ReminderLink], availability: Reminder.Availability = .free, titlePrefix: String = ""
    ) -> String {
        let due = String(Int(reminder.dueAt.timeIntervalSince1970))
        // Free and an empty prefix add nothing, so events written before those settings existed keep their hash.
        let busy = availability == .busy ? ["busy"] : []
        let title = eventTitle(reminder, prefix: titlePrefix)
        let parts = [title, reminder.notes, due, String(reminder.durationMinutes)] + busy + links.map(\.url)
        let digest = SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// `reminders` must hold every open reminder plus every reminder a mapping points at.
    public static func plan(
        reminders: [Reminder],
        links: [String: [ReminderLink]],
        mappings: [CalendarMapping],
        calendarId: String,
        defaultAvailability: Reminder.Availability = .free,
        titlePrefix: String = "",
        now: Date
    ) -> [CalendarAction] {
        let byId = Dictionary(reminders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let window = now.addingTimeInterval(-pastWindow) ... now.addingTimeInterval(futureWindow)
        func wanted(_ reminder: Reminder) -> Bool {
            reminder.status == .open && window.contains(reminder.dueAt)
        }

        var actions: [CalendarAction] = []
        var mapped: [String: CalendarMapping] = [:]
        for mapping in mappings.sorted(by: { $0.reminderId < $1.reminderId }) {
            guard let reminder = byId[mapping.reminderId], wanted(reminder), mapping.calendarId == calendarId else {
                actions.append(.delete(eventIdentifier: mapping.eventIdentifier, reminderId: mapping.reminderId))
                continue
            }
            mapped[mapping.reminderId] = mapping
        }
        for reminder in reminders.filter(wanted).sorted(by: { $0.dueAt < $1.dueAt }) {
            let hash = contentHash(
                reminder, links: links[reminder.id] ?? [],
                availability: reminder.availability ?? defaultAvailability, titlePrefix: titlePrefix
            )
            if let mapping = mapped[reminder.id] {
                if mapping.syncedHash != hash {
                    actions.append(.update(reminder, eventIdentifier: mapping.eventIdentifier, hash: hash))
                }
            } else {
                actions.append(.create(reminder, hash: hash))
            }
        }
        return actions
    }
}
