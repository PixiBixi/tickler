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
}
