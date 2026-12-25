import Foundation
import os
import Testing
@testable import TicklerCore

private func link(_ url: String) -> ReminderLink {
    let (kind, label) = LinkExtractor.classify(URL(string: url)!)
    return ReminderLink(reminderId: "x", position: 0, url: url, kind: kind, label: label)
}

struct LiveTargetTests {
    @Test func recognizesTargets() {
        #expect(LiveTarget(link: link("https://gitlab.com/acme/infra/monitoring/prober/-/merge_requests/221"))
            == .gitlabMR(host: "gitlab.com", project: "acme/infra/monitoring/prober", iid: 221))
        #expect(LiveTarget(link: link("https://git.example.org/team/app/-/merge_requests/7/diffs"))
            == .gitlabMR(host: "git.example.org", project: "team/app", iid: 7))
        #expect(LiveTarget(link: link("https://acme.atlassian.net/browse/OPS-42")) == .jira(host: "acme.atlassian.net", key: "OPS-42"))
        #expect(LiveTarget(link: link("https://github.com/octo/tool/pull/12")) == .githubPR(owner: "octo", repo: "tool", number: 12))
        #expect(LiveTarget(link: link("https://grafana.example.org/d/abc")) == nil)
        #expect(LiveTarget(link: link("https://gitlab.com/../-/merge_requests/1")) == nil)
        #expect(LiveTarget(link: link("https://gitlab.com/acme/./-/merge_requests/1")) == nil)
        #expect(LiveTarget(link: link("https://github.com/../tool/pull/12")) == nil)
        #expect(LiveTarget(link: link("https://github.com/octo/../pull/12")) == nil)
        #expect(LiveTarget(link: link("https://gitlab.com/acme/.github/-/merge_requests/1")) != nil)
    }

    @Test func rejectsUnexpectedCharacters() {
        #expect(LiveTarget(link: link("https://gitlab.com/a/b%20c/-/merge_requests/1")) == nil)
        #expect(LiveTarget(link: ReminderLink(
            reminderId: "x",
            position: 0,
            url: "https://acme.atlassian.net/browse/OPS-1;rm",
            kind: .jira,
            label: "x"
        )) == nil)
    }
}

