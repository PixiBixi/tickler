import ArgumentParser
import Foundation
import TicklerCore

struct StatuslineCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "statusline",
        abstract: "A Claude Code status line segment: the repository's reminders due today or overdue, or nothing."
    )

    @OptionGroup var options: GlobalOptions
    @Option(name: .long, help: "Resolve the repository from this folder instead of the status line JSON on stdin.")
    var cwd: String?

    /// Never fails and never writes: one read-only database access, so any problem prints nothing.
    /// It runs at every status line refresh: the git lookups share one second.
    func execute(_ context: CLIContext) throws {
        let folder = cwd.flatMap { $0.isEmpty ? nil : $0 }
            ?? Statusline.folder(fromJSON: context.readStdin())
            ?? context.currentDirectory
        let path = options.db ?? TicklerDatabase.defaultPath(environment: context.environment)
        guard let database = try? TicklerDatabase(readOnlyPath: path),
              let reminders = try? ReminderStore(database: database, calendar: context.calendar, now: context.now, onChange: {})
                  .list(ReminderFilter(due: .today)),
              let segment = Statusline.segment(
                  reminders: reminders, sessionFolder: folder, now: context.now(), calendar: context.calendar,
                  gitRoot: GitRoot.budgeted(total: 1, lookup: context.gitRoot), folderExists: context.folderExists
              )
        else { return }
        context.stdout.line(segment)
    }
}
