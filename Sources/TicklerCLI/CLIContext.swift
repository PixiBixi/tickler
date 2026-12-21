import Foundation
import TicklerCore

/// A text sink: the terminal for the real command, a buffer for tests.
public final class Output: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    private let sink: (@Sendable (String) -> Void)?

    public init(sink: (@Sendable (String) -> Void)? = nil) {
        self.sink = sink
    }

    public func write(_ text: String) {
        if let sink {
            sink(text)
        } else {
            lock.withLock { buffer += text }
        }
    }

    public func line(_ text: String) {
        write(text + "\n")
    }

    public var captured: String {
        lock.withLock { buffer }
    }
}

/// Everything a command takes from the outside world, so tests can swap the clock, the environment and the output.
public struct CLIContext: Sendable {
    public var environment: [String: String]
    public var currentDirectory: String
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    public var readStdin: @Sendable () -> String
    public var notifyChange: @Sendable () -> Void
    public var makeDriver: @Sendable () -> TerminalDriver?
    public var fetchAppleReminders: @Sendable (String) throws -> Data
    public var stdout: Output
    public var stderr: Output
    public var liveRunner: CommandRunning = DirectRunner()
    public var httpFetcher: HTTPFetching = URLSessionFetcher()
    /// Feeds the install channel and the skill check, so tests need no Homebrew.
    public var fileExists: @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    /// Runs brew and `open` for `tickler upgrade`: its own timeout and the Homebrew variables that keep its output quiet.
    public var upgradeRunner: CommandRunning = DirectRunner(
        timeout: 600,
        environment: ProcessInfo.processInfo.environment.merging(
            ["HOMEBREW_NO_ENV_HINTS": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1"]
        ) { _, new in new }
    )
    /// Injected so tests need no real repository.
    public var gitRoot: @Sendable (String) -> String? = { GitRoot.lookup($0) }
    public var folderExists: @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    /// A terminal gets the table; a pipe, a test or Claude gets one plain line per reminder.
    public var terminalWidth: Int? = Terminal.isInteractive ? Terminal.width : nil

    public static var live: CLIContext {
        CLIContext(
            environment: ProcessInfo.processInfo.environment,
            currentDirectory: FileManager.default.currentDirectoryPath,
            calendar: .current,
            now: { Date() },
            readStdin: { String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self) },
            notifyChange: { ChangeNotifier.post() },
            makeDriver: {
                let choice = TerminalChoice(rawValue: ProcessInfo.processInfo.environment["TICKLER_TERMINAL"] ?? "") ?? .auto
                return choice.driver()
            },
            fetchAppleReminders: { try AppleRemindersSource.fetch(list: $0) },
            stdout: Output { FileHandle.standardOutput.write(Data($0.utf8)) },
            stderr: Output { FileHandle.standardError.write(Data($0.utf8)) }
        )
    }

    func openStore(_ options: GlobalOptions) throws -> ReminderStore {
        let path = options.db ?? TicklerDatabase.defaultPath(environment: environment)
        let store = try ReminderStore(database: TicklerDatabase(path: path), calendar: calendar, now: now, onChange: notifyChange)
        // Series stay filled and missed occurrences skipped even when the app is closed; a failure must not block the command.
        do {
            try store.topUpSeries()
        } catch {
            stderr.line("warning: could not update repeating reminders: \(error)")
        }
        return store
    }

    /// A reminder the user can still see: soft-deleted ones answer "not found".
    func loadReminder(_ id: String, from store: ReminderStore) throws -> Reminder {
        let reminder = try store.require(id)
        guard reminder.status != .deleted else { throw StoreError.notFound(id) }
        return reminder
    }

    /// Strict format only, and never in the past: Claude resolves relative dates before calling.
    func parseFutureDate(_ value: String, flag: String) throws -> Date {
        guard let date = StrictDate.parse(value, calendar: calendar) else {
            throw CLIError.usage("\(flag) expects \"YYYY-MM-DD HH:MM\" (local time), got \"\(value)\"")
        }
        guard date >= now() else { throw CLIError.usage("\(flag) \"\(value)\" is in the past") }
        return date
    }

