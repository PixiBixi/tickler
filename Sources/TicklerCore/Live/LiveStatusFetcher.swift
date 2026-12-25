import Foundation
import os

public protocol CommandRunning: Sendable {
    /// Runs `tool` with `arguments` and returns its standard output.
    func run(_ tool: String, _ arguments: [String]) async throws -> Data
    /// Same, stopped after `timeout` instead of the runner's own limit.
    func run(_ tool: String, _ arguments: [String], timeout: TimeInterval) async throws -> Data
}

public extension CommandRunning {
    func run(_ tool: String, _ arguments: [String], timeout _: TimeInterval) async throws -> Data {
        try await run(tool, arguments)
    }
}

/// Runs tools through the user's login shell: an app started from Finder has neither the shell PATH
/// nor tokens such as JIRA_API_TOKEN. Arguments go in as positional parameters, never into the script text.
public struct LoginShellRunner: CommandRunning {
    let shell: String
    let timeout: TimeInterval

    public init(shell: String = LoginShellRunner.posixShell(ProcessInfo.processInfo.environment["SHELL"]), timeout: TimeInterval = 60) {
        self.shell = shell
        self.timeout = timeout
    }

    /// #108: the script is POSIX (`exec "$0" "$@"`), which fish or nu reject: those users get zsh, the macOS default.
    public static func posixShell(_ shell: String?) -> String {
        let posix: Set = ["sh", "bash", "zsh", "ksh", "dash"]
        guard let shell, shell.hasPrefix("/"), posix.contains(URL(fileURLWithPath: shell).lastPathComponent) else { return "/bin/zsh" }
        return shell
    }

    static func command(shell: String, tool: String, arguments: [String]) -> [String] {
        guard tool == "glab", let host = GitLabHosts.targetHost(arguments) else {
            return [shell, "-lic", #"exec "$0" "$@""#, tool] + arguments
        }
        return [shell, "-lic", tokenGuard, tool, host] + arguments
    }

    /// GitLabHosts.environment, checked after the profile ran: it may export a GitLab token the app never saw.
    static let tokenGuard = #"h=$1; shift; d=${GITLAB_HOST:-${GITLAB_URI:-${GL_HOST:-gitlab.com}}}; d=${d#*://}; d=${d%%/*}; "#
        + #"d=$(printf %s "$d" | tr '[:upper:]' '[:lower:]'); "#
        + #"[ "$d" = "$h" ] || unset GITLAB_TOKEN GITLAB_ACCESS_TOKEN OAUTH_TOKEN; exec "$0" "$@""#

    public func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try await run(tool, arguments, timeout: timeout)
    }

    public func run(_ tool: String, _ arguments: [String], timeout: TimeInterval) async throws -> Data {
        let command = Self.command(shell: shell, tool: tool, arguments: arguments)
        let result = try await ProcessOutcome.runDetached(tool: tool, timeout: timeout) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command[0])
            process.arguments = Array(command.dropFirst())
            return process
        }
        let message = LiveError.failureMessage(result.errors)
        if result.status == 127 || message.contains("command not found") {
            throw LiveError.toolMissing(tool)
        }
        guard result.status == 0 else {
            throw LiveError.failed(tool: tool, message: message)
        }
        return result.output
    }
}

/// Asks glab, jira and gh about a link.
public struct LiveStatusFetcher: Sendable {
    let runner: CommandRunning
    /// Hosts glab may be pointed at: status reads, approvals and merges all refuse the others.
    let gitlabHosts: Set<String>
    /// Status reads answer in about 1.5 s: past this, a call has stalled (network, VPN) and is tried once more.
    let readTimeout: TimeInterval

    /// The server jira asks whatever the link says: a Jira link to another host is refused. Nil checks nothing.
    let jiraHost: String?

    public init(
        runner: CommandRunning = LoginShellRunner(),
        gitlabHosts: Set<String> = GitLabHosts.current(),
        jiraHost: String? = JiraServer.current(),
        readTimeout: TimeInterval = 15
    ) {
        self.runner = runner
        self.gitlabHosts = gitlabHosts
        self.jiraHost = jiraHost
        self.readTimeout = readTimeout
    }

