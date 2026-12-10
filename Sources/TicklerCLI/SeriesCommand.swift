import ArgumentParser
import Foundation
import TicklerCore

struct SeriesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "series",
        abstract: "Repeating reminders: list them, or stop one.",
        subcommands: [SeriesListCommand.self, SeriesStopCommand.self]
    )
}

struct SeriesListCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "Active series with their rule, end and next occurrence."
    )

    @OptionGroup var options: GlobalOptions
    @Flag(help: "Print JSON.") var json = false

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let rows = try store.activeSeries().map { try SeriesJSON($0, store: store, context: context) }
        if json {
            try context.stdout.line(context.encodeJSON(rows))
            return
        }
        guard !rows.isEmpty else { return context.stdout.line("no repeating reminders") }
        for row in rows {
            context.stdout.line("\(row.id)  \(row.repeats)  next \(row.next ?? "none")  \(row.title.displaySafeLine)")
        }
    }
}

struct SeriesStopCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "stop", abstract: "Stop a series: its future occurrences go, the past and those edited on their own stay."
    )

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Series id, or the id of one of its reminders.", completion: .custom(IDCompletion.complete)) var id: String

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let seriesId = try context.seriesId(for: id, store: store)
        try store.stopSeries(seriesId)
        context.stdout.line("stopped\t\(seriesId)")
    }
}

/// A series as `show --json`, `list --json` and `series list --json` print it.
struct SeriesJSON: Encodable {
    let id: String
    let title: String
    let rule: String
    let until: String?
    let status: String
    let next: String?
    let repeats: String

    init(_ series: Series, store: ReminderStore, context: CLIContext) throws {
        id = series.id
        title = series.title
        rule = series.rule
        until = series.until.map { StrictDate.format($0, calendar: context.calendar) }
        status = series.status.rawValue
        next = try store.nextOccurrence(of: series.id).map { StrictDate.format($0.dueAt, calendar: context.calendar) }
        repeats = context.repeatsText(series)
    }

    /// Explicit so that nil values are written as null instead of dropped.
    func encode(to encoder: Encoder) throws {
        enum Key: String, CodingKey {
            case id, title, rule, until, status, next, repeats
        }
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(rule, forKey: .rule)
        try container.encode(until, forKey: .until)
        try container.encode(status, forKey: .status)
        try container.encode(next, forKey: .next)
        try container.encode(repeats, forKey: .repeats)
    }
}

extension CLIContext {
    /// `mon,thu until 2026-12-31`, `day`, `week (stopped)`.
    func repeatsText(_ series: Series) -> String {
        var text = series.rule
        if let until = series.until {
            text += " until \(String(StrictDate.format(until, calendar: calendar).prefix(10)))"
        }
        if series.status == .stopped {
            text += " (stopped)"
        }
        return text
    }

    /// The series an id names, itself or through one of its reminders; a usage error when it does not repeat.
    func seriesId(for id: String, store: ReminderStore) throws -> String {
        do {
            return try store.seriesId(forReminderOrSeries: id)
        } catch let StoreError.invalid(message) {
            throw CLIError.usage(message)
        }
    }

    /// The `--every` rule, with `weekday` read from the working days.
    func parseRule(_ text: String, store: ReminderStore) throws -> SeriesRule {
        guard let rule = try SeriesRule.parse(text, workingDays: store.schedule().workingDays) else {
            throw CLIError.usage("--every expects day, weekday, week, <n>w, month or weekdays like mon,thu; got \"\(text)\"")
        }
        return rule
    }

    /// `--until` (an inclusive day) or `--for` (from the first occurrence), at most one.
    func parseBound(until: String?, for length: String?, from first: Date) throws -> Date? {
        if let until {
            guard let day = StrictDate.parse(until.trimmingCharacters(in: .whitespaces) + " 00:00", calendar: calendar) else {
                throw CLIError.usage("--until expects \"YYYY-MM-DD\", got \"\(until)\"")
            }
            return SeriesBound.endOfDay(day, calendar: calendar)
        }
        guard let length else { return nil }
        guard let end = SeriesBound.until(for: length, from: first, calendar: calendar) else {
            throw CLIError.usage("--for expects a length like 10d, 8w or 2mo, got \"\(length)\"")
        }
        return end
    }
}
