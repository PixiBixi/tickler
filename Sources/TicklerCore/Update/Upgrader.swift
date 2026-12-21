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

/// Upgrades the Homebrew cask, reinstalls the skill and relaunches the app. `environment` only locates `UpdateFiles`.
public struct Upgrader: Sendable {
    let runner: CommandRunning
    let brewPrefix: String
    let skillInstalled: Bool
    let relaunch: Bool
    let environment: [String: String]
    let now: @Sendable () -> Date

    public init(
        runner: CommandRunning,
        brewPrefix: String,
        skillInstalled: Bool,
        relaunch: Bool,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.runner = runner
        self.brewPrefix = brewPrefix
        self.skillInstalled = skillInstalled
        self.relaunch = relaunch
        self.environment = environment
        self.now = now
    }

    public func run(target: ReleaseVersion?) async throws -> UpgradeResult {
        let descriptor = try acquireLock()
        defer { close(descriptor) }
        let failed = await runSteps()
        if relaunch {
            _ = try? await runner.run("/usr/bin/open", ["-a", "Tickler"], timeout: 600)
        }
        let result = UpgradeResult(
            from: .current,
            to: failed == nil ? target : nil,
            ok: failed == nil,
            step: failed,
            finishedAt: now()
        )
        try UpdateFiles.writeResult(result, environment: environment)
        return result
    }

    private struct Step {
        let name: String
        let tool: String
        let arguments: [String]
    }

    /// The name of the first failing step, nil when all passed.
    private func runSteps() async -> String? {
        var steps = [
            Step(name: "update", tool: "\(brewPrefix)/bin/brew", arguments: ["update", "--quiet"]),
            Step(name: "upgrade", tool: "\(brewPrefix)/bin/brew", arguments: ["upgrade", "--cask", "tickler"]),
        ]
        if skillInstalled {
            steps.append(Step(name: "skill", tool: "\(brewPrefix)/bin/tickler", arguments: ["skill", "install"]))
        }
        for step in steps {
            do {
                _ = try await runner.run(step.tool, step.arguments, timeout: 600)
            } catch {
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
