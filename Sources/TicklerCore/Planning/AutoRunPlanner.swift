import Foundation

public enum AutoRunDecision: Equatable, Sendable {
    case start(Reminder)
    case skip(Reminder)
}

/// Decides which due auto-run reminders start a background run; pure, the app applies the result.
public enum AutoRunPlanner {
    /// A run counts for a due date whatever its outcome: a failed or cancelled run is not retried on its own.
    public static func hasRun(_ reminder: Reminder, lastRun: AutoRun?) -> Bool {
        guard let lastRun else { return false }
        return lastRun.state == .running || lastRun.forDueAt == reminder.dueAt
    }

    /// #102: each run holds a thread for up to 30 minutes; after days with the app closed, every due run would start
    /// together. The pass that follows a finished run starts the next ones.
    public static let maxConcurrentRuns = 2

    /// Unattended runs need the owner's consent in the app, not only a reminder written with `--auto-run`.
    /// The single default of the "Allow background runs" setting.
    public static let backgroundRunsAllowedByDefault = false

    // `running` holds the reminder ids of runs in progress, scheduled or manual: they fill slots and are not decided again.
    // Without `backgroundRunsAllowed` nothing is decided, not even a skip: a still-due run starts once it is allowed.
    // swiftlint:disable:next function_parameter_count
    public static func decide(
        reminders: [Reminder],
        backgroundRunsAllowed: Bool,
        lastRuns: [String: AutoRun],
        terminalSessions: Set<String>,
        autoRunSessions: Set<String>,
        running: Set<String> = [],
        now: Date
    ) -> [AutoRunDecision] {
        guard backgroundRunsAllowed else { return [] }
        let candidates = reminders
            .filter { isCandidate($0, lastRuns: lastRuns) && $0.dueAt <= now && !running.contains($0.id) }
            .sorted { ($0.dueAt, $0.id) < ($1.dueAt, $1.id) }
        var slots = maxConcurrentRuns - running.count
        var claimed = Set<String>()
        var decisions: [AutoRunDecision] = []
        for reminder in candidates {
            let session = reminder.continuedSessionId
            if let session, autoRunSessions.contains(session) || claimed.contains(session) {
                continue
            }
            if let session, terminalSessions.contains(session) {
                decisions.append(.skip(reminder))
            } else if slots > 0 {
                decisions.append(.start(reminder))
                slots -= 1
            }
            if let session {
                claimed.insert(session)
            }
        }
        return decisions
    }

    /// The earliest future due date that still has a run to start.
    public static func nextDue(reminders: [Reminder], backgroundRunsAllowed: Bool, lastRuns: [String: AutoRun], now: Date) -> Date? {
        guard backgroundRunsAllowed else { return nil }
        return reminders
            .filter { isCandidate($0, lastRuns: lastRuns) && $0.dueAt > now }
            .map(\.dueAt)
            .min()
    }

    /// A waiting reminder notifies at its fallback deadline instead (#77): it runs once its trigger fires.
    private static func isCandidate(_ reminder: Reminder, lastRuns: [String: AutoRun]) -> Bool {
        reminder.status == .open && reminder.autoRunMode != nil && !reminder.isWaiting
            && !hasRun(reminder, lastRun: lastRuns[reminder.id])
    }
}
