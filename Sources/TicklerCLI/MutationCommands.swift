import ArgumentParser
import Foundation
import TicklerCore

struct DoneCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "done", abstract: "Mark a reminder as done.")

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Reminder id.", completion: .custom(IDCompletion.complete)) var id: String
    @Flag(help: "Print the reminder as JSON.") var json = false

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let current = try context.loadReminder(id, from: store)
        // Already done: the store keeps the original doneAt, and nothing changed, so the day is not replanned.
        guard current.status != .done else { return try context.printResult(current, store: store, json: json) }
        let reminder = try store.markDone(id)
        // Nothing touched: a fresh copy replans the day, a stale one writes nothing.
        let outcome = try context.runSchedule(store, cause: .routine, touched: nil)
        try printSchedule(outcome, placed: reminder, asked: nil, context: context, store: store, json: json)
    }
}

struct SnoozeCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "snooze", abstract: "Push a reminder back.")

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Reminder id.", completion: .custom(IDCompletion.complete)) var id: String
    @Option(name: .customLong("for"), help: "From now: 15m, 1h, 2d.") var duration: String?
    @Option(help: "New due date, \"YYYY-MM-DD HH:MM\" in local time.") var to: String?
    @Flag(help: "Print the reminder as JSON.") var json = false

    func validate() throws {
        guard (duration == nil) != (to == nil) else { throw ValidationError("pass exactly one of --for and --to") }
        if let duration, SnoozeDuration.parse(duration) == nil {
            throw ValidationError("--for expects a positive number and a unit m, h or d (15m, 1h, 2d), got \"\(duration)\"")
        }
    }

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        _ = try context.loadReminder(id, from: store)
        let due: Date
        var asked: Date?
        if let duration, let interval = SnoozeDuration.parse(duration) {
            due = context.now().addingTimeInterval(interval)
        } else if let to {
            due = try context.parseFutureDate(to, flag: "--to")
            asked = due
        } else {
            throw CLIError.usage("pass exactly one of --for and --to")
        }
        let moved = try store.reschedule(id, to: due)
        let outcome = try context.runSchedule(store, cause: .routine, touched: id)
        let shown = try store.require(id)
        try printSchedule(outcome, placed: shown, asked: moved.holdsItsTime ? nil : asked, context: context, store: store, json: json)
    }
}

