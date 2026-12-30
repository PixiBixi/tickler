import Foundation
import Testing
@testable import TicklerCore

struct ToolCheckTests {
    @Test func installUsesTheHomebrewFormulaNames() {
        #expect(ToolCheck.installArguments(for: [.glab, .jira, .gh]) == ["install", "glab", "jira-cli", "gh"])
    }

    @Test func locatesToolsInTheSearchPath() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("locate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let gh = root.appendingPathComponent("gh")
        FileManager.default.createFile(atPath: gh.path, contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
        FileManager.default.createFile(
            atPath: root.appendingPathComponent("glab").path,
            contents: Data(),
            attributes: [.posixPermissions: 0o644]
        )
        let search = ["/nonexistent", root.path]
        #expect(ToolCheck.locate(.gh, in: search) == gh.path)
        #expect(ToolCheck.locate(.glab, in: search) == nil)
        #expect(ToolCheck.locate(.jira, in: search) == nil)
    }

    private func fakeBrew(_ body: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("brew-\(UUID().uuidString)")
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    @Test func installReturnsTheLastLinesOrTheError() async throws {
        let ok = try fakeBrew("echo one; echo two; echo three; echo four")
        let failing = try fakeBrew("echo progress; echo 'Error: no formula' >&2; exit 1")
        defer { try? FileManager.default.removeItem(at: ok) }
        defer { try? FileManager.default.removeItem(at: failing) }
        #expect(try await ToolCheck.install([.gh], brew: ok) == "two\nthree\nfour")
        await #expect(throws: LiveError.failed(tool: "brew", message: "Error: no formula")) {
            try await ToolCheck.install([.gh], brew: failing)
        }
    }

    @Test func installStopsABrewThatNeverReturns() async throws {
        let hung = try fakeBrew("exec sleep 10")
        defer { try? FileManager.default.removeItem(at: hung) }
        await #expect(throws: LiveError.timedOut(tool: "brew", seconds: 0.5)) {
            try await ToolCheck.install([.gh], brew: hung, timeout: 0.5)
        }
    }

    @Test func onlyJiraNeedsTheShell() {
        #expect(AppToolRunner.needsShell("jira"))
        #expect(!AppToolRunner.needsShell("glab"))
        #expect(!AppToolRunner.needsShell("gh"))
    }

    @Test func loginCommands() {
        #expect(ExternalTool.allCases.map(\.loginCommand) == ["glab auth login", "jira init", "gh auth login"])
    }

    @Test func accountChecksAskWhoIsLoggedIn() {
        #expect(ToolCheck.accountArguments(for: .glab) == ["api", "user"])
        #expect(ToolCheck.accountArguments(for: .gh) == ["api", "user"])
        #expect(ToolCheck.accountArguments(for: .jira) == ["me"])
    }

    @Test func accountNameIsReadFromEachAnswer() throws {
        #expect(try ToolCheck.account(of: .glab, from: Data(#"{"id":7,"username":"jdoe"}"#.utf8)) == "jdoe")
        #expect(try ToolCheck.account(of: .gh, from: Data(#"{"login":"octo","id":1}"#.utf8)) == "octo")
        #expect(try ToolCheck.account(of: .jira, from: Data("jdoe@example.com\n".utf8)) == "jdoe@example.com")
    }

    @Test func anAnswerWithoutAnAccountIsUnreadable() {
        #expect(throws: LiveError.unreadable("glab account")) {
            try ToolCheck.account(of: .glab, from: Data(#"{"message":"401 Unauthorized"}"#.utf8))
        }
        #expect(throws: LiveError.unreadable("gh account")) { try ToolCheck.account(of: .gh, from: Data("not json".utf8)) }
        #expect(throws: LiveError.unreadable("jira account")) { try ToolCheck.account(of: .jira, from: Data("  \n".utf8)) }
        #expect(throws: LiveError.unreadable("jira account")) { try ToolCheck.account(of: .jira, from: Data("a\nb".utf8)) }
    }

    @Test func eachTargetNamesItsTool() {
        #expect(LiveTarget.gitlabMR(host: "gitlab.com", project: "a/b", iid: 1).tool == .glab)
        #expect(LiveTarget.jira(host: "acme.atlassian.net", key: "OPS-1").tool == .jira)
        #expect(LiveTarget.githubPR(owner: "o", repo: "r", number: 1).tool == .gh)
    }

    @Test func versionComesFromTheCellarPath() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cellar-\(UUID().uuidString)")
        let real = root.appendingPathComponent("Cellar/gh/2.97.0/bin/gh")
        try FileManager.default.createDirectory(at: real.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: real.path, contents: Data())
        let link = root.appendingPathComponent("bin/gh")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        #expect(ToolCheck.version(of: link.path) == "2.97.0")
        #expect(ToolCheck.version(of: "/bin/ls") == nil)
    }
}
