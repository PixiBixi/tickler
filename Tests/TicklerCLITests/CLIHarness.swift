import Foundation
import Testing
@testable import TicklerCLI
import TicklerCore

struct CLIResult {
    let code: Int32
    let out: String
    let err: String

    func jsonObject() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
    }

    func jsonArray() throws -> [[String: Any]] {
        try #require(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [[String: Any]])
    }
}

/// Runs the command in-process against a temporary database, with a fixed clock: Thursday 2026-10-01 10:45 in Paris.
struct CLIHarness {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    static let now = StrictDate.parse("2026-10-01 10:45", calendar: calendar)!

    var database = FileManager.default.temporaryDirectory
        .appendingPathComponent("tickler-cli-\(UUID().uuidString)/tickler.sqlite").path
    /// No jira config: a Jira link is then checked against no server, whatever the machine running the tests has.
    var environment: [String: String] = ["JIRA_CONFIG_FILE": "/nonexistent/tickler-tests/jira.yml"]
    var stdin = ""
    /// The clock of this harness: `CLIHarness.now` unless a test moves it.
    var clock = CLIHarness.now
    var fetchApple: @Sendable (String) throws -> Data = { _ in Data("[]".utf8) }
    var liveRunner: CommandRunning = StubRunner(responses: [:])
    var gitRoot: @Sendable (String) -> String? = { _ in nil }
    var folderExists: @Sendable (String) -> Bool = { _ in true }
    var notifyChange: @Sendable () -> Void = {}
    /// Never the network, never a Caskroom: a test that needs either sets it.
    var httpFetcher: HTTPFetching = ThrowingFetcher()
    var fileExists: @Sendable (String) -> Bool = { _ in false }
    var upgradeRunner: CommandRunning = RecordingRunner()

    func run(_ arguments: String...) -> CLIResult {
        run(arguments)
    }

    func run(_ arguments: [String]) -> CLIResult {
        let out = Output()
        let err = Output()
        let input = stdin
        let apple = fetchApple
        let clock = clock
        var context = CLIContext(
            environment: environment, currentDirectory: "/work/current", calendar: Self.calendar, now: { clock },
            readStdin: { input }, notifyChange: notifyChange, makeDriver: { nil }, fetchAppleReminders: apple, stdout: out, stderr: err
        )
        context.liveRunner = liveRunner
        context.gitRoot = gitRoot
        context.folderExists = folderExists
        context.httpFetcher = httpFetcher
        context.fileExists = fileExists
        context.upgradeRunner = upgradeRunner
        // The update files sit next to the database, so the temporary one isolates them too.
        context.environment["TICKLER_DB"] = database
        let code = TicklerCommand.run(arguments + ["--db", database], context: context)
        return CLIResult(code: code, out: out.captured, err: err.captured)
    }

    func store() throws -> ReminderStore {
        try ReminderStore(database: TicklerDatabase(path: database), calendar: Self.calendar, now: { [clock] in clock }, onChange: {})
    }
}

/// Answers a tool call by the suffix of its command line; throws for the tools listed in `failing`.
struct StubRunner: CommandRunning {
    let responses: [String: String]
    var failing: Set<String> = []

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        if failing.contains(tool) {
            throw LiveError.failed(tool: tool, message: "not logged in")
        }
        let line = ([tool] + arguments).joined(separator: " ")
        return Data((responses.first { line.hasSuffix($0.key) }?.value ?? "{}").utf8)
    }
}

struct ThrowingFetcher: HTTPFetching {
    struct Offline: Error {}

    func get(_: URL) async throws -> Data {
        throw Offline()
    }
}

/// Answers a fixed body for every URL.
struct FixedFetcher: HTTPFetching {
    let body: String

    func get(_: URL) async throws -> Data {
        Data(body.utf8)
    }
}

/// Records every command line; each one succeeds with no output, or fails when it contains a word of `failingOn`.
final class RecordingRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    private let failingOn: String?
    private let appRunning: Bool

    init(failingOn: String? = nil, appRunning: Bool = false) {
        self.failingOn = failingOn
        self.appRunning = appRunning
    }

    var lines: [String] {
        lock.withLock { recorded }
    }

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        // pgrep only answers "is the app running"; it is not recorded so tests list the actions.
        if tool == "/usr/bin/pgrep" {
            if appRunning, !lines.contains(where: { $0.hasPrefix("/bin/kill") }) { return Data("42\n".utf8) }
            throw LiveError.failed(tool: tool, message: "no process")
        }
        let line = ([tool] + arguments).joined(separator: " ")
        lock.withLock { recorded.append(line) }
        if let failingOn, line.contains(failingOn) {
            throw LiveError.failed(tool: tool, message: "boom")
        }
        return Data()
    }
}
