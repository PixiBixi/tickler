import Foundation

public enum UpgradeError: Error, CustomStringConvertible {
    case alreadyRunning
    case lockUnavailable(String)

    public var description: String {
        switch self {
        case .alreadyRunning: "an upgrade is already running"
        case let .lockUnavailable(reason): reason
        }
    }
}

/// Quits the app, upgrades the Homebrew cask, reinstalls the skill and reopens the app. `environment` only locates
/// `UpdateFiles`; `log` gets one line saying why a step failed, or that an edited skill was kept.
public struct Upgrader: Sendable {
    let runner: CommandRunning
    let brewPrefix: String
    let skillInstalled: Bool
    let relaunch: Bool
    let environment: [String: String]
    let now: @Sendable () -> Date
    let applicationExists: @Sendable (String) -> Bool
    let quitTimeout: Duration
    let log: @Sendable (String) -> Void

    public init(
        runner: CommandRunning,
        brewPrefix: String,
        skillInstalled: Bool,
        relaunch: Bool,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        now: @escaping @Sendable () -> Date = { Date() },
        applicationExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        quitTimeout: Duration = .seconds(30),
        log: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        self.runner = runner
        self.brewPrefix = brewPrefix
        self.skillInstalled = skillInstalled
        self.relaunch = relaunch
        self.environment = environment
        self.now = now
        self.applicationExists = applicationExists
        self.quitTimeout = quitTimeout
        self.log = log
    }

    public static let applicationPath = "/Applications/Tickler.app"

    /// The installed app by path when it exists, so a leftover dev build is not opened by name.
    public static func openArguments(applicationExists: (String) -> Bool) -> [String] {
        applicationExists(applicationPath) ? [applicationPath] : ["-a", "Tickler"]
    }

    public func run(target: ReleaseVersion?) async throws -> UpgradeResult {
        let descriptor = try acquireLock()
        defer { close(descriptor) }
        var quitApp = false
        let failed = await runSteps(quitApp: &quitApp)
        let result = UpgradeResult(
            from: .current,
            to: failed == nil ? target : nil,
            ok: failed == nil,
            step: failed,
            finishedAt: now(),
            target: target
        )
        // Written before the relaunch: the reopened app reads it at start.
        try UpdateFiles.writeResult(result, environment: environment)
        // An app still running (a step failed before it quit) would only be brought to the front.
        if relaunch || quitApp, await runningApp().isEmpty {
            _ = try? await runner.run("/usr/bin/open", Self.openArguments(applicationExists: applicationExists), timeout: 600)
        }
        return result
    }

    private struct Step {
        let name: String
        let tool: String
        let arguments: [String]
    }

    /// The name of the first failing step, nil when all passed.
    private func runSteps(quitApp: inout Bool) async -> String? {
        // The slow, network-bound update runs while the app is still open.
        let update = Step(name: "update", tool: "\(brewPrefix)/bin/brew", arguments: ["update", "--quiet"])
        if let failed = await runAll([update]) {
            return failed
        }
        let pids = await runningApp()
        if !pids.isEmpty {
            quitApp = true
            guard await quit(pids) else {
                log("quit: Tickler.app is still running")
                return "quit"
            }
        }
        var steps = [Step(name: "upgrade", tool: "\(brewPrefix)/bin/brew", arguments: ["upgrade", "--cask", "tickler"])]
        if skillInstalled {
            // The new binary decides: an edited skill is kept and must not fail an upgrade brew already did.
            steps.append(Step(name: "skill", tool: "\(brewPrefix)/bin/tickler", arguments: ["skill", "install", "--keep-edited"]))
        }
        return await runAll(steps)
    }

    /// `-a`: pgrep hides its own ancestors, and the app is one when it started this upgrade.
    private func runningApp() async -> [String] {
        let arguments = ["-a", "-x", "-U", String(getuid()), "Tickler"]
        guard let output = try? await runner.run("/usr/bin/pgrep", arguments, timeout: 60) else { return [] }
        return String(decoding: output, as: UTF8.self).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// brew refuses to quit an app it runs inside of, and needs an Apple Events grant from a terminal: the old process
    /// would keep running on a replaced bundle. SIGTERM is a normal quit for the app (#90).
    private func quit(_ pids: [String]) async -> Bool {
        _ = try? await runner.run("/bin/kill", ["-TERM"] + pids, timeout: 60)
        let deadline = ContinuousClock.now + quitTimeout
        while await !runningApp().isEmpty {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return true
    }

    private func runAll(_ steps: [Step]) async -> String? {
        for step in steps {
            do {
                let output = try await runner.run(step.tool, step.arguments, timeout: 600)
                if step.name == "skill", String(decoding: output, as: UTF8.self).hasPrefix(ClaudeSkill.keptLabel) {
                    log("skill: edited skill kept, run tickler skill install --force to replace it")
                }
            } catch {
                log("\(step.name): \(error)")
                return step.name
            }
        }
        return nil
    }

    private static func reason(_ path: String) -> String {
        "cannot open \(path): \(String(cString: strerror(errno)))"
    }

    private func acquireLock() throws -> Int32 {
        let url = UpdateFiles.lockURL(environment: environment)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(url.path, O_CREAT | O_RDWR, 0o644)
        guard descriptor >= 0 else { throw UpgradeError.lockUnavailable(Self.reason(url.path)) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let busy = errno == EWOULDBLOCK
            let reason = Self.reason(url.path)
            close(descriptor)
            throw busy ? UpgradeError.alreadyRunning : UpgradeError.lockUnavailable(reason)
        }
        return descriptor
    }
}
