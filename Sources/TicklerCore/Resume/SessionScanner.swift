import Foundation

/// Tells which Claude Code sessions still run, from the session registry and the process table. It needs no terminal:
/// the app's detail card, the auto-runner and `tickler show` only ask "running or ended".
public struct SessionScanner: Sendable {
    let registry: SessionRegistry
    let inspector: ProcessInspecting

    /// Claude Code writes `startedAt` about a second after its process starts.
    static let startTolerance: TimeInterval = 5

    public init(registry: SessionRegistry = SessionRegistry(), inspector: ProcessInspecting = SystemProcessInspector()) {
        self.registry = registry
        self.inspector = inspector
    }

    /// Which of `sessionIds` still run, reading the registry once and the process table once.
    public func runningSessions(_ sessionIds: Set<String>) -> Set<String> {
        guard !sessionIds.isEmpty else { return [] }
        let live = Set(registry.allRecords().filter { sessionIds.contains($0.sessionId) && isLive($0) }.map(\.sessionId))
        let resumed = Set(inspector.resumedSessions().keys)
        return sessionIds.filter { live.contains($0) || resumed.contains($0) }
    }

    /// Whether the session still runs somewhere, to show "running" or "ended" next to Resume.
    public func isRunning(sessionId: String) -> Bool {
        !runningSessions([sessionId]).isEmpty
    }

    /// Registry files outlive their process and pids get reused: the pid must still be a Claude process,
    /// started before the record (#107: a later `claude` on the same pid is another session).
    func isLive(_ record: SessionRegistry.Record) -> Bool {
        guard inspector.isAlive(record.pid), inspector.commandLine(of: record.pid).map(SystemProcessInspector.isClaude) == true
        else { return false }
        guard let recorded = record.startDate, let started = inspector.startTime(of: record.pid) else { return true }
        return started <= recorded.addingTimeInterval(Self.startTolerance)
    }
}