    public func fetch(_ target: LiveTarget) async throws -> LiveStatus {
        switch target {
        case let .gitlabMR(host, project, iid):
            try requireKnownHost(host)
            let path = Self.mergeRequestPath(project: project, iid: iid)
            async let request = read("glab", ["api", "--hostname", host, path])
            async let approvals = read("glab", ["api", "--hostname", host, path + "/approvals"])
            return try await .mergeRequest(LiveStatusParser.mergeRequest(mr: request, approvals: approvals))
        case let .jira(host, key):
            if let jiraHost, host != jiraHost {
                throw LiveError.otherJiraServer(host)
            }
            return try await .ticket(LiveStatusParser.ticket(read("jira", ["issue", "view", key, "--raw"])))
        case let .githubPR(owner, repo, number):
            let data = try await read("gh", [
                "pr", "view", "https://github.com/\(owner)/\(repo)/pull/\(number)",
                "--json", "number,title,state,isDraft,reviewDecision,statusCheckRollup,url",
            ])
            return try .pullRequest(LiveStatusParser.pullRequest(data))
        }
    }

    /// Reads only: an approval or a merge cut short may still have happened, so writes keep the runner's limit
    /// and are never retried.
    private func read(_ tool: String, _ arguments: [String]) async throws -> Data {
        do {
            return try await runner.run(tool, arguments, timeout: readTimeout)
        } catch LiveError.timedOut {
            return try await runner.run(tool, arguments, timeout: readTimeout)
        }
    }

    public func approve(_ target: LiveTarget) async throws {
        guard case let .gitlabMR(host, project, iid) = target else { throw LiveError.unsupported }
        try requireKnownHost(host)
        _ = try await runner.run(
            "glab",
            ["api", "--hostname", host, "-X", "POST", Self.mergeRequestPath(project: project, iid: iid) + "/approve"]
        )
    }

    /// Merges with the MR's own options (squash, source branch removal), now or once the pipeline passes.
    public func merge(_ target: LiveTarget, whenPipelinePasses: Bool = false) async throws {
        guard case let .gitlabMR(host, project, iid) = target else { throw LiveError.unsupported }
        try requireKnownHost(host)
        var arguments = ["api", "--hostname", host, "-X", "PUT", Self.mergeRequestPath(project: project, iid: iid) + "/merge"]
        if whenPipelinePasses {
            arguments += ["-f", "auto_merge=true"]
        }
        _ = try await runner.run("glab", arguments)
    }

    private func requireKnownHost(_ host: String) throws {
        guard gitlabHosts.contains(host) else { throw LiveError.unknownHost(host) }
    }

    static func mergeRequestPath(project: String, iid: Int) -> String {
        let encoded = project
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._"))) ?? project
        return "projects/\(encoded)/merge_requests/\(iid)"
    }
}

/// Runs tools with the caller's own environment: right for the CLI, which already runs in the user's shell.
public struct DirectRunner: CommandRunning {
    let timeout: TimeInterval
    let environment: [String: String]

    public init(timeout: TimeInterval = 60, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.timeout = timeout
        self.environment = environment
    }

    public func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try await run(tool, arguments, timeout: timeout)
    }

    public func run(_ tool: String, _ arguments: [String], timeout: TimeInterval) async throws -> Data {
        let environment = GitLabHosts.environment(environment, tool: tool, arguments: arguments)
        let result = try await ProcessOutcome.runDetached(tool: tool, timeout: timeout) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = [tool] + arguments
            process.environment = environment
            return process
        }
        if result.status == 127 {
            throw LiveError.toolMissing(tool)
        }
        guard result.status == 0 else {
            throw LiveError.failed(tool: tool, message: LiveError.failureMessage(result.errors))
        }
        return result.output
    }
}

