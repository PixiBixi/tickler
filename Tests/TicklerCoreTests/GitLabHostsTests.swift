import Foundation
import Testing
@testable import TicklerCore

struct GitLabHostsTests {
    @Test func readsTheHostsGlabIsLoggedInTo() {
        let config = """
        git_protocol: ssh
        host: gitlab.com
        hosts:
            gitlab.com:
                api_protocol: https
                token: secret
                user: alice
            gitlab.example.org:
                api_host: gitlab.example.org
                container_registry_domains: gitlab.example.org,registry.example.org
        last_seen_version: v1.122.0
        """
        #expect(GitLabHosts.parse(config) == ["gitlab.com", "gitlab.example.org"])
    }

    @Test func ignoresKeysOutsideTheHostsMap() {
        #expect(GitLabHosts.parse("aliases:\n    co:\n        x: y\nhost: evil.example\n").isEmpty)
    }

    @Test func alwaysKnowsGitLabDotComAndTheEnvironmentHost() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try "hosts:\n    git.corp.example:\n        token: x\n".write(
            to: directory.appendingPathComponent("config.yml"), atomically: true, encoding: .utf8
        )
        let hosts = GitLabHosts.current(environment: ["GLAB_CONFIG_DIR": directory.path, "GITLAB_HOST": "https://gitlab.other.example/"])
        #expect(hosts == ["gitlab.com", "git.corp.example", "gitlab.other.example"])
    }

    @Test func aMissingConfigLeavesOnlyGitLabDotCom() {
        #expect(GitLabHosts.current(environment: ["GLAB_CONFIG_DIR": "/nonexistent/glab"]) == ["gitlab.com"])
    }
}

struct GitLabTokenScopeTests {
    private let token = ["GITLAB_TOKEN": "t", "GITLAB_ACCESS_TOKEN": "a", "OAUTH_TOKEN": "o", "HOME": "/h"]

    @Test func theEnvironmentTokenBelongsToGitLabHostOrGitLabDotCom() {
        #expect(GitLabHosts.tokenHost(environment: [:]) == "gitlab.com")
        #expect(GitLabHosts.tokenHost(environment: ["GITLAB_HOST": "https://Git.Corp.example/"]) == "git.corp.example")
        #expect(GitLabHosts.tokenHost(environment: ["GITLAB_URI": "git.uri.example"]) == "git.uri.example")
    }

    @Test func glabKeepsTheTokenOnlyForItsOwnHost() {
        let own = GitLabHosts.environment(token, tool: "glab", arguments: ["api", "--hostname", "gitlab.com", "x"])
        #expect(own == token)
        let other = GitLabHosts.environment(token, tool: "glab", arguments: ["api", "--hostname", "git.corp.example", "x"])
        #expect(other == ["HOME": "/h"])
        let scoped = token.merging(["GITLAB_HOST": "git.corp.example"]) { _, new in new }
        #expect(GitLabHosts.environment(scoped, tool: "glab", arguments: ["api", "--hostname", "gitlab.com"])["GITLAB_TOKEN"] == nil)
        #expect(GitLabHosts.environment(scoped, tool: "glab", arguments: ["api", "--hostname=git.corp.example"]) == scoped)
    }

    @Test func otherToolsKeepTheirEnvironment() {
        #expect(GitLabHosts.environment(token, tool: "gh", arguments: ["--hostname", "git.corp.example"]) == token)
    }
}

/// A fake glab printing the token it was given, behind each runner.
struct GitLabTokenRunnerTests {
    private struct Sandbox {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("token-\(UUID().uuidString)")
        var bin: String {
            root.appendingPathComponent("bin").path
        }

        init() throws {
            try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
            try script("bin/glab", "#!/bin/sh\nprintf '%s' \"${GITLAB_TOKEN:-none}\"\n")
            // A login shell whose profile exports the token: the app's own environment does not have it.
            try script("shell", """
            #!/bin/sh
            shift
            export PATH='\(bin)':"$PATH" GITLAB_TOKEN=from-profile GITLAB_HOST=git.corp.example
            exec /bin/sh -c "$@"
            """)
        }

        private func script(_ name: String, _ body: String) throws {
            let url = root.appendingPathComponent(name)
            try body.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }

        var shell: LoginShellRunner {
            LoginShellRunner(shell: root.appendingPathComponent("shell").path, timeout: 5)
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func output(_ runner: CommandRunning, host: String) async throws -> String {
        try await String(decoding: runner.run("glab", ["api", "--hostname", host, "projects/1"]), as: UTF8.self)
    }

    @Test func directRunnerWithholdsTheTokenFromOtherHosts() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let runner = DirectRunner(environment: ["PATH": sandbox.bin + ":/usr/bin:/bin", "GITLAB_TOKEN": "env"])
        #expect(try await output(runner, host: "gitlab.com") == "env")
        #expect(try await output(runner, host: "git.corp.example") == "none")
    }

    @Test func appRunnerWithholdsTheTokenFromOtherHosts() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        let runner = AppToolRunner(searchPath: [sandbox.bin, "/usr/bin", "/bin"]) { _ in
            ["GITLAB_TOKEN": "env", "GITLAB_HOST": "git.corp.example"]
        }
        #expect(try await output(runner, host: "git.corp.example") == "env")
        #expect(try await output(runner, host: "gitlab.com") == "none")
    }

    @Test func loginShellChecksTheTokenItsProfileExports() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        #expect(try await output(sandbox.shell, host: "git.corp.example") == "from-profile")
        #expect(try await output(sandbox.shell, host: "gitlab.com") == "none")
    }
}
