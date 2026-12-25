import Foundation
import Testing
@testable import TicklerCore

private let sessionId = "5b26f281-1806-47aa-8842-0e264f7b9d35"

/// How a session is reopened: which folders are accepted and what it costs to find the terminal.
struct ResumeOpeningTests {
    let registryDir: URL
    let folder: String

    init() throws {
        registryDir = FileManager.default.temporaryDirectory.appendingPathComponent("sessions-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: registryDir, withIntermediateDirectories: true)
        folder = FileManager.default.temporaryDirectory.path
    }

    func resumer(_ inspector: FakeInspector, _ driver: TerminalDriver) -> SessionResumer {
        SessionResumer(
            registry: SessionRegistry(directory: registryDir),
            inspector: inspector,
            driver: driver,
            desktopSessions: DesktopSessionIndex(directory: registryDir.appendingPathComponent("none")),
            opener: FakeOpener()
        )
    }

    func writeRecord(pid: Int32) throws {
        let json = #"{"sessionId":"\#(sessionId)","pid":\#(pid),"cwd":"/tmp","status":"idle"}"#
        try json.write(to: registryDir.appendingPathComponent("\(pid).json"), atomically: true, encoding: .utf8)
    }

    /// A folder name can hold Ctrl-U and a newline, which a terminal would take as "clear the line, run this".
    @Test func refusesAFolderWithControlCharacters() throws {
        let hostile = FileManager.default.temporaryDirectory.appendingPathComponent("tickler-\(UUID().uuidString)\u{15}touch pwned\n")
        try FileManager.default.createDirectory(at: hostile, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: hostile) }
        let driver = FakeDriver()
        #expect(throws: ResumeError.folderUnsafe) {
            try resumer(FakeInspector(), driver).resume(sessionId: sessionId, fallbackCwd: hostile.path)
        }
        #expect(throws: ResumeError.folderUnsafe) {
            try resumer(FakeInspector(), driver).startFresh(cwd: hostile.path, prompt: "go")
        }
        #expect(driver.calls.isEmpty)
    }

    /// Each "is it running" is a process (`wezterm cli list`, `osascript`): one resume asks each terminal once at most.
    @Test func asksEachTerminalOnceWhetherItRuns() throws {
        let stopped = FakeDriver()
        stopped.running = false
        let running = FakeDriver()
        let composite = CompositeTerminalDriver(members: [
            .init(name: "wezterm", driver: stopped, installed: true),
            .init(name: "iterm", driver: running, installed: true),
        ])
        #expect(try resumer(FakeInspector(), composite).resume(sessionId: sessionId, fallbackCwd: folder) == .spawned(paneId: "iterm:42"))
        #expect(stopped.runningChecks == 1)
        #expect(running.runningChecks == 1)

        try writeRecord(pid: 100)
        let inspector = FakeInspector()
        inspector.alive = [100]
        inspector.ttys = [100: "/dev/ttys003"]
        running.panes = ["/dev/ttys003": "3"]
        #expect(try resumer(inspector, composite).resume(sessionId: sessionId, fallbackCwd: nil) == .focused(paneId: "iterm:3"))
        #expect(stopped.runningChecks == 2)
        #expect(running.runningChecks == 2)
    }

    @Test func aStoppedTerminalStartsAWindowThroughTheComposite() throws {
        let wezterm = FakeDriver()
        wezterm.running = false
        let composite = CompositeTerminalDriver(members: [.init(name: "wezterm", driver: wezterm, installed: true)])
        #expect(try resumer(FakeInspector(), composite).resume(sessionId: sessionId, fallbackCwd: folder) == .startedWindow)
        #expect(wezterm.calls == ["start \(folder)"])
        #expect(wezterm.runningChecks == 1)
    }

    @Test func skipsARegistryFileTooLargeToBeARecord() throws {
        let padding = String(repeating: " ", count: BoundedFile.defaultLimit)
        let json = #"{"sessionId":"\#(sessionId)","pid":77,"cwd":"/tmp"\#(padding)}"#
        try json.write(to: registryDir.appendingPathComponent("77.json"), atomically: true, encoding: .utf8)
        try writeRecord(pid: 78)
        #expect(SessionRegistry(directory: registryDir).allRecords().map(\.pid) == [78])
    }
}
