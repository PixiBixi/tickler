import Foundation

/// The CLIs live status relies on, how to install them and how to log in.
public enum ExternalTool: String, CaseIterable, Sendable {
    case glab
    case jira
    case gh

    public var formula: String {
        switch self {
        case .glab: "glab"
        case .jira: "jira-cli"
        case .gh: "gh"
        }
    }

    public var loginCommand: String {
        switch self {
        case .glab: "glab auth login"
        case .jira: "jira init"
        case .gh: "gh auth login"
        }
    }
}

public extension LiveTarget {
    /// The CLI that answers for this link.
    var tool: ExternalTool {
        switch self {
        case .gitlabMR: .glab
        case .jira: .jira
        case .githubPR: .gh
        }
    }
}

public enum ToolCheck {
    /// Where the tool is installed, checked on disk: no shell, so no access to a profile kept in Documents.
    public static func locate(
        _ tool: ExternalTool,
        in searchPath: [String] = AppToolRunner.searchPath,
        fileManager: FileManager = .default
    ) -> String? {
        AppToolRunner.locate(tool.rawValue, in: searchPath, fileManager: fileManager)?.path
    }

    /// The Homebrew version from the Cellar path the binary links to, without running the tool.
    public static func version(of binary: String) -> String? {
        let resolved = URL(fileURLWithPath: binary).resolvingSymlinksInPath().pathComponents
        guard let cellar = resolved.firstIndex(of: "Cellar"), cellar + 2 < resolved.count else { return nil }
        return resolved[cellar + 2]
    }

    public static func homebrew(fileManager: FileManager = .default) -> URL? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { fileManager.isExecutableFile(atPath: $0) }.map(URL.init(fileURLWithPath:))
    }

    /// The exact command shown to the user before anything runs.
    public static func installArguments(for tools: [ExternalTool]) -> [String] {
        ["install"] + tools.map(\.formula)
    }

    /// Runs `brew install` for the missing tools and returns its last output lines, for the user to read.
    /// #26: a stalled download or a prompt must not hang the app forever; 10 minutes covers a slow install.
    public static func install(_ tools: [ExternalTool], brew: URL, timeout: TimeInterval = 600) async throws -> String {
        let result = try await ProcessOutcome.runDetached(tool: "brew", timeout: timeout) {
            let process = Process()
            process.executableURL = brew
            process.arguments = installArguments(for: tools)
            var environment = ProcessInfo.processInfo.environment
            environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
            environment["NONINTERACTIVE"] = "1"
            process.environment = environment
            return process
        }
        guard result.status == 0 else {
            let errors = LiveError.failureMessage(result.errors)
            throw LiveError.failed(tool: "brew", message: errors.isEmpty ? tail(result.output) : errors)
        }
        return tail(result.output)
    }

    /// The arguments that ask the tool who is logged in, to test the login from Settings.
    public static func accountArguments(for tool: ExternalTool) -> [String] {
        switch tool {
        case .glab, .gh: ["api", "user"]
        case .jira: ["me"]
        }
    }

    /// The account name in the answer to `accountArguments`. Shown in Settings only, never sent to Claude.
    public static func account(of tool: ExternalTool, from output: Data) throws -> String {
        let name: String? = switch tool {
        case .glab: jsonString("username", in: output)
        case .gh: jsonString("login", in: output)
        case .jira: String(decoding: output, as: UTF8.self)
        }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isNewline) else {
            throw LiveError.unreadable("\(tool.rawValue) account")
        }
        return trimmed
    }

    private static func jsonString(_ key: String, in output: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: output) as? [String: Any])?[key] as? String
    }

    private static func tail(_ output: Data) -> String {
        String(decoding: output, as: UTF8.self).split(whereSeparator: \.isNewline).suffix(3).joined(separator: "\n")
    }
}
