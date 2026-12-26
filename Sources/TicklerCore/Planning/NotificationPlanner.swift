import Foundation

/// The notification action set of a reminder. Categories are static in UserNotifications,
/// so each combination of "has a ticket" and "has a Slack thread or another link" is its own category.
public enum NotificationCategory: String, CaseIterable, Sendable {
    case plain = "reminder.none.none"
    case slack = "reminder.none.slack"
    case link = "reminder.none.link"
    case ticket = "reminder.ticket.none"
    case ticketSlack = "reminder.ticket.slack"
    case ticketLink = "reminder.ticket.link"
    /// A finished background run: open its result or mark the reminder done.
    case autoRunResult = "reminder.run.result"
    /// A failed or skipped background run: resume the session or run again.
    case autoRunFailed = "reminder.run.failed"

    public static let summaryIdentifier = "reminder.summary"
    /// "Claude added a reminder" banners: informational, never tied to a due time.
    public static let announcementPrefix = "tickler.new"
    /// Update banners: an available version, an upgrade result. Never tied to a reminder.
    public static let updatePrefix = "tickler.update"

    public var isAutoRun: Bool {
        self == .autoRunResult || self == .autoRunFailed
    }

    public var hasTicket: Bool {
        self == .ticket || self == .ticketSlack || self == .ticketLink
    }

    public var hasSlack: Bool {
        self == .slack || self == .ticketSlack
    }

    public var hasLink: Bool {
        self == .link || self == .ticketLink
    }

    public static func `for`(links: [ReminderLink]) -> NotificationCategory {
        let targets = LinkTargets(links: links)
        switch (targets.ticket != nil, targets.slack != nil, targets.other != nil) {
        case (true, true, _): return .ticketSlack
        case (true, false, true): return .ticketLink
        case (true, false, false): return .ticket
        case (false, true, _): return .slack
        case (false, false, true): return .link
        case (false, false, false): return .plain
        }
    }
}

/// Which link each "Open" action opens: the first Jira ticket, the first Slack thread,
/// and the first remaining link, the last one only offered when there is no Slack thread.
public struct LinkTargets: Sendable {
    public let ticket: ReminderLink?
    public let slack: ReminderLink?
    public let other: ReminderLink?

    public init(links: [ReminderLink]) {
        let sorted = links.sorted { $0.position < $1.position }
        ticket = sorted.first { $0.kind == .jira }
        slack = sorted.first { $0.kind == .slack }
        other = slack == nil ? sorted.first { $0.kind != .jira && $0.kind != .slack } : nil
    }
}

public struct PlannedNotification: Hashable, Sendable {
    public let id: String
    public let reminder: Reminder
    public let category: NotificationCategory
}

public enum CatchUp: Equatable, Sendable {
    case none
    case individual([Reminder])
    case summary([Reminder])
    /// A summary plus one notification each for the freshly fired ones, whose reason a summary would drop.
    case summaryAndIndividual(summary: [Reminder], individual: [Reminder])
}

/// Decides which notification requests should exist; the app applies the difference to UNUserNotificationCenter.
public enum NotificationPlanner {
    /// macOS keeps at most 64 pending requests per app.
    public static let pendingLimit = 64
    public static let individualCatchUpLimit = 3

    /// `<id>@<trigger tag>@<content tag>@<due epoch>`: changes with the due date, the trigger and the text and actions
    /// the notification shows, so an edited reminder gets a fresh request instead of a stale one (#89).
    public static func requestId(for reminder: Reminder, links: [ReminderLink]) -> String {
        let content = contentTag(reminder, category: .for(links: links))
        return "\(reminder.id)@\(triggerTag(reminder.trigger))@\(content)@\(Int(reminder.dueAt.timeIntervalSince1970))"
    }

    /// `<id>@<trigger tag>@<due epoch>`: which firing a request stands for, whatever its text. It is also the whole id
    /// written before the content tag existed, so banners from an older version still match their reminder.
    private static func slot(of reminder: Reminder) -> String {
        "\(reminder.id)@\(triggerTag(reminder.trigger))@\(Int(reminder.dueAt.timeIntervalSince1970))"
    }

