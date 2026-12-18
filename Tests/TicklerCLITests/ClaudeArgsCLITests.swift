import Foundation
import Testing
@testable import TicklerCLI
import TicklerCore

struct ClaudeArgsCLITests {
    @Test func addAndEditRoundTrip() throws {
        var cli = CLIHarness()
        cli.environment["HOME"] = "/Users/someone"
        let plain = try cli.run("add", "plain", "--at", "2026-10-02 10:00", "--json").jsonObject()
        #expect(plain["claudeArgs"] as? [String] == [])
        let object = try cli.run(
            "add", "fill timmi", "--at", "2026-10-02 17:00", "--claude-arg", "--chrome", "--claude-arg", "--model=opus", "--json"
        ).jsonObject()
        #expect(object["claudeArgs"] as? [String] == ["--chrome", "--model=opus"])
        let id = try #require(object["id"] as? String)
        let edited = try cli.run("edit", id, "--claude-arg", "--add-dir=~/src", "--json").jsonObject()
        #expect(edited["claudeArgs"] as? [String] == ["--add-dir=/Users/someone/src"])
        #expect(try cli.run("edit", id, "--claude-arg", "", "--json").jsonObject()["claudeArgs"] as? [String] == [])
    }

    @Test func showListsTheFlags() throws {
        let cli = CLIHarness()
        let object = try cli.run("add", "fill timmi", "--at", "2026-10-02 17:00", "--claude-arg", "--chrome", "--json").jsonObject()
        let id = try #require(object["id"] as? String)
        #expect(cli.run("show", id).out.contains("claude flags: --chrome"))
    }

    @Test func refusesAFlagOffTheAllowlist() {
        let cli = CLIHarness()
        let added = cli.run("add", "x", "--claude-arg", "--dangerously-skip-permissions")
        #expect(added.code == 2)
        #expect(added.err.contains("--chrome"))
        #expect(added.err.contains("--add-dir"))
        let model = cli.run("add", "x", "--claude-arg", "--model=$(rm -rf ~)")
        #expect(model.code == 2)
        let edited = cli.run("edit", "abcdef", "--claude-arg", "--permission-mode=bypassPermissions")
        #expect(edited.code == 2)
    }

    @Test func seriesTakeTheFlags() throws {
        let cli = CLIHarness()
        let object = try cli.run(
            "add", "timmi", "--at", "2026-10-02 17:00", "--every", "weekday", "--claude-arg", "--chrome", "--json"
        ).jsonObject()
        #expect(object["claudeArgs"] as? [String] == ["--chrome"])
        let id = try #require(object["id"] as? String)
        let edited = try cli.run("edit", id, "--series", "--claude-arg", "--model=sonnet", "--json").jsonObject()
        #expect(edited["claudeArgs"] as? [String] == ["--model=sonnet"])
        let all = try cli.run("list", "--due", "all", "--json").jsonArray()
        #expect(all.allSatisfy { $0["claudeArgs"] as? [String] == ["--model=sonnet"] })
    }
}
