import Foundation
import os

/// What a finished tool left: exit status and both outputs.
public struct ProcessOutcome: Sendable {
    public let status: Int32
    public let output: Data
    public let errors: Data

    /// After the tool exits, how long its pipes may stay open: a daemon started by a shell profile inherits them
    /// and never closes them.
    static let drainGrace: TimeInterval = 2

    /// `run` on a GCD thread: it blocks for up to `timeout`, and a few hung tools on the cooperative pool would
    /// stall every other task in the process. `make` builds the process on that thread, as `Process` is not Sendable.
    public static func runDetached(
        tool: String,
        timeout: TimeInterval,
        _ make: @escaping @Sendable () -> Process
    ) async throws -> ProcessOutcome {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(with: Result { try run(make(), tool: tool, timeout: timeout) })
            }
        }
    }

    /// After SIGTERM, how long a timed out tool may take to exit before SIGKILL.
    private static let killGrace: TimeInterval = 2

    /// Blocking: reads both pipes while the tool runs, so a large output cannot fill a pipe and stall it.
    /// Past `timeout` the tool's process group is terminated, killed if it ignores that, and the call throws `LiveError.timedOut`.
    public static func run(_ process: Process, tool: String, timeout: TimeInterval) throws -> ProcessOutcome {
        let ended = try supervise(process, timeout: timeout, killGrace: killGrace) { timedOut in timedOut ? 0 : drainGrace }
        guard !ended.timedOut else { throw LiveError.timedOut(tool: tool, seconds: timeout) }
        return ended.outcome
    }

    /// The one place a process is started, watched and drained, for the live tools and the background runs.
    /// `launch` starts it (it may refuse by throwing); `drain` is called once it has exited and gives how long the
    /// pipes may stay open, counted from the exit (#101: a deadline cap would lose the output of a late answer).
    static func supervise(
        _ process: Process,
        timeout: TimeInterval,
        killGrace: TimeInterval,
        launch: (Process) throws -> Void = { try $0.run() },
        drain: (_ timedOut: Bool) -> TimeInterval
    ) throws -> (outcome: ProcessOutcome, timedOut: Bool) {
        let out = Pipe()
        let err = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = out
        process.standardError = err
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try launch(process)

        let output = PipeReader(out.fileHandleForReading)
        let errors = PipeReader(err.fileHandleForReading)
        defer {
            output.stop()
            errors.stop()
        }
        let timedOut = exited.wait(timeout: .now() + timeout) == .timedOut
        if timedOut {
            stopGroup(of: process, exited: exited, grace: killGrace)
        }
        let grace = DispatchTime.now() + drain(timedOut)
        output.wait(until: grace)
        errors.wait(until: grace)
        return (ProcessOutcome(status: process.terminationStatus, output: output.data, errors: errors.data), timedOut)
    }

    /// `Process` starts the tool as leader of its own group. #101: the whole group gets SIGTERM, then SIGKILL, so
    /// what a login shell profile started cannot outlive the timeout and keep the pipes open.
    private static func stopGroup(of process: Process, exited: DispatchSemaphore, grace: TimeInterval) {
        let group = -process.processIdentifier
        kill(group, SIGTERM)
        let leaderExited = exited.wait(timeout: .now() + grace) == .success
        if !leaderExited || kill(group, 0) == 0 {
            kill(group, SIGKILL)
        }
        if !leaderExited {
            exited.wait()
        }
    }
}

/// Collects a pipe through a readability handler: no thread waits on it, so stopping it leaves nothing blocked.
final class PipeReader: Sendable {
    private let handle: FileHandle
    private let buffer = OSAllocatedUnfairLock(initialState: Data())
    private let finished = DispatchSemaphore(value: 0)

    init(_ handle: FileHandle) {
        self.handle = handle
        handle.readabilityHandler = { [buffer, finished] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                finished.signal()
            } else {
                buffer.withLock { $0.append(chunk) }
            }
        }
    }

    var data: Data {
        buffer.withLock { $0 }
    }

    func wait(until deadline: DispatchTime) {
        if finished.wait(timeout: deadline) == .success {
            // Lets a later wait return at once too.
            finished.signal()
        }
    }

    func stop() {
        handle.readabilityHandler = nil
    }
}
