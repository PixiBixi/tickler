import ArgumentParser
import Foundation
import TicklerCore

/// `--claude-arg`: one allowed `claude` flag per occurrence, `--chrome`, `--model=opus` or `--add-dir=~/src`.
enum ClaudeArgOption {
    static let addHelp = ArgumentHelp(
        "A flag for the claude command Tickler starts for it: \(ClaudeArgs.usage); repeatable.",
        valueName: "flag"
    )
    static let editHelp = ArgumentHelp(
        "Replaces its claude flags (\(ClaudeArgs.usage)); repeatable, an empty string removes them.",
        valueName: "flag"
    )

    /// The allowlist check `validate()` can make without the context; `CLIContext.claudeArgs` expands `~` for real.
    static func validate(_ entries: [String]) throws {
        do {
            _ = try ClaudeArgs.canonical(entries)
        } catch {
            throw ValidationError("--claude-arg: \(error)")
        }
    }
}

extension CLIContext {
    /// Canonical entries, `~` expanded against `$HOME`.
    func claudeArgs(_ entries: [String]) throws -> [String] {
        let home = environment["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory()
        do {
            return try ClaudeArgs.canonical(entries, home: home)
        } catch {
            throw CLIError.usage("--claude-arg: \(error)")
        }
    }
}
