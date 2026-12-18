import ArgumentParser
import Foundation
import TicklerCore

struct ResumeCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "resume",
        abstract: "Bring a reminder's Claude session back in WezTerm, Ghostty, iTerm2 or the Claude desktop app."
    )

    @OptionGroup var options: GlobalOptions
    @Argument(help: "Reminder id.", completion: .custom(IDCompletion.complete)) var id: String

    func execute(_ context: CLIContext) throws {
        let store = try context.openStore(options)
        let reminder = try context.loadReminder(id, from: store)
        guard reminder.fresh || reminder.sessionId != nil else { throw CLIError.runtime("reminder \(id) has no Claude session") }
        guard let driver = context.makeDriver() else { throw CLIError.runtime("no supported terminal found (WezTerm, Ghostty or iTerm2)") }
        let resumer = SessionResumer(driver: driver)
        let outcome = if let sessionId = reminder.continuedSessionId {
            try resumer.resume(
                sessionId: sessionId, fallbackCwd: reminder.cwd, prompt: reminder.resumeMessage,
                claudeArguments: reminder.claudeLaunchArguments
            )
        } else {
            try resumer.startFresh(
                cwd: reminder.cwd, prompt: reminder.resumeMessage, originSessionId: reminder.sessionId,
                claudeArguments: reminder.claudeLaunchArguments
            )
        }
        context.stdout.line(Self.describe(outcome, fresh: reminder.fresh))
        if let pane = Self.callingPaneToClose(after: outcome, environment: context.environment) {
            // The pane the user typed in is now redundant; failing to close it must not fail the resume.
            try? driver.killPane(pane)
        }
    }

    static func describe(_ outcome: ResumeOutcome, fresh: Bool = false) -> String {
        switch outcome {
        case let .spawned(pane) where fresh: "started a fresh session in a new tab, pane \(pane)"
        case .startedWindow where fresh: "started the terminal with a fresh session"
        case let .focused(pane, typed):
            "focused the running session in pane \(pane)" + (typed ? ", prompt typed, press Return to send" : "")
        case let .spawned(pane): "resumed the session in a new tab, pane \(pane)"
        case .startedWindow: "started the terminal with the resumed session"
        case .openedInDesktop: "opened the session in the Claude desktop app"
        case .startedInDesktop: "opened a fresh session in the Claude desktop app, prompt in its input, press Return to send"
        }
    }

    /// The caller's pane, when it is a human's shell in another pane: never the pane of a running Claude session.
    static func callingPaneToClose(after outcome: ResumeOutcome, environment: [String: String]) -> String? {
        guard let wezterm = environment["WEZTERM_PANE"], !wezterm.isEmpty, environment["CLAUDECODE"] == nil else { return nil }
        let calling = "wezterm:\(wezterm)"
        switch outcome {
        case let .focused(pane, _), let .spawned(pane): return pane == calling ? nil : calling
        case .startedWindow, .openedInDesktop, .startedInDesktop: return nil
        }
    }
}
