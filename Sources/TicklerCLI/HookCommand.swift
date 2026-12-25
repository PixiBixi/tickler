import ArgumentParser
import Foundation
import TicklerCore

struct HookCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "hook",
        abstract: "The Claude Code SessionStart hook that tells Claude about the session's reminders.",
        subcommands: [HookSessionStartCommand.self, HookInstallCommand.self, HookStatusCommand.self, HookUninstallCommand.self]
    )
}

struct HookSessionStartCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "session-start",
        abstract: "Run by Claude Code when a session starts: prints the reminders of the session's repository."
    )

    @OptionGroup var options: GlobalOptions

    /// A failed read of the moves only drops that section.
    private func moves(_ store: ReminderStore, now: Date, calendar: Calendar) -> [ScheduleMove] {
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return [] }
        return (try? store.moves(since: yesterday)) ?? []
    }

    /// Read-only: every session start runs this, so it never creates, migrates or writes the database, nor waits on a writer.
    /// Only a database this version cannot read as it is (left by an older Tickler) takes the full open, which migrates it.
    private func read(_ context: CLIContext) -> (reminders: [Reminder], moves: [ScheduleMove])? {
        let path = options.db ?? TicklerDatabase.defaultPath(environment: context.environment)
        guard FileManager.default.fileExists(atPath: path) else { return ([], []) }
        func load(_ store: ReminderStore?) -> (reminders: [Reminder], moves: [ScheduleMove])? {
            guard let store, let reminders = try? store.list(ReminderFilter(due: .all)) else { return nil }
            return (reminders, moves(store, now: context.now(), calendar: context.calendar))
        }
        let quiet = try? ReminderStore(
            database: TicklerDatabase(readOnlyPath: path), calendar: context.calendar, now: context.now, onChange: {}
        )
        return load(quiet) ?? load(try? context.openStore(options))
    }

    /// Never fails: a hook error would greet every session, so any problem prints nothing.
    func execute(_ context: CLIContext) throws {
        let input = (try? JSONSerialization.jsonObject(with: Data(context.readStdin().utf8))) as? [String: Any]
        let folder = (input?["cwd"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? context.currentDirectory
        var environment = context.environment
        if let db = options.db {
            environment["TICKLER_DB"] = db
        }
        guard let (reminders, moves) = read(context),
              let digest = SessionDigest.digest(
                  reminders: reminders, moves: moves,
                  sessionFolder: folder, now: context.now(), calendar: context.calendar,
                  gitRoot: GitRoot.budgeted(lookup: context.gitRoot), folderExists: context.folderExists,
                  update: UpdateFiles.readCheck(environment: environment)
              )
        else { return }
        // additionalContext goes to Claude only; systemMessage is the line the owner sees in the terminal.
        let output: [String: Any] = [
            "systemMessage": digest.summary,
            "hookSpecificOutput": ["hookEventName": "SessionStart", "additionalContext": digest.context],
        ]
        let writing: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? JSONSerialization.data(withJSONObject: output, options: writing) else { return }
        context.stdout.line(String(decoding: data, as: UTF8.self))
    }
}

struct HookInstallCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "install",
        abstract: "Add the hook to ~/.claude/settings.json ($CLAUDE_CONFIG_DIR is honored), or update it."
    )

    @OptionGroup var options: GlobalOptions

    func execute(_ context: CLIContext) throws {
        let settings = ClaudeHook.settingsFile(environment: context.environment)
        guard let tickler = ClaudeHook.ticklerPath(environment: context.environment) else {
            throw CLIError.runtime("tickler is not on PATH: the hook needs a stable path to run it")
        }
        do {
            switch try ClaudeHook.install(settings: settings, command: ClaudeHook.command(ticklerPath: tickler)) {
            case .notInstalled: context.stdout.line("installed\t\(settings.path)")
            case .outdated: context.stdout.line("updated\t\(settings.path)")
            case .upToDate: context.stdout.line("up to date\t\(settings.path)")
            }
        } catch let error as ClaudeHook.InstallError {
            throw CLIError.runtime(error.description)
        }
    }
}

struct HookStatusCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "status", abstract: "Show whether the hook is installed.")
    @OptionGroup var options: GlobalOptions

    func execute(_ context: CLIContext) throws {
        let settings = ClaudeHook.settingsFile(environment: context.environment)
        let command = ClaudeHook.ticklerPath(environment: context.environment).map(ClaudeHook.command(ticklerPath:)) ?? ""
        let state = switch ClaudeHook.state(settings: settings, command: command) {
        case .notInstalled: "not installed"
        case .upToDate: "installed"
        case .outdated: command.isEmpty ? "installed" : "outdated, run: tickler hook install"
        }
        context.stdout.line("\(state)\t\(settings.path)")
    }
}

struct HookUninstallCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "uninstall", abstract: "Remove the hook from the Claude Code settings.")
    @OptionGroup var options: GlobalOptions

    func execute(_ context: CLIContext) throws {
        let settings = ClaudeHook.settingsFile(environment: context.environment)
        do {
            let removed = try ClaudeHook.uninstall(settings: settings)
            context.stdout.line("\(removed ? "removed" : "not installed")\t\(settings.path)")
        } catch let error as ClaudeHook.InstallError {
            throw CLIError.runtime(error.description)
        }
    }
}
