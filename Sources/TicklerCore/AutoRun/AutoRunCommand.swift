import Foundation

/// The `claude` command line of a background run.
public enum AutoRunCommand {
    /// Appended to the prompt (a system prompt is ignored on a resumed session) so the answer ends with a block `AutoRunParser` can read.
    public static let reportFormat = """
    End your answer with this block, in English, nothing after it:
    Verdict: OK | WATCH | KO - one sentence
    Key figures:
    - 3 to 5 lines, before -> after
    Next step: the next action, or none
    """

    /// `--` ends the options, so a prompt starting with a dash is not read as a flag. `extra` (checked `ClaudeArgs`
    /// words) goes before the permission flags and `--`.
    public static func claudeArguments(prompt: String, sessionId: String?, mode: AutoRunMode, extra: [String] = []) -> [String] {
        var args = ["-p"]
        if let sessionId {
            args += ["--resume", sessionId]
        }
        args += extra
        args += [
            "--output-format", "json", "--permission-mode", mode.permissionMode, "--permission-prompts", "none",
            "--", "\(prompt)\n\n\(reportFormat)",
        ]
        return args
    }

    /// No `exec`: it skips shell functions, and a `claude` function in the user's zsh files must apply (plugins, settings).
    /// `no_monitor` keeps `claude` in the shell's process group, which a stop signals.
    static let script = #"setopt no_monitor; claude "$@""#

    /// The arguments reach the login shell as positional parameters, never inside the script text.
    public static func command(claudeArguments: [String]) -> [String] {
        ["env"] + SessionResumer.scrubbedVariables.flatMap { ["-u", $0] }
            + ["zsh", "-lic", script, "claude"] + claudeArguments
    }
}
