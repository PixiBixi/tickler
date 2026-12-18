import Foundation
import TicklerCore

/// The `--json` shape of a reminder, stable for scripts and for Claude. Keys are sorted; absent values are `null`.
///
/// `id`, `title`, `notes`, `due` ("YYYY-MM-DD HH:MM", local), `dueISO` (ISO 8601 with UTC offset), `originalDue`,
/// `rescheduleCount`, `status` (open|done|deleted), `source` (claude|human), `sessionId`, `cwd`, `project`,
/// `resumePrompt` (first message on resume), `overdue` (open and past due), `links` (`[{kind, label, url}]`),
/// `trigger` (awaited event or null), `waiting` (open and waiting), `firedAt`, `firedReason` (why the trigger fired),
/// `autoRun` (read|write or null), `fresh` (Resume starts a new session in `cwd`), `lastRun` (latest background run or null:
/// `{state, verdict, headline, figures, nextStep, denials, startedAt, endedAt}`; `figures` is an array, dates are local like `firedAt`),
/// `durationMinutes`, `fixed`, `notBefore` and `deadline` (local dates or null), `late` (placed past its deadline),
/// `claudeArgs` (flags added to the `claude` command Tickler starts, `[]` when none).
struct ReminderJSON: Encodable {
    struct Link: Encodable {
        let kind: String
        let label: String
        let url: String
    }

    struct Run: Encodable {
        let state: String
        let verdict: String?
        let headline: String?
        let figures: [String]
        let nextStep: String?
        let denials: Int?
        let startedAt: String
        let endedAt: String?

        /// Explicit so that nil values are written as null instead of dropped.
        func encode(to encoder: Encoder) throws {
            enum Key: String, CodingKey {
                case state, verdict, headline, figures, nextStep, denials, startedAt, endedAt
            }
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(state, forKey: .state)
            try container.encode(verdict, forKey: .verdict)
            try container.encode(headline, forKey: .headline)
            try container.encode(figures, forKey: .figures)
            try container.encode(nextStep, forKey: .nextStep)
            try container.encode(denials, forKey: .denials)
            try container.encode(startedAt, forKey: .startedAt)
            try container.encode(endedAt, forKey: .endedAt)
        }
    }

    let id: String
    let title: String
    let notes: String
    let due: String
    let dueISO: String
    let originalDue: String
    let rescheduleCount: Int
    let status: String
    let source: String
    let sessionId: String?
    let cwd: String?
    let project: String?
    let resumePrompt: String?
    let overdue: Bool
    let links: [Link]
    let trigger: String?
    let waiting: Bool
    let firedAt: String?
    let firedReason: String?
    let autoRun: String?
    let fresh: Bool
    let lastRun: Run?
    let durationMinutes: Int
    let fixed: Bool
    let notBefore: String?
    let deadline: String?
    let late: Bool
    let skipped: Bool
    let series: SeriesJSON?
    /// Nil follows the app's default.
    let availability: String?
    let claudeArgs: [String]

    init(_ reminder: Reminder, links: [ReminderLink], lastRun: AutoRun? = nil, series: SeriesJSON? = nil, context: CLIContext) {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = context.calendar.timeZone
        id = reminder.id
        title = reminder.title
        notes = reminder.notes
        due = StrictDate.format(reminder.dueAt, calendar: context.calendar)
        dueISO = formatter.string(from: reminder.dueAt)
        originalDue = StrictDate.format(reminder.originalDueAt, calendar: context.calendar)
        rescheduleCount = reminder.rescheduleCount
        status = reminder.status.rawValue
        source = reminder.source.rawValue
        sessionId = reminder.sessionId
        cwd = reminder.cwd
        project = reminder.project
        resumePrompt = reminder.resumePrompt
        overdue = reminder.status == .open && reminder.dueAt < context.now()
        self.links = links.map { Link(kind: $0.kind.rawValue, label: $0.label, url: $0.url) }
        trigger = reminder.trigger
        waiting = reminder.isWaiting
        firedAt = reminder.firedAt.map { StrictDate.format($0, calendar: context.calendar) }
        firedReason = reminder.firedReason
        autoRun = reminder.autoRun
        fresh = reminder.fresh
        durationMinutes = reminder.durationMinutes
        fixed = reminder.fixed
        notBefore = reminder.notBefore.map { StrictDate.format($0, calendar: context.calendar) }
        deadline = reminder.deadline.map { StrictDate.format($0, calendar: context.calendar) }
        late = reminder.isLate
        skipped = reminder.skipped
        availability = reminder.availability?.rawValue
        claudeArgs = reminder.claudeArguments
        self.series = series
        self.lastRun = lastRun.map { run in
            Run(
                state: run.state.rawValue, verdict: run.verdict?.rawValue, headline: run.headline, figures: run.figures,
                nextStep: run.nextStep, denials: run.denials,
                startedAt: StrictDate.format(run.startedAt, calendar: context.calendar),
                endedAt: run.endedAt.map { StrictDate.format($0, calendar: context.calendar) }
            )
        }
    }

