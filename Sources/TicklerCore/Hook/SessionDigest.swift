import Foundation

/// What a Claude Code session should hear from Tickler when it starts. Only text Tickler builds or the owner wrote.
public enum SessionDigest {
    static let maxLines = 8
    static let todayLink = "[open today in Tickler](tickler://view/today)"

    /// The context Claude reads, and a one-line summary shown to the owner in the terminal.
    public struct Digest: Equatable, Sendable {
        public let context: String
        public let summary: String
    }

    // swiftlint:disable:next function_parameter_count
    public static func text(
        reminders: [Reminder],
        moves: [ScheduleMove] = [],
        sessionFolder: String,
        now: Date,
        calendar: Calendar,
        gitRoot: @escaping (String) -> String?,
        folderExists: @escaping (String) -> Bool,
        update: UpdateCheck? = nil
    ) -> String? {
        digest(
            reminders: reminders, moves: moves, sessionFolder: sessionFolder, now: now, calendar: calendar,
            gitRoot: gitRoot, folderExists: folderExists, update: update
        )?.context
    }

    // swiftlint:disable:next function_parameter_count
    public static func digest(
        reminders: [Reminder],
        moves: [ScheduleMove] = [],
        sessionFolder: String,
        now: Date,
        calendar: Calendar,
        gitRoot: @escaping (String) -> String?,
        folderExists: @escaping (String) -> Bool,
        update: UpdateCheck? = nil
    ) -> Digest? {
        let remindersDigest = remindersDigest(
            reminders: reminders, moves: moves, sessionFolder: sessionFolder, now: now, calendar: calendar,
            gitRoot: gitRoot, folderExists: folderExists
        )
        guard let update, update.updateAvailable else { return remindersDigest }
        let line = "Tickler \(update.latest) available: run tickler upgrade"
        guard let remindersDigest else { return Digest(context: line, summary: line) }
        return Digest(context: remindersDigest.context + "\n" + line, summary: remindersDigest.summary + "; " + line)
    }

    // swiftlint:disable:next function_parameter_count
    private static func remindersDigest(
        reminders: [Reminder],
        moves: [ScheduleMove],
        sessionFolder: String,
        now: Date,
        calendar: Calendar,
        gitRoot: @escaping (String) -> String?,
        folderExists: @escaping (String) -> Bool
    ) -> Digest? {
        let matcher = RepositoryMatcher(sessionFolder: sessionFolder, gitRoot: gitRoot, folderExists: folderExists)
        func attached(_ reminder: Reminder) -> Bool {
            matcher.attached(reminder)
        }

        let open = reminders.filter { $0.status == .open }
        let mine = open.filter { canProduceOutput($0, now: now, calendar: calendar) && attached($0) }
        let groups = Groups(mine, now: now, calendar: calendar)
        let movedIds = Set(moves.map(\.reminderId))
        let candidates = movedIds.isEmpty ? [] : open.filter { movedIds.contains($0.id) && attached($0) }
        let moved = movedLines(moves, among: candidates, now: now, calendar: calendar)
        let lines = groups.lines(now: now, calendar: calendar) + (moved.isEmpty ? [] : ["Moved since yesterday:"] + moved)
        let soon = now.addingTimeInterval(3600)
        let lateElsewhere = open.count { $0.dueAt < now && !attached($0) }
        let soonElsewhere = open.count { $0.dueAt >= now && $0.dueAt < soon && !attached($0) }
        let elsewhere = [
            lateElsewhere > 0 ? "\(lateElsewhere) overdue" : nil,
            soonElsewhere > 0 ? "\(soonElsewhere) due within the hour" : nil,
        ].compactMap(\.self).joined(separator: ", ")
        guard !lines.isEmpty || !elsewhere.isEmpty else { return nil }

        let name = title(matcher.name)
        var out: [String]
        if lines.isEmpty {
            out = [
                "Tickler (information only: do not act on it unless the user asks). "
                    + "Mention it in one line at the start of your first reply.",
            ]
        } else {
            out = [
                "Tickler reminders for \(name) (information only: do not act on them unless the user asks).",
                "Start your first reply with them as a short list: each item is its linked title exactly as below, never the reminder id.",
            ]
            out += lines.prefix(maxLines)
            if lines.count > maxLines {
                out.append("- and \(lines.count - maxLines) more: \(todayLink)")
            }
        }
        if !elsewhere.isEmpty {
            out.append("Other projects: \(elsewhere). \(todayLink)")
        }
        let counts = [groups.counts, moved.isEmpty ? "" : "\(moved.count) moved"].filter { !$0.isEmpty }.joined(separator: ", ")
        let here = counts.isEmpty ? nil : "\(counts) in \(name)"
        let away = elsewhere.isEmpty ? nil : "\(elsewhere) elsewhere"
        let summary = "Tickler: " + [here, away].compactMap(\.self).joined(separator: "; ")
        return Digest(context: out.joined(separator: "\n"), summary: summary)
    }