struct EditCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "edit", abstract: "Change the title, date or notes.")

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Reminder id.", completion: .custom(IDCompletion.complete)) var id: String
    @Option(help: "New title.") var title: String?
    @Option(help: "New earliest time (due date for a fixed reminder), \"YYYY-MM-DD HH:MM\" or \"YYYY-MM-DD\", local.") var at: String?
    @Option(help: "New duration: 15m, 1h, 90m.") var duration: String?
    @Flag(inversion: .prefixedNo, help: "Pin the reminder to its time, or let the planner move it again.") var fixed: Bool?
    @Option(help: "Latest acceptable start, \"YYYY-MM-DD[ HH:MM]\", or none to remove it.") var deadline: String?
    @Option(help: "New notes, or - to read them from stdin.") var notes: String?
    @Option(help: "First message sent to Claude on resume; an empty string removes it.") var prompt: String?
    @Option(help: "Event that makes it due now: \(Trigger.usage); an empty string removes it.") var when: String?
    @Option(help: "Run the resume prompt in the background when due, in Tickler.app: \(AutoRunOption.editUsage).")
    var autoRun: AutoRunOption?
    @Flag(inversion: .prefixedNo, help: "Resume starts a new session in the folder with the prompt; use it with a handoff file.")
    var fresh: Bool?
    @Option(help: "How its calendar event shows: busy, free, or default (the Tickler.app setting).")
    var availability: AvailabilityOption?
    @Option(name: .customLong("claude-arg"), parsing: .unconditionalSingleValue, help: ClaudeArgOption.editHelp)
    var claudeArgs: [String] = []
    @Flag(help: "Change the whole series and its future occurrences not edited on their own.") var series = false
    @Option(help: "New repeat rule (with --series): day, weekday, week, <n>w, month, or weekdays like mon,thu.") var every: String?
    @Option(help: "New last day of the series, \"YYYY-MM-DD\" (with --series).") var until: String?
    @Option(name: .customLong("for"), help: "New length of the series from its first occurrence: 10d, 8w, 2mo (with --series).")
    var length: String?
    @Flag(help: "Print the reminder as JSON.") var json = false

    func validate() throws {
        let changes: [Any?] = [
            title, at, duration, fixed, deadline, notes, prompt, when, autoRun, fresh, availability, every, until, length,
            claudeArgs.isEmpty ? nil : claudeArgs,
        ]
        guard changes.contains(where: { $0 != nil }) else {
            throw ValidationError(
                "nothing to change: pass --title, --at, --duration, --fixed, --deadline, --notes, --prompt, --when, --auto-run, --fresh"
                    + ", --availability or --claude-arg"
            )
        }
        if !series, every != nil || until != nil || length != nil {
            throw ValidationError("--every, --until and --for need --series")
        }
        if series, when != nil || deadline != nil {
            throw ValidationError("--series cannot change --when or --deadline: a repeating reminder has neither")
        }
        if series, availability != nil {
            throw ValidationError("--series cannot change --availability: a series follows the default")
        }
        if until != nil, length != nil {
            throw ValidationError("--until and --for cannot be used together")
        }
        if let when, !when.isEmpty, Trigger(when) == nil {
            throw ValidationError("--when expects \(Trigger.usage), got \"\(when)\"")
        }
        if let title, title.trimmingCharacters(in: .whitespaces).isEmpty {
            throw ValidationError("the title is empty")
        }
        if fixed == true, let deadline, deadline != "none" {
            throw ValidationError("--deadline cannot be used with --fixed")
        }
        try ClaudeArgOption.validate(claudeArgs)
    }

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let schedule = try store.schedule()
        if series {
            return try editSeries(context, store: store, schedule: schedule)
        }
        let existing = try context.loadReminder(id, from: store)
        let claudeFlags = try claudeArgs.isEmpty ? nil : context.claudeArgs(claudeArgs)
        let holdsTime = (fixed ?? existing.fixed) || (autoRun.map { $0 != .off } ?? (existing.autoRun != nil))
        let asked = try at.map {
            try context.parseScheduleDate($0, flag: "--at", dayTime: schedule.start, startsNow: !holdsTime)
        }
        let minutes = try duration.map { try context.parseDurationMinutes($0, schedule: schedule) }
        let latest = try parseDeadline(context, schedule: schedule)
        try requireDeadlineFits(context, existing: existing, asked: asked?.date, latest: latest)
        let changes = ReminderChanges(
            title: title, notes: notes.map(context.readNotes), dueAt: asked?.date, resumePrompt: prompt,
            trigger: when.map { Trigger($0) }, autoRun: autoRun.map(\.mode), fresh: fresh, fixed: fixed,
            durationMinutes: minutes, deadline: deadline.map { _ in latest }, availability: availability.map(\.stored),
            claudeArgs: claudeFlags
        )
        try apply(changes, store: store, environment: context.environment)
        let outcome = try context.runSchedule(store, cause: .routine, touched: id)
        let shown = try store.require(id)
        let typed = asked.flatMap { $0.hasTime && !shown.holdsItsTime ? $0.date : nil }
        try printSchedule(outcome, placed: shown, asked: typed, context: context, store: store, json: json)
    }

    /// One write: the store checks the merged reminder, the trigger is checked against the links it leaves (#27).
    /// New notes can drop the link a kept trigger watches, so they are checked too (#79).
    private func apply(_ changes: ReminderChanges, store: ReminderStore, environment: [String: String]) throws {
        do {
            try store.edit(id, changes) { target, links in
                guard changes.trigger != nil || changes.notes != nil, let trigger = target.parsedTrigger else { return }
                try requireSupportedLink(trigger, links, environment: environment)
            }
        } catch let error as StoreError {
            switch error {
            case .notFound: throw error
            case .autoRunNeedsPrompt, .autoRunNeedsFolder: throw CLIError.usage("--auto-run: \(error)")
            case .invalid: throw CLIError.usage("\(error)")
            }
        }
    }

    /// The checks `validate()` cannot make: they need the reminder as it is stored (#96).
    private func requireDeadlineFits(_ context: CLIContext, existing: Reminder, asked: Date?, latest: Date?) throws {
        if latest != nil, fixed ?? existing.fixed {
            throw CLIError.usage("--deadline cannot be used with --fixed")
        }
        let end = deadline == nil ? existing.deadline : latest
        if asked != nil || latest != nil, let end {
            try context.requireDeadline(end, notBefore: asked ?? existing.earliestStart)
        }
    }

    /// `--series`: the template, rule, time and bound of the series; prints its next occurrence.
    private func editSeries(_ context: CLIContext, store: ReminderStore, schedule: WorkSchedule) throws {
        let seriesId = try context.seriesId(for: id, store: store)
        guard let current = try store.series(seriesId) else { throw StoreError.notFound(seriesId) }
        let anchor = try at.map { try context.parseScheduleDate($0, flag: "--at", dayTime: schedule.start).date }
        let template = try ReminderChanges(
            title: title, notes: notes.map(context.readNotes), resumePrompt: prompt, autoRun: autoRun.map(\.mode), fresh: fresh,
            fixed: fixed, durationMinutes: duration.map { try context.parseDurationMinutes($0, schedule: schedule) },
            claudeArgs: claudeArgs.isEmpty ? nil : context.claudeArgs(claudeArgs)
        )
        let bound = try context.parseBound(until: until, for: length, from: current.anchorAt)
        let changes = try SeriesChanges(
            rule: every.map { try context.parseRule($0, store: store) }, anchorAt: anchor,
            until: until != nil || length != nil ? .some(bound) : nil, template: template
        )
        do {
            try store.editSeries(seriesId, changes)
        } catch let StoreError.invalid(message) {
            throw CLIError.usage(message)
        } catch let error as StoreError where error == .autoRunNeedsPrompt || error == .autoRunNeedsFolder {
            throw CLIError.usage("--auto-run: \(error)")
        }
        let outcome = try context.runSchedule(store, cause: .routine, touched: nil)
        let next = try store.nextOccurrence(of: seriesId)
        try printSchedule(outcome, placed: next, asked: nil, context: context, store: store, json: json)
    }

    /// `none` removes the deadline; nil when the flag is absent or `none`.
    private func parseDeadline(_ context: CLIContext, schedule: WorkSchedule) throws -> Date? {
        guard let deadline, deadline != "none" else { return nil }
        return try context.parseScheduleDate(deadline, flag: "--deadline", dayTime: schedule.end).date
    }
}

struct RemoveCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "rm", abstract: "Delete a reminder.")

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Reminder id.", completion: .custom(IDCompletion.complete)) var id: String

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let reminder = try context.loadReminder(id, from: store)
        try store.delete(id)
        context.stdout.line("deleted\t" + context.summaryLine(reminder))
    }
}