    /// Nil for the ids that are not a due notification: run and conflict banners, summaries, announcements.
    private static func slot(ofRequestId requestId: String) -> String? {
        guard !requestId.contains(runMarker), !requestId.contains(conflictMarker),
              !requestId.hasPrefix(NotificationCategory.summaryIdentifier),
              !requestId.hasPrefix(NotificationCategory.announcementPrefix),
              !requestId.hasPrefix(NotificationCategory.updatePrefix) else { return nil }
        let parts = requestId.split(separator: "@", omittingEmptySubsequences: false)
        switch parts.count {
        case 3: return requestId
        case 4: return [parts[0], parts[1], parts[3]].joined(separator: "@")
        default: return nil
        }
    }

    /// Everything `NotificationService.content(for:category:)` shows besides the trigger and the due date,
    /// which have their own segments. The time zone and the language are left out: they are not the reminder's.
    private static func contentTag(_ reminder: Reminder, category: NotificationCategory) -> String {
        let fields = [reminder.title, reminder.project ?? "", reminder.firedLead ?? "", Reminder.preview(reminder.notes), category.rawValue]
        return stableHash(fields.joined(separator: "\u{1F}"))
    }

    /// "-" without a trigger, else a stable hash of it.
    private static func triggerTag(_ trigger: String?) -> String {
        trigger.map(stableHash) ?? "-"
    }

