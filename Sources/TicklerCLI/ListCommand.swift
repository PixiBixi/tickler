import ArgumentParser
import Foundation
import TicklerCore

enum DueOption: String, ExpressibleByArgument, CaseIterable {
    case today, week, overdue, all

    var filter: ReminderFilter.Due {
        switch self {
        case .today: .today
        case .week: .week
        case .overdue: .overdue
        case .all: .all
        }
    }
}

enum StatusOption: String, ExpressibleByArgument, CaseIterable {
    case open, done

    var status: Reminder.Status {
        self == .open ? .open : .done
    }
}

struct ListCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List reminders; today includes overdue.",
        aliases: ["ls"]
    )

    @OptionGroup var options: GlobalOptions
    @Option(help: "today (default, overdue included), week, overdue or all.") var due: DueOption = .today
    @Option(help: "Only this project (last folder name of the session).") var project: String?
    @Option(help: "open (default) or done.") var status: StatusOption = .open
    @Flag(help: "Only reminders waiting for an event, whatever their date.") var waiting = false
    @Flag(help: "Print a JSON array.") var json = false

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let filter = ReminderFilter(due: waiting ? .all : due.filter, status: status.status, project: project)
        let reminders = try store.list(filter).filter { !waiting || $0.isWaiting }
        if json {
            try context.stdout.line(context.encodeJSON(context.json(reminders, store: store)))
        } else if let width = context.terminalWidth {
            context.stdout.line(ReminderTable(now: context.now(), calendar: context.calendar, width: width, color: true).render(reminders))
        } else {
            for reminder in reminders {
                context.stdout.line(context.listLine(reminder))
            }
        }
    }
}

struct ShowCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(commandName: "show", abstract: "Show one reminder.")

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Reminder id.", completion: .custom(IDCompletion.complete)) var id: String
    @Flag(help: "Print the reminder as JSON.") var json = false

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let reminder = try context.loadReminder(id, from: store)
        if json {
            // `context.json` reads the last run and the series itself.
            try context.stdout.line(context.encodeJSON(context.json(reminder, store: store)))
            return
        }
        let lastRun = try store.lastRuns(for: [id])[id]
        let series = try reminder.seriesId.flatMap { try store.series($0) }
        if let width = context.terminalWidth {
            let running = reminder.sessionId
                .map { SessionResumer(driver: WezTermDriver(binary: URL(fileURLWithPath: "/usr/bin/false"))).isRunning(sessionId: $0) }
            let card = ReminderCard(now: context.now(), calendar: context.calendar, width: width, sessionRunning: running)
            try context.stdout.line(
                card.render(reminder, links: store.links(for: id), lastRun: lastRun, repeats: series.map(context.repeatsText))
            )
        } else {
            try context.stdout.line(context.detail(reminder, links: store.links(for: id), lastRun: lastRun, series: series))
        }
    }
}