struct LiveStatusParserTests {
    @Test func parsesAMergeRequest() throws {
        let mr = #"""
        {"iid":221,"title":"refactor(tools): share tools","state":"opened","draft":false,
         "detailed_merge_status":"not_approved","has_conflicts":false,"blocking_discussions_resolved":true,
         "web_url":"https://gitlab.com/acme/prober/-/merge_requests/221","author":{"username":"alice"},
         "head_pipeline":{"status":"success","web_url":"https://gitlab.com/acme/prober/-/pipelines/9"}}
        """#
        let approvals = #"""
        {"approvals_required":1,"approvals_left":1,"user_has_approved":false,"user_can_approve":true,"approved":false,
         "approved_by":[]}
        """#
        let status = try LiveStatusParser.mergeRequest(mr: Data(mr.utf8), approvals: Data(approvals.utf8))
        #expect(status.iid == 221)
        #expect(status.state == "opened")
        #expect(status.pipeline == .success)
        #expect(status.approvalsGiven == 0)
        #expect(status.approvalsRequired == 1)
        #expect(status.approvalsLeft == 1)
        #expect(status.canApproveNow)
        #expect(status.author == "alice")
    }

    @Test func approvalOutsideTheRulesDoesNotCount() throws {
        let mr = #"{"iid":7,"title":"t","state":"opened","draft":false,"detailed_merge_status":"not_approved","has_conflicts":false,"blocking_discussions_resolved":true,"web_url":"u","author":{"username":"bob"},"head_pipeline":null}"#
        let approvals = #"{"approvals_required":1,"approvals_left":1,"user_has_approved":false,"user_can_approve":true,"approved_by":[{"user":{"username":"GitLabDuo"}}]}"#
        let status = try LiveStatusParser.mergeRequest(mr: Data(mr.utf8), approvals: Data(approvals.utf8))
        #expect(status.approvalsGiven == 1)
        #expect(status.approvalsCounted == 0)
        #expect(!status.isApproved)
    }

    @Test func approvalCountFallsBackToTheRawCount() {
        var status = MergeRequestStatus(
            iid: 1, title: "t", state: "opened", draft: false, pipeline: nil, pipelineURL: nil,
            approvalsRequired: 2, approvalsGiven: 2, approvedBy: [], userHasApproved: false, userCanApprove: false,
            mergeStatus: "mergeable", hasConflicts: false, discussionsResolved: true, webURL: "u", author: nil, approvalsLeft: nil
        )
        #expect(status.approvalsCounted == 2)
        #expect(status.isApproved)
        status.approvalsGiven = 1
        #expect(!status.isApproved)
    }

    @Test func mergedOrApprovedCannotBeApproved() throws {
        let mr = #"{"iid":3,"title":"t","state":"merged","draft":false,"detailed_merge_status":"mergeable","has_conflicts":false,"blocking_discussions_resolved":true,"web_url":"u","author":{"username":"bob"},"head_pipeline":null}"#
        let approvals = #"{"approvals_required":2,"approvals_left":0,"user_has_approved":true,"user_can_approve":true,"approved_by":[{"user":{"username":"alice"}},{"user":{"username":"carol"}}]}"#
        let status = try LiveStatusParser.mergeRequest(mr: Data(mr.utf8), approvals: Data(approvals.utf8))
        #expect(status.pipeline == nil)
        #expect(status.approvalsGiven == 2)
        #expect(status.approvedBy == ["alice", "carol"])
        #expect(status.approvalsLeft == 0)
        #expect(!status.canApproveNow)
    }

    @Test func parsesATicket() throws {
        let raw = #"{"key":"OPS-42","fields":{"summary":"Rotate the keys","status":{"name":"In Progress","statusCategory":{"key":"indeterminate"}},"assignee":{"displayName":"Alice"}}}"#
        let ticket = try LiveStatusParser.ticket(Data(raw.utf8))
        #expect(ticket == TicketStatus(
            key: "OPS-42",
            summary: "Rotate the keys",
            status: "In Progress",
            category: .inProgress,
            assignee: "Alice"
        ))
        let unassigned = #"{"key":"OPS-1","fields":{"summary":"s","status":{"name":"Done","statusCategory":{"key":"done"}},"assignee":null}}"#
        #expect(try LiveStatusParser.ticket(Data(unassigned.utf8)).assignee == nil)
    }

    @Test func parsesAPullRequestAndSummarizesChecks() throws {
        let raw = #"""
        {"number":12,"title":"chore(deps): bump","state":"OPEN","isDraft":false,"reviewDecision":"REVIEW_REQUIRED",
         "url":"https://github.com/octo/tool/pull/12","statusCheckRollup":[
          {"__typename":"CheckRun","name":"test","status":"COMPLETED","conclusion":"SUCCESS"},
          {"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"FAILURE"},
          {"__typename":"CheckRun","name":"build","status":"IN_PROGRESS","conclusion":""},
          {"__typename":"StatusContext","context":"ci/legacy","state":"SUCCESS"}]}
        """#
        let pr = try LiveStatusParser.pullRequest(Data(raw.utf8))
        #expect(pr.checks == CheckSummary(passed: 2, failed: 1, pending: 1))
        #expect(pr.reviewDecision == "REVIEW_REQUIRED")
        #expect(pr.state == "OPEN")
    }
}

final class FakeRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [[String]] = []
    var calls: [[String]] {
        lock.withLock { recorded }
    }

    var responses: [String: String] = [:]
    var failure: LiveError?

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        lock.withLock { recorded.append([tool] + arguments) }
        if let failure {
            throw failure
        }
        let key = ([tool] + arguments).joined(separator: " ")
        guard let match = responses.first(where: { key.hasSuffix($0.key) }) else { return Data("{}".utf8) }
        return Data(match.value.utf8)
    }
}

/// Times out the first `stalls` calls, then answers `{}`; records the timeout each call was given (nil: the runner's own).
final class StallingRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var remaining: Int
    private var recorded: [TimeInterval?] = []
    var timeouts: [TimeInterval?] {
        lock.withLock { recorded }
    }

    init(stalls: Int) {
        remaining = stalls
    }

    func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try answer(tool, timeout: nil)
    }

    func run(_ tool: String, _: [String], timeout: TimeInterval) async throws -> Data {
        try answer(tool, timeout: timeout)
    }

    private func answer(_ tool: String, timeout: TimeInterval?) throws -> Data {
        let stalled = lock.withLock {
            recorded.append(timeout)
            remaining -= 1
            return remaining >= 0
        }
        if stalled {
            throw LiveError.timedOut(tool: tool, seconds: timeout ?? 60)
        }
        return Data(#"{"key":"PE-1","fields":{"summary":"s","status":{"name":"Done","statusCategory":{"key":"done"}}}}"#.utf8)
    }
}

struct LiveStatusFetcherReadTimeoutTests {
    @Test func aStalledReadIsTriedOnceMoreWithTheShortTimeout() async throws {
        let runner = StallingRunner(stalls: 1)
        _ = try await LiveStatusFetcher(runner: runner, jiraHost: nil, readTimeout: 15).fetch(.jira(
            host: "acme.atlassian.net",
            key: "PE-1"
        ))
        #expect(runner.timeouts == [15, 15])
    }

    @Test func aReadStalledTwiceFails() async {
        let runner = StallingRunner(stalls: 2)
        await #expect(throws: LiveError.timedOut(tool: "jira", seconds: 15)) {
            try await LiveStatusFetcher(runner: runner, jiraHost: nil, readTimeout: 15).fetch(.jira(
                host: "acme.atlassian.net",
                key: "PE-1"
            ))
        }
        #expect(runner.timeouts.count == 2)
    }

    @Test func aWriteKeepsTheRunnerLimitAndIsNeverRetried() async {
        let runner = StallingRunner(stalls: 1)
        let fetcher = LiveStatusFetcher(runner: runner, gitlabHosts: ["gitlab.com"])
        await #expect(throws: LiveError.self) {
            try await fetcher.approve(.gitlabMR(host: "gitlab.com", project: "a/b", iid: 1))
        }
        #expect(runner.timeouts == [nil])
    }
}

struct LiveStatusFetcherTests {
    @Test func gitLabCallsUseTheHostAndTheEncodedProject() async throws {
        let runner = FakeRunner()
        runner.responses = [
            "merge_requests/5": #"{"iid":5,"title":"t","state":"opened","draft":true,"detailed_merge_status":"draft_status","has_conflicts":true,"blocking_discussions_resolved":false,"web_url":"u","author":{"username":"a"},"head_pipeline":{"status":"failed","web_url":"p"}}"#,
            "merge_requests/5/approvals": #"{"approvals_required":1,"approvals_left":1,"user_has_approved":false,"user_can_approve":false,"approved_by":[]}"#,
        ]
        let fetcher = LiveStatusFetcher(runner: runner)
        let status = try await fetcher.fetch(.gitlabMR(host: "gitlab.com", project: "acme/infra/app", iid: 5))
        #expect(Set(runner.calls) == [
            ["glab", "api", "--hostname", "gitlab.com", "projects/acme%2Finfra%2Fapp/merge_requests/5"],
            ["glab", "api", "--hostname", "gitlab.com", "projects/acme%2Finfra%2Fapp/merge_requests/5/approvals"],
        ])
        guard case let .mergeRequest(mr) = status else { Issue.record("not an MR"); return }
        #expect(mr.draft && mr.hasConflicts && !mr.discussionsResolved && mr.pipeline == .failed)
    }

    @Test func aHostGlabHasNoLoginForIsNeverQueried() async {
        let runner = FakeRunner()
        let fetcher = LiveStatusFetcher(runner: runner, gitlabHosts: ["gitlab.com"])
        let target = LiveTarget.gitlabMR(host: "gitlab.attacker.example", project: "g/p", iid: 1)
        await #expect(throws: LiveError.unknownHost("gitlab.attacker.example")) { try await fetcher.fetch(target) }
        await #expect(throws: LiveError.unknownHost("gitlab.attacker.example")) { try await fetcher.approve(target) }
        await #expect(throws: LiveError.unknownHost("gitlab.attacker.example")) { try await fetcher.merge(target) }
        #expect(runner.calls.isEmpty)
    }

    @Test func aJiraLinkToAnotherServerIsNeverQueried() async {
        let runner = FakeRunner()
        let fetcher = LiveStatusFetcher(runner: runner, jiraHost: "acme.atlassian.net")
        await #expect(throws: LiveError.otherJiraServer("other.example.org")) {
            try await fetcher.fetch(.jira(host: "other.example.org", key: "OPS-1"))
        }
        #expect(runner.calls.isEmpty)
    }

    @Test func approvePostsToTheApproveEndpoint() async throws {
        let runner = FakeRunner()
        try await LiveStatusFetcher(runner: runner).approve(.gitlabMR(host: "gitlab.com", project: "acme/app", iid: 9))
        #expect(runner.calls == [["glab", "api", "--hostname", "gitlab.com", "-X", "POST", "projects/acme%2Fapp/merge_requests/9/approve"]])
    }

    @Test func jiraAndGitHubCalls() async throws {
        let runner = FakeRunner()
        runner.responses = [
            "--raw": #"{"key":"OPS-1","fields":{"summary":"s","status":{"name":"To Do","statusCategory":{"key":"new"}},"assignee":null}}"#,
            "statusCheckRollup,url": #"{"number":1,"title":"t","state":"MERGED","isDraft":false,"reviewDecision":"APPROVED","url":"u","statusCheckRollup":[]}"#,
        ]
        let fetcher = LiveStatusFetcher(runner: runner, jiraHost: "acme.atlassian.net")
        _ = try await fetcher.fetch(.jira(host: "acme.atlassian.net", key: "OPS-1"))
        _ = try await fetcher.fetch(.githubPR(owner: "octo", repo: "tool", number: 1))
        #expect(runner.calls == [
            ["jira", "issue", "view", "OPS-1", "--raw"],
            [
                "gh",
                "pr",
                "view",
                "https://github.com/octo/tool/pull/1",
                "--json",
                "number,title,state,isDraft,reviewDecision,statusCheckRollup,url",
            ],
        ])
    }

    @Test func mergePutsToTheMergeEndpoint() async throws {
        let runner = FakeRunner()
        let fetcher = LiveStatusFetcher(runner: runner)
        try await fetcher.merge(.gitlabMR(host: "gitlab.com", project: "acme/app", iid: 9))
        try await fetcher.merge(.gitlabMR(host: "gitlab.com", project: "acme/app", iid: 9), whenPipelinePasses: true)
        #expect(runner.calls == [
            ["glab", "api", "--hostname", "gitlab.com", "-X", "PUT", "projects/acme%2Fapp/merge_requests/9/merge"],
            ["glab", "api", "--hostname", "gitlab.com", "-X", "PUT", "projects/acme%2Fapp/merge_requests/9/merge", "-f", "auto_merge=true"],
        ])
    }

    @Test func mergeAvailabilityFollowsGitLab() throws {
        func status(_ mergeStatus: String, canMerge: Bool, draft: Bool = false) throws -> MergeRequestStatus {
            let mr = #"{"iid":1,"title":"t","state":"opened","draft":\#(draft),"detailed_merge_status":"\#(mergeStatus)","web_url":"u","user":{"can_merge":\#(canMerge)}}"#
            return try LiveStatusParser.mergeRequest(mr: Data(mr.utf8), approvals: Data("{}".utf8))
        }
        #expect(try status("mergeable", canMerge: true).canMergeNow)
        #expect(try !status("mergeable", canMerge: false).canMergeNow)
        #expect(try !status("not_approved", canMerge: true).canMergeNow)
        #expect(try !status("mergeable", canMerge: true, draft: true).canMergeNow)
        #expect(try status("ci_still_running", canMerge: true).canMergeWhenPipelinePasses)
    }

    @Test func approvingAnythingButAnMRIsRefused() async {
        await #expect(throws: LiveError.unsupported) {
            try await LiveStatusFetcher(runner: FakeRunner()).approve(.jira(host: "acme.atlassian.net", key: "OPS-1"))
        }
    }

    @Test func loginShellCommandPassesArgumentsAsParameters() {
        let command = LoginShellRunner.command(shell: "/bin/zsh", tool: "jira", arguments: ["issue", "view", "OPS-1; rm -rf ~"])
        #expect(command == ["/bin/zsh", "-lic", #"exec "$0" "$@""#, "jira", "issue", "view", "OPS-1; rm -rf ~"])
    }

    @Test func loginShellFallsBackToZshUnderANonPOSIXShell() {
        #expect(LoginShellRunner.posixShell("/opt/homebrew/bin/fish") == "/bin/zsh")
        #expect(LoginShellRunner.posixShell("/opt/homebrew/bin/nu") == "/bin/zsh")
        #expect(LoginShellRunner.posixShell(nil) == "/bin/zsh")
        #expect(LoginShellRunner.posixShell("") == "/bin/zsh")
        #expect(LoginShellRunner.posixShell("/bin/bash") == "/bin/bash")
        #expect(LoginShellRunner.posixShell("/opt/homebrew/bin/zsh") == "/opt/homebrew/bin/zsh")
    }

    @Test func appRunnerHandsTheToolItsExtraEnvironment() async throws {
        let runner = AppToolRunner { tool in tool == "env" ? ["TICKLER_PROBE": "token-value"] : [:] }
        let output = try await String(decoding: runner.run("env", []), as: UTF8.self)
        #expect(output.contains("TICKLER_PROBE=token-value"))
    }

    @Test func appRunnerStopsAToolThatNeverReturns() async {
        let runner = AppToolRunner(timeout: 0.5)
        let start = Date()
        await #expect(throws: LiveError.timedOut(tool: "sleep", seconds: 0.5)) {
            try await runner.run("sleep", ["60"])
        }
        // Without the timeout this takes 60 s; 20 s leaves room for loaded CI runners (seen at 6.6 s).
        #expect(Date().timeIntervalSince(start) < 20)
    }

    @Test func timeoutReadsAsAFailureOfTheTool() {
        #expect(LiveError.timedOut(tool: "glab", seconds: 60).description == "glab: timed out after 60 s")
    }

    @Test func failureMessageDropsColorCodesAndTrailingResets() {
        let stderr = "\u{1B}[31m\u{1B}[1mError:\u{1B}[0m 401 Unauthorized\n\u{1B}[0m\n"
        #expect(LiveError.failureMessage(Data(stderr.utf8)) == "Error: 401 Unauthorized")
        #expect(LiveError.failureMessage(Data("\u{1B}[0m".utf8)) == "")
    }
}

struct LiveStatusFinishedTests {
    @Test func finishedFollowsEachKind() throws {
        let merged = #"{"iid":1,"title":"t","state":"merged","web_url":"u"}"#
        let open = #"{"iid":2,"title":"t","state":"opened","web_url":"u"}"#
        #expect(try LiveStatus.mergeRequest(LiveStatusParser.mergeRequest(mr: Data(merged.utf8), approvals: Data("{}".utf8))).isFinished)
        #expect(try !LiveStatus.mergeRequest(LiveStatusParser.mergeRequest(mr: Data(open.utf8), approvals: Data("{}".utf8))).isFinished)
        let done = #"{"key":"OPS-1","fields":{"summary":"s","status":{"name":"Done","statusCategory":{"key":"done"}}}}"#
        #expect(try LiveStatus.ticket(LiveStatusParser.ticket(Data(done.utf8))).isFinished)
    }
}

struct JiraTokenDiscoveryTests {
    @Test func readsLiteralExportsOnly() {
        #expect(JiraTokenDiscovery.token(in: "# x\nexport JIRA_API_TOKEN=abc123\n") == "abc123")
        #expect(JiraTokenDiscovery.token(in: #"JIRA_API_TOKEN="ATATT3x-y_z=" # jira"#) == "ATATT3x-y_z=")
        #expect(JiraTokenDiscovery.token(in: "export JIRA_API_TOKEN=$(security find-generic-password -w)") == nil)
        #expect(JiraTokenDiscovery.token(in: "export JIRA_API_TOKEN=\"$TOKEN\"") == nil)
    }

    @Test func scansShellFilesAndSkipsProtectedFolders() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("home-\(UUID().uuidString)")
        let documents = home.appendingPathComponent("Documents")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        try "export JIRA_API_TOKEN=from-documents\n".write(to: documents.appendingPathComponent("zshrc"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: home.appendingPathComponent(".zshrc"),
            withDestinationURL: documents.appendingPathComponent("zshrc")
        )
        try "export JIRA_API_TOKEN=old\n".write(to: home.appendingPathComponent(".zsh_secrets.bak-1"), atomically: true, encoding: .utf8)
        try "export JIRA_API_TOKEN=secret-file\n".write(
            to: home.appendingPathComponent(".zsh_work_secrets"),
            atomically: true,
            encoding: .utf8
        )
        #expect(JiraTokenDiscovery.find(home: home) == .init(token: "secret-file", path: "~/.zsh_work_secrets"))
    }

    /// "secret" in a name also matches archives and disk images: only a file the size of a shell file is read.
    @Test func skipsAFileTooLargeToBeAShellFile() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let large = "export JIRA_API_TOKEN=from-archive\n" + String(repeating: "#", count: BoundedFile.defaultLimit)
        try large.write(to: home.appendingPathComponent("client_secret_backup.zip"), atomically: true, encoding: .utf8)
        #expect(JiraTokenDiscovery.find(home: home) == nil)
        #expect(BoundedFile.text(at: home.appendingPathComponent("client_secret_backup.zip")) == nil)
        #expect(BoundedFile.text(at: home.appendingPathComponent("client_secret_backup.zip"), limit: 2 << 20) == large)
        #expect(BoundedFile.data(at: home.appendingPathComponent("missing")) == nil)
    }
}

struct AppToolRunnerRetryTests {
    private struct Sandbox {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("retry-\(UUID().uuidString)")
        var marker: URL {
            root.appendingPathComponent("shell-called")
        }

        init(jira: String, shellStatus: Int = 0) throws {
            try FileManager.default.createDirectory(at: root.appendingPathComponent("bin"), withIntermediateDirectories: true)
            try script("bin/jira", jira)
            try script("shell", "#!/bin/sh\ntouch '\(marker.path)'\necho from-shell\nexit \(shellStatus)\n")
        }

        private func script(_ name: String, _ body: String) throws {
            let url = root.appendingPathComponent(name)
            try body.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }

        func runner(
            timeout: TimeInterval = 5, token: String? = nil, now: @escaping @Sendable () -> Date = { Date() }
        ) -> AppToolRunner {
            AppToolRunner(
                shell: LoginShellRunner(shell: root.appendingPathComponent("shell").path, timeout: 5),
                timeout: timeout,
                searchPath: [root.appendingPathComponent("bin").path, "/bin", "/usr/bin"],
                environment: { _ in token.map { ["JIRA_API_TOKEN": $0] } ?? [:] },
                now: now
            )
        }

        var shellWasCalled: Bool {
            FileManager.default.fileExists(atPath: marker.path)
        }

        /// True when the shell ran since the last call.
        func takeShellCall() -> Bool {
            defer { try? FileManager.default.removeItem(at: marker) }
            return shellWasCalled
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
        }
    }

    @Test func jiraFailureRetriesThroughTheLoginShell() async throws {
        let sandbox = try Sandbox(jira: "#!/bin/sh\necho nope >&2\nexit 1\n")
        defer { sandbox.cleanUp() }
        let output = try await String(decoding: sandbox.runner().run("jira", ["issue", "view", "OPS-1"]), as: UTF8.self)
        #expect(output == "from-shell\n")
        #expect(sandbox.shellWasCalled)
    }

    @Test func jiraTimeoutDoesNotRetryThroughTheLoginShell() async throws {
        let sandbox = try Sandbox(jira: "#!/bin/sh\nexec sleep 5\n")
        defer { sandbox.cleanUp() }
        await #expect(throws: LiveError.timedOut(tool: "jira", seconds: 0.5)) {
            try await sandbox.runner(timeout: 0.5).run("jira", [])
        }
        #expect(!sandbox.shellWasCalled)
    }

    /// A deleted ticket or a missing token fails on every poll: the profile is not sourced again each time.
    @Test func aShellThatNeverAnsweredIsLeftAloneForAWhile() async throws {
        let sandbox = try Sandbox(jira: "#!/bin/sh\necho nope >&2\nexit 1\n", shellStatus: 1)
        defer { sandbox.cleanUp() }
        let clock = OSAllocatedUnfairLock(initialState: Date(timeIntervalSince1970: 1_790_000_000))
        let runner = sandbox.runner(now: { clock.withLock(\.self) })
        await #expect(throws: LiveError.self) { try await runner.run("jira", []) }
        #expect(sandbox.takeShellCall())
        await #expect(throws: LiveError.failed(tool: "jira", message: "nope")) { try await runner.run("jira", []) }
        #expect(!sandbox.takeShellCall())
        clock.withLock { $0 += AppToolRunner.ShellFallback.pause }
        await #expect(throws: LiveError.self) { try await runner.run("jira", []) }
        #expect(sandbox.takeShellCall())
    }

    /// A user whose token comes from the profile depends on the shell: one failure must not switch it off.
    @Test func aShellThatAnsweredOnceIsAlwaysAsked() async throws {
        let sandbox = try Sandbox(jira: "#!/bin/sh\necho nope >&2\nexit 1\n")
        defer { sandbox.cleanUp() }
        let runner = sandbox.runner()
        _ = try await runner.run("jira", [])
        #expect(sandbox.takeShellCall())
        try "#!/bin/sh\ntouch '\(sandbox.marker.path)'\nexit 1\n".write(
            to: sandbox.root.appendingPathComponent("shell"), atomically: false, encoding: .utf8
        )
        await #expect(throws: LiveError.self) { try await runner.run("jira", []) }
        #expect(sandbox.takeShellCall())
        await #expect(throws: LiveError.self) { try await runner.run("jira", []) }
        #expect(sandbox.takeShellCall())
    }

    @Test func jiraWithAnAppTokenFailsWithoutTheShell() async throws {
        let sandbox = try Sandbox(jira: "#!/bin/sh\necho nope >&2\nexit 1\n")
        defer { sandbox.cleanUp() }
        await #expect(throws: LiveError.failed(tool: "jira", message: "nope")) {
            try await sandbox.runner(token: "t").run("jira", [])
        }
        #expect(!sandbox.shellWasCalled)
    }
}