    /// FNV-1a: the id outlives the process, and `hashValue` changes per launch.
    private static func stableHash(_ text: String) -> String {
        String(text.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }, radix: 16)
    }

    /// `<id>@run@<runId>`: the banner of a finished background run, kept while its reminder is open.
    public static func runRequestId(reminderId: String, runId: String) -> String {
        "\(reminderId)@run@\(runId)"
    }

    private static let runMarker = "@run@"
    private static let conflictMarker = "@conflict@"

    /// `<id>@conflict@<meeting start epoch>@<due epoch>`: the banner of a fixed reminder over a meeting, kept while
    /// its reminder is open at the time the banner names (#98).
    public static func conflictRequestId(for reminder: Reminder, start: Date) -> String {
        "\(reminder.id)\(conflictMarker)\(Int(start.timeIntervalSince1970))@\(Int(reminder.dueAt.timeIntervalSince1970))"
    }

    /// An id without the due epoch, from an older version, cannot tell a move: it counts as stale.
    private static func isCurrentConflict(_ requestId: String, open: [String: Reminder]) -> Bool {
        let parts = requestId.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 4, let reminder = open[String(parts[0])] else { return false }
        return parts[3] == "\(Int(reminder.dueAt.timeIntervalSince1970))"
    }

    public static func isRunRequestId(_ requestId: String) -> Bool {
        requestId.contains(runMarker)
    }

    /// Auto-run reminders get no due notification, their run reports instead; except while waiting for their event (#77):
    /// the fallback deadline notifies, since the prompt may assume the event happened. With background runs off
    /// nothing will run, so they notify like any reminder.
    private static func notifiable(_ reminders: [Reminder], backgroundRunsAllowed: Bool) -> [Reminder] {
        guard backgroundRunsAllowed else { return reminders }
        return reminders.filter { $0.autoRun == nil || $0.isWaiting }
    }

    /// What a due notification's calendar trigger matches: the wall-clock fields and the time zone, so the instant
    /// stays absolute when travelling. The week fields `dateComponents(in:from:)` adds contradict the date under ISO
    /// weeks (fr_FR, 2027-01-04): the trigger then never matches, and the reminder notifies again on every reconcile.
    public static func triggerComponents(for dueAt: Date, calendar: Calendar = .current) -> DateComponents {
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: dueAt)
        components.timeZone = calendar.timeZone
        return components
    }

    public static func reminderId(fromRequestId requestId: String) -> String {
        String(requestId.split(separator: "@").first ?? Substring(requestId))
    }

    public static func plan(
        reminders: [Reminder],
        links: [String: [ReminderLink]],
        pendingIds: Set<String>,
        now: Date,
        limit: Int = pendingLimit,
        backgroundRunsAllowed: Bool = true
    ) -> (add: [PlannedNotification], remove: [String]) {
        let reminders = notifiable(reminders, backgroundRunsAllowed: backgroundRunsAllowed)
        let wanted = reminders
            .filter { $0.status == .open && $0.dueAt > now }
            .sorted { $0.dueAt < $1.dueAt }
            .prefix(limit)
            .map {
                let links = links[$0.id] ?? []
                return PlannedNotification(id: requestId(for: $0, links: links), reminder: $0, category: .for(links: links))
            }
        // A pending request already past due is about to fire (Mac waking up): keep it while it is still for that firing,
        // even with older text, since replacing it now would leave the notification to the next catch-up.
        let current = currentSlots(reminders)
        let keep = Set(wanted.map(\.id)).union(pendingIds.filter { isCurrent($0, in: current) && !isFuture($0, now: now) })
        return (
            add: wanted.filter { !pendingIds.contains($0.id) },
            remove: pendingIds.subtracting(keep).filter { !isRunRequestId($0) && !$0.contains(conflictMarker) }.sorted()
        )
    }

    /// Delivered banners that no longer match an open reminder at its current time: done, deleted or rescheduled.
    /// An edit of the text keeps the banner: it was shown already, and removing it would lose the notification.
    public static func staleDelivered(deliveredIds: [String], reminders: [Reminder]) -> [String] {
        let current = currentSlots(reminders)
        let open = Dictionary(reminders.filter { $0.status == .open }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return deliveredIds.filter {
            if $0.contains(runMarker) {
                return open[reminderId(fromRequestId: $0)] == nil
            }
            if $0.contains(conflictMarker) {
                return !isCurrentConflict($0, open: open)
            }
            return !$0.hasPrefix(NotificationCategory.summaryIdentifier) && !$0.hasPrefix(NotificationCategory.announcementPrefix)
                && !$0.hasPrefix(NotificationCategory.updatePrefix) && !isCurrent($0, in: current)
        }
    }

    /// Open reminders whose banner is on screen but not yet recorded as notified: the app was in the background.
    public static func deliveredUnrecorded(deliveredIds: [String], reminders: [Reminder]) -> [String] {
        let shown = Set(deliveredIds.compactMap(slot(ofRequestId:)))
        return reminders.filter { $0.status == .open && $0.notifiedAt == nil && shown.contains(slot(of: $0)) }.map(\.id)
    }

    private static func currentSlots(_ reminders: [Reminder]) -> Set<String> {
        Set(reminders.filter { $0.status == .open }.map(slot(of:)))
    }

    private static func isCurrent(_ requestId: String, in slots: Set<String>) -> Bool {
        slot(ofRequestId: requestId).map(slots.contains) ?? false
    }

    /// Reminders that appeared since the last look, added outside the app (Claude or the CLI): what the banner announces.
    public static func newlyAdded(previousIds: Set<String>, reminders: [Reminder]) -> [Reminder] {
        reminders.filter { $0.status == .open && !previousIds.contains($0.id) }
    }

    /// Whether a notification response still speaks for the reminder as it is now: same firing, older text allowed,
    /// since the actions apply to the reminder and read its links when they run.
    public static func isCurrent(requestId: String, reminder: Reminder) -> Bool {
        reminder.status == .open && slot(ofRequestId: requestId) == slot(of: reminder)
    }

    private static func isFuture(_ requestId: String, now: Date) -> Bool {
        guard let epoch = requestId.split(separator: "@").last.flatMap({ Double($0) }) else { return false }
        return epoch > now.timeIntervalSince1970
    }

    /// Overdue reminders nobody was told about (Mac asleep or app not running at due time).
    /// `alreadyShownIds` holds pending and delivered request ids: those fire or already fired on their own.
    public static func catchUp(
        reminders: [Reminder], alreadyShownIds: Set<String>, now: Date, backgroundRunsAllowed: Bool = true
    ) -> CatchUp {
        let shown = Set(alreadyShownIds.compactMap(slot(ofRequestId:)))
        let missed = notifiable(reminders, backgroundRunsAllowed: backgroundRunsAllowed)
            .filter { $0.status == .open && $0.dueAt <= now && $0.notifiedAt == nil && !shown.contains(slot(of: $0)) }
            .sorted { $0.dueAt < $1.dueAt }
        if missed.isEmpty {
            return .none
        }
        // A freshly fired reminder carries its reason, which a summary would drop: it always gets its own notification.
        let fired = missed.filter { $0.firedAt != nil && $0.firedAt == $0.dueAt }
        let rest = missed.filter { !fired.contains($0) }
        if rest.count <= individualCatchUpLimit {
            return .individual(missed)
        }
        return fired.isEmpty ? .summary(rest) : .summaryAndIndividual(summary: rest, individual: fired)
    }
}