    /// Explicit so that nil values are written as null instead of dropped.
    func encode(to encoder: Encoder) throws {
        enum Key: String, CodingKey {
            case id, title, notes, due, dueISO, originalDue, rescheduleCount, status, source
            case sessionId, cwd, project, resumePrompt, overdue, links, trigger, waiting, firedAt, firedReason
            case autoRun, fresh, lastRun, durationMinutes, fixed, notBefore, deadline, late, skipped, series, availability
            case claudeArgs
        }
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(notes, forKey: .notes)
        try container.encode(due, forKey: .due)
        try container.encode(dueISO, forKey: .dueISO)
        try container.encode(originalDue, forKey: .originalDue)
        try container.encode(rescheduleCount, forKey: .rescheduleCount)
        try container.encode(status, forKey: .status)
        try container.encode(source, forKey: .source)
        try container.encode(sessionId, forKey: .sessionId)
        try container.encode(cwd, forKey: .cwd)
        try container.encode(project, forKey: .project)
        try container.encode(resumePrompt, forKey: .resumePrompt)
        try container.encode(overdue, forKey: .overdue)
        try container.encode(links, forKey: .links)
        try container.encode(trigger, forKey: .trigger)
        try container.encode(waiting, forKey: .waiting)
        try container.encode(firedAt, forKey: .firedAt)
        try container.encode(firedReason, forKey: .firedReason)
        try container.encode(autoRun, forKey: .autoRun)
        try container.encode(fresh, forKey: .fresh)
        try container.encode(lastRun, forKey: .lastRun)
        try container.encode(durationMinutes, forKey: .durationMinutes)
        try container.encode(fixed, forKey: .fixed)
        try container.encode(notBefore, forKey: .notBefore)
        try container.encode(deadline, forKey: .deadline)
        try container.encode(late, forKey: .late)
        try container.encode(skipped, forKey: .skipped)
        try container.encode(series, forKey: .series)
        try container.encode(availability, forKey: .availability)
        try container.encode(claudeArgs, forKey: .claudeArgs)
    }
}

extension CLIContext {
    func encodeJSON(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try String(decoding: encoder.encode(value), as: UTF8.self)
    }

    func json(_ reminder: Reminder, store: ReminderStore) throws -> ReminderJSON {
        try ReminderJSON(
            reminder, links: store.links(for: reminder.id), lastRun: store.lastRuns(for: [reminder.id])[reminder.id],
            series: seriesJSON(for: [reminder], store: store)[reminder.seriesId ?? ""], context: self
        )
    }

    /// One entry per series the reminders belong to, keyed by series id.
    func seriesJSON(for reminders: [Reminder], store: ReminderStore) throws -> [String: SeriesJSON] {
        var result: [String: SeriesJSON] = [:]
        for id in Set(reminders.compactMap(\.seriesId)) {
            if let series = try store.series(id) {
                result[id] = try SeriesJSON(series, store: store, context: self)
            }
        }
        return result
    }

