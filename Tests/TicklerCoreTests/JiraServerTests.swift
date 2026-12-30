import Foundation
import Testing
@testable import TicklerCore

struct JiraServerTests {
    private func withConfig(_ text: String, at relative: String, _ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("jira-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        try body(root)
    }

    @Test func readsTheTopLevelServerKey() {
        let config = "auth_type: api_token\nboard:\n    server: nested.example\nserver: \"https://Acme.atlassian.net\"\nlogin: a@b.c\n"
        #expect(JiraServer.parse(config) == "acme.atlassian.net")
        #expect(JiraServer.parse("login: a@b.c\n") == nil)
    }

    @Test func findsTheConfigWhereJiraCliDoes() throws {
        try withConfig("server: https://xdg.example.org\n", at: ".jira/.config.yml") { root in
            #expect(JiraServer.current(environment: ["XDG_CONFIG_HOME": root.path]) == "xdg.example.org")
        }
        try withConfig("server: https://home.example.org/jira\n", at: ".config/.jira/.config.yml") { root in
            #expect(JiraServer.current(environment: ["HOME": root.path]) == "home.example.org")
        }
        try withConfig("server: https://file.example.org\n", at: "custom.yml") { root in
            let environment = ["JIRA_CONFIG_FILE": root.appendingPathComponent("custom.yml").path, "HOME": "/nonexistent"]
            #expect(JiraServer.current(environment: environment) == "file.example.org")
            #expect(JiraServer.current(environment: environment.merging(["JIRA_SERVER": "https://env.example.org"]) { $1 })
                == "env.example.org")
        }
    }

    @Test func anUnreadableConfigChecksNothing() {
        #expect(JiraServer.current(environment: ["JIRA_CONFIG_FILE": "/nonexistent/jira.yml"]) == nil)
    }

    @Test(arguments: [
        ("https://acme.atlassian.net", "acme.atlassian.net"), ("https://jira.example.com/", "jira.example.com"),
        ("https://jira.example.com/jira", nil), ("https://jira.example.com:8443", nil),
    ])
    func issueLinksNeedAServerAtTheRoot(server: String, host: String?) {
        #expect(JiraServer.rootHost(environment: ["JIRA_SERVER": server]) == host)
    }
}