/// The app's runner: tools straight from the usual install folders, with no shell, as glab and gh logins live in
/// ~/.config and jira finds its token in the keychain. jira retries through the login shell for a JIRA_API_TOKEN
/// exported by the shell profile; a profile that defers its loading (zsh-defer) never exports it there.
public struct AppToolRunner: CommandRunning {
    public static let searchPath = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]

    let shell: LoginShellRunner
    /// A tool still running after this long is stopped: one hung call must not hold back every other link.
    let timeout: TimeInterval
    /// Extra variables for one tool, read on every run: the app hands jira the token it keeps in its keychain.
    let environment: @Sendable (String) -> [String: String]
    let searchPath: [String]
    let now: @Sendable () -> Date
    private let shellFallback = OSAllocatedUnfairLock(initialState: ShellFallback())

    /// A login shell sources the whole profile: one that never held a token is not started again on every poll.
    struct ShellFallback {
        static let pause: TimeInterval = 900
        var worked = false
        var pausedUntil: Date?
    }

    public init(
        shell: LoginShellRunner = LoginShellRunner(),
        timeout: TimeInterval = 60,
        searchPath: [String] = AppToolRunner.searchPath,
        environment: @escaping @Sendable (String) -> [String: String] = { _ in [:] },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.shell = shell
        self.timeout = timeout
        self.searchPath = searchPath
        self.now = now
        self.environment = environment
    }

    public static func needsShell(_ tool: String) -> Bool {
        tool == ExternalTool.jira.rawValue
    }

    public static func locate(
        _ tool: String,
        in searchPath: [String] = AppToolRunner.searchPath,
        fileManager: FileManager = .default
    ) -> URL? {
        searchPath.map { URL(fileURLWithPath: $0).appendingPathComponent(tool) }.first { fileManager.isExecutableFile(atPath: $0.path) }
    }

    public func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try await run(tool, arguments, timeout: timeout)
    }

    public func run(_ tool: String, _ arguments: [String], timeout: TimeInterval) async throws -> Data {
        let extra = environment(tool)
        guard Self.needsShell(tool), extra["JIRA_API_TOKEN"] == nil else { return try await direct(tool, arguments, extra, timeout) }
        do {
            return try await direct(tool, arguments, extra, timeout)
        } catch let failure as LiveError {
            guard case .failed = failure, shellFallbackIsDue() else { throw failure }
            return try await throughShell(tool, arguments, timeout)
        }
    }

    private func shellFallbackIsDue() -> Bool {
        let date = now()
        return shellFallback.withLock { state in state.pausedUntil.map { date >= $0 } ?? true }
    }

    /// A shell that answered once keeps being asked; one that only ever failed is left alone for `ShellFallback.pause`.
    private func throughShell(_ tool: String, _ arguments: [String], _ timeout: TimeInterval) async throws -> Data {
        do {
            let output = try await shell.run(tool, arguments, timeout: timeout)
            shellFallback.withLock { $0 = ShellFallback(worked: true, pausedUntil: nil) }
            return output
        } catch {
            let date = now()
            shellFallback.withLock { state in
                if !state.worked {
                    state.pausedUntil = date.addingTimeInterval(ShellFallback.pause)
                }
            }
            throw error
        }
    }

    private func direct(_ tool: String, _ arguments: [String], _ extra: [String: String], _ timeout: TimeInterval) async throws -> Data {
        guard let binary = Self.locate(tool, in: searchPath) else { throw LiveError.toolMissing(tool) }
        let searchPath = searchPath
        let result = try await ProcessOutcome.runDetached(tool: tool, timeout: timeout) {
            let process = Process()
            process.executableURL = binary
            process.arguments = arguments
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = searchPath.joined(separator: ":")
            environment.merge(extra) { _, new in new }
            process.environment = GitLabHosts.environment(environment, tool: tool, arguments: arguments)
            return process
        }
        guard result.status == 0 else {
            throw LiveError.failed(tool: tool, message: LiveError.failureMessage(result.errors))
        }
        return result.output
    }
}