    /// Same output as `json(_:store:)` per reminder, with one links query and one runs query for the whole list.
    func json(_ reminders: [Reminder], store: ReminderStore) throws -> [ReminderJSON] {
        let ids = reminders.map(\.id)
        let links = try store.links(for: ids)
        let runs = try store.lastRuns(for: ids)
        let series = try seriesJSON(for: reminders, store: store)
        return reminders.map {
            ReminderJSON($0, links: links[$0.id] ?? [], lastRun: runs[$0.id], series: series[$0.seriesId ?? ""], context: self)
        }
    }

    func summaryLine(_ reminder: Reminder) -> String {
        "\(reminder.id)\t\(reminder.title.displaySafeLine)\t\(StrictDate.format(reminder.dueAt, calendar: calendar))"
    }

    func listLine(_ reminder: Reminder) -> String {
        var line = "\(reminder.id)  \(StrictDate.format(reminder.dueAt, calendar: calendar))  \(reminder.title.displaySafeLine)"
        if let project = reminder.project {
            line += "  [\(project.displaySafeLine)]"
        }
        if reminder.status == .open, reminder.dueAt < now() {
            line += "  OVERDUE"
        }
        return line
    }

    /// Prints the reminder as JSON or as its summary line: what every mutating command answers.
    func printResult(_ reminder: Reminder, store: ReminderStore, json: Bool) throws {
        if json {
            try stdout.line(encodeJSON(self.json(reminder, store: store)))
        } else {
            stdout.line(summaryLine(reminder))
        }
    }

    func detail(_ reminder: Reminder, links: [ReminderLink], lastRun: AutoRun? = nil, series: Series? = nil) -> String {
        var lines = [
            "id: \(reminder.id)",
            "title: \(reminder.title.displaySafeLine)",
            "due: \(StrictDate.format(reminder.dueAt, calendar: calendar))"
                + (reminder.status == .open && reminder.dueAt < now() ? " (OVERDUE)" : ""),
            "status: \(reminder.skipped ? "skipped" : reminder.status.rawValue)",
            "source: \(reminder.source.rawValue)",
            "rescheduled: \(reminder.rescheduleCount) (originally \(StrictDate.format(reminder.originalDueAt, calendar: calendar)))",
        ]
        if let series {
            lines.append("repeats: \(repeatsText(series))")
        }
        if let project = reminder.project {
            lines.append("project: \(project.displaySafeLine)")
        }
        if let cwd = reminder.cwd {
            lines.append("cwd: \(cwd.displaySafeLine)")
        }
        if let session = reminder.sessionId {
            lines.append("session: \(session.displaySafeLine)")
        }
        if let prompt = reminder.resumePrompt {
            lines.append("resume prompt: \(prompt.displaySafeLine)")
        }
        if let trigger = reminder.trigger {
            lines.append("waiting for: \(trigger.displaySafeLine)")
        }
        if let reason = reminder.firedReason, let firedAt = reminder.firedAt {
            lines.append("fired: \(reason.displaySafeLine) (\(StrictDate.format(firedAt, calendar: calendar)))")
        }
        if let mode = reminder.autoRun {
            lines.append("auto-run: \(mode.displaySafeLine)")
        }
        if reminder.fresh {
            lines.append("resume: fresh session")
        }
        if !reminder.claudeArguments.isEmpty {
            lines.append("claude flags: \(reminder.claudeArguments.joined(separator: " ").displaySafeLine)")
        }
        if let lastRun {
            lines += RunSummary(run: lastRun, calendar: calendar).lines
        }
        if !reminder.notes.isEmpty {
            lines.append("notes:")
            lines += reminder.notes.displaySafe.components(separatedBy: "\n").map { "  \($0)" }
        }
        if !links.isEmpty {
            lines.append("links:")
            lines += links.map { "  \($0.kind.rawValue) \($0.label.displaySafeLine) \($0.url.displaySafeLine)" }
        }
        if reminder.sessionId != nil {
            lines.append("resume: tickler resume \(reminder.id)")
        }
        return lines.joined(separator: "\n")
    }
}
