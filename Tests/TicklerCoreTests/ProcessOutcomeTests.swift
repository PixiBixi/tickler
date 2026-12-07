import Foundation
import Testing
@testable import TicklerCore

struct ProcessOutcomeTests {
    /// On a GCD thread: a blocking run on the cooperative pool stalls every other test for its whole duration.
    private func run(_ script: String, timeout: TimeInterval) async throws -> ProcessOutcome {
        try await ProcessOutcome.runDetached(tool: "sh", timeout: timeout) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", script]
            return process
        }
    }

    @Test func readsBothOutputs() async throws {
        let outcome = try await run("echo out; echo err >&2; exit 3", timeout: 10)
        #expect(outcome.status == 3)
        #expect(String(decoding: outcome.output, as: UTF8.self) == "out\n")
        #expect(String(decoding: outcome.errors, as: UTF8.self) == "err\n")
    }

    @Test func readsAnOutputLargerThanThePipeBuffer() async throws {
        let outcome = try await run("head -c 300000 /dev/zero; head -c 300000 /dev/zero >&2", timeout: 10)
        #expect(outcome.output.count == 300_000)
        #expect(outcome.errors.count == 300_000)
    }

    @Test func returnsWhenAChildKeepsThePipeOpen() async throws {
        let start = Date()
        let outcome = try await run("sleep 8 & echo done", timeout: 20)
        #expect(String(decoding: outcome.output, as: UTF8.self) == "done\n")
        #expect(Date().timeIntervalSince(start) < ProcessOutcome.drainGrace + 3)
    }

    /// `terminate()` already signals the group; a child ignoring SIGTERM is only stopped by the group SIGKILL.
    @Test func aTimeoutStopsWhatTheToolStarted() async throws {
        let pidFile = FileManager.default.temporaryDirectory.appendingPathComponent("pid-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: pidFile) }
        await #expect(throws: LiveError.timedOut(tool: "sh", seconds: 1)) {
            try await run("(trap '' TERM; exec sleep 30) & echo $! > '\(pidFile.path)'; wait", timeout: 1)
        }
        let pid = try #require(Int32(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        defer { kill(pid, SIGKILL) }
        let deadline = Date().addingTimeInterval(3)
        while kill(pid, 0) == 0, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(kill(pid, 0) != 0, "the background child survived the timeout")
    }

    @Test func outputWrittenRightBeforeTheDeadlineIsReadWhole() async throws {
        let outcome = try await run("sleep 1.5; (sleep 1.3; echo late) & echo early", timeout: 2.75)
        #expect(String(decoding: outcome.output, as: UTF8.self) == "early\nlate\n")
    }

    @Test func hungToolsLeaveTheCooperativePoolFree() async throws {
        let runner = DirectRunner(timeout: 10)
        let hung = (0 ..< ProcessInfo.processInfo.activeProcessorCount * 2).map { _ in
            Task { try await runner.run("sleep", ["6"]) }
        }
        let start = Date()
        _ = await Task.detached { 1 }.value
        // A blocked pool waits for the 6 s sleeps; 4 s leaves room for slow CI runners (seen at 2.4 s).
        #expect(Date().timeIntervalSince(start) < 4)
        for task in hung {
            _ = try await task.value
        }
    }

    @Test func directRunnerStopsAToolThatNeverReturns() async {
        await #expect(throws: LiveError.timedOut(tool: "sleep", seconds: 0.5)) {
            try await DirectRunner(timeout: 0.5).run("sleep", ["5"])
        }
    }

    @Test func terminalCommandTimesOutAsAResumeError() async {
        let error = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                do {
                    try WezTermDriver.execute(URL(fileURLWithPath: "/bin/sleep"), ["5"], timeout: 0.5)
                    continuation.resume(returning: ResumeError?.none)
                } catch {
                    continuation.resume(returning: error as? ResumeError)
                }
            }
        }
        #expect(error == ResumeError.terminal("sleep: timed out after 0.5 s"))
    }
}