    /// "YYYY-MM-DD HH:MM", or a bare day that resolves to `dayTime` on that day. Never in the past, except that a
    /// `startsNow` bare today already past its `dayTime` means now (#93): a flexible start, unlike a pinned time or a deadline.
    func parseScheduleDate(
        _ value: String, flag: String, dayTime: TimeOfDay, startsNow: Bool = false
    ) throws -> (date: Date, hasTime: Bool) {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard trimmed.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else {
            return try (parseFutureDate(value, flag: flag), true)
        }
        guard let midnight = StrictDate.parse(trimmed + " 00:00", calendar: calendar) else {
            throw CLIError.usage("\(flag) expects \"YYYY-MM-DD HH:MM\" or \"YYYY-MM-DD\", got \"\(value)\"")
        }
        guard midnight >= calendar.startOfDay(for: now()) else { throw CLIError.usage("\(flag) \"\(value)\" is in the past") }
        let minutes = min(max(dayTime.minutes, 0), 24 * 60 - 1)
        let date = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: midnight) ?? midnight
        guard date < now() else { return (date, false) }
        guard startsNow else { throw CLIError.usage("\(flag) \"\(value)\" is in the past") }
        return (now(), false)
    }

    /// The settings for a usage check made before the store is opened: a usage error must not create the database.
    /// An existing database is opened here once and handed back, so the command does not open and migrate it twice (#116).
    func scheduleForChecks(_ options: GlobalOptions) throws -> (schedule: WorkSchedule, store: ReminderStore?) {
        let path = options.db ?? TicklerDatabase.defaultPath(environment: environment)
        guard FileManager.default.fileExists(atPath: path) else { return (.standard, nil) }
        let store = try openStore(options)
        return try (store.schedule(), store)
    }

    /// A deadline before the start makes a reminder late from the first second (#96).
    func requireDeadline(_ deadline: Date, notBefore start: Date) throws {
        guard deadline >= start else {
            throw CLIError.usage("--deadline is before the start (\(scheduleStamp(start)))")
        }
    }

    /// `--duration`: minutes, positive, at most the working day.
    func parseDurationMinutes(_ value: String, schedule: WorkSchedule) throws -> Int {
        guard let minutes = WorkSchedule.parseDuration(value) else {
            throw CLIError.usage("--duration expects a positive number and a unit m or h (15m, 1h, 90m), got \"\(value)\"")
        }
        guard minutes <= schedule.maxDurationMinutes else {
            throw CLIError.usage("--duration is longer than the working day (\(durationText(schedule.maxDurationMinutes)))")
        }
        return minutes
    }

    /// Absolute and standardized: the app resolves a folder against its own working directory (#94).
    func absolutePath(_ value: String) -> String {
        var path = value
        if path == "~" || path.hasPrefix("~/") {
            let home = environment["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory()
            path = home + path.dropFirst()
        }
        guard !path.isEmpty else { return path }
        let full = path.hasPrefix("/") ? path : currentDirectory + "/" + path
        return URL(fileURLWithPath: full).standardized.path
    }

    func readNotes(_ value: String) -> String {
        guard value == "-" else { return value }
        return readStdin().trimmingCharacters(in: .newlines)
    }
}

/// Failures with an exit code of their own; not found is `StoreError.notFound`, exit 3.
public enum CLIError: Error, CustomStringConvertible {
    case usage(String)
    case runtime(String)
    /// Exits with this code and prints nothing: `upgrade --check` answers 10 when an update is available.
    case exit(Int32)

    public var description: String {
        switch self {
        case let .usage(message), let .runtime(message): message
        case let .exit(code): "exit \(code)"
        }
    }
}