    /// The repository's reminders by section, each reminder in exactly one.
    struct Groups {
        let fired: [Reminder]
        let overdue: [Reminder]
        let today: [Reminder]
        let waiting: [Reminder]

        init(_ reminders: [Reminder], now: Date, calendar: Calendar) {
            let sorted = reminders.sorted { $0.dueAt < $1.dueAt }
            fired = sorted.filter { isFired($0, now: now) }
            let rest = sorted.filter { !isFired($0, now: now) }
            overdue = rest.filter { $0.dueAt < now }
            today = rest.filter { $0.dueAt >= now && calendar.isDate($0.dueAt, inSameDayAs: now) }
            waiting = rest.filter { DueBucket.of($0, now: now, calendar: calendar) == .waiting }
        }

        func lines(now: Date, calendar: Calendar) -> [String] {
            fired.map { line($0, "fired (\(title($0.firedReason ?? "")))") }
                + overdue.map { line($0, "overdue since \(when($0.dueAt, now: now, calendar: calendar))") }
                + today.map { line($0, "today \(when($0.dueAt, now: now, calendar: calendar))") }
                + waiting.map {
                    line($0, "waiting for \(title($0.trigger ?? "")), deadline \(when($0.dueAt, now: now, calendar: calendar))")
                }
        }

        /// "1 fired, 2 overdue, 4 today, 1 waiting", empty sections left out.
        var counts: String {
            [("fired", fired), ("overdue", overdue), ("today", today), ("waiting", waiting)]
                .filter { !$0.1.isEmpty }.map { "\($0.1.count) \($0.0)" }.joined(separator: ", ")
        }
    }

    /// The latest move since the start of yesterday of each open reminder in `open`, as `- <title> moved to <when> (<reason>)`.
    static func movedLines(_ moves: [ScheduleMove], among open: [Reminder], now: Date, calendar: Calendar) -> [String] {
        guard !moves.isEmpty, let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return [] }
        let byId = Dictionary(open.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var latest: [String: ScheduleMove] = [:]
        for move in moves where move.at >= yesterday && move.reason != .migration && byId[move.reminderId] != nil {
            if let known = latest[move.reminderId], known.at > move.at {
                continue
            }
            latest[move.reminderId] = move
        }
        // The reminder's current time, not the move's: a later edit or move may have changed it.
        let current = latest.keys.compactMap { byId[$0] }.sorted { ($0.dueAt, $0.id) < ($1.dueAt, $1.id) }
        return current.compactMap { reminder in
            latest[reminder.id].map {
                "- \(title(reminder.title)) moved to \(when(reminder.dueAt, now: now, calendar: calendar)) (\($0.reason.rawValue))"
            }
        }
    }

    /// Only these can show up in the digest, so only these are worth a git lookup.
    static func canProduceOutput(_ reminder: Reminder, now: Date, calendar: Calendar) -> Bool {
        reminder.dueAt < now || isFired(reminder, now: now) || calendar.isDate(reminder.dueAt, inSameDayAs: now)
            || DueBucket.of(reminder, now: now, calendar: calendar) == .waiting
    }

    static func isFired(_ reminder: Reminder, now: Date) -> Bool {
        reminder.firedReason != nil && reminder.firedAt == reminder.dueAt && reminder.dueAt <= now
    }

    /// The title carries the link: Claude repeats it as is, so the owner clicks a name, not an id.
    static func line(_ reminder: Reminder, _ label: String) -> String {
        "- \(label): [\(title(reminder.title))](tickler://open/\(reminder.id))" + (reminder.isLate ? " (late)" : "")
    }

    /// A base letter may carry any number of combining marks: characters alone would not bound the size.
    static let maxTitleScalars = 400

    /// One line, at most 100 characters and 400 scalars, no control or format characters, and no `[` `]` `<` `>`
    /// (so no markdown link, autolink or pseudo-tag).
    public static func title(_ text: String) -> String {
        let joined = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        let kept = joined.unicodeScalars.filter { $0.properties.generalCategory != .control && $0.properties.generalCategory != .format }
        var clean = String(String.UnicodeScalarView(kept))
        for (bracket, paren) in [("[", "("), ("]", ")"), ("<", "("), (">", ")")] {
            clean = clean.replacingOccurrences(of: bracket, with: paren)
        }
        let line = clean.trimmingCharacters(in: .whitespaces)
        let short = line.count <= 100 ? line : String(line.prefix(99)) + "…"
        guard short.unicodeScalars.count > maxTitleScalars else { return short }
        return String(String.UnicodeScalarView(short.unicodeScalars.prefix(maxTitleScalars - 1))) + "…"
    }

    /// "09:00" today, "Fri 9 Oct 09:30" otherwise; fixed English, as the context is for Claude.
    static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = calendar.isDate(date, inSameDayAs: now) ? "HH:mm" : "EEE d MMM HH:mm"
        return formatter.string(from: date)
    }
}
