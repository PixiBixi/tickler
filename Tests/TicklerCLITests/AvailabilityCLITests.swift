import Foundation
import Testing
@testable import TicklerCLI
import TicklerCore

struct AvailabilityCLITests {
    @Test func addAndEditRoundTrip() throws {
        let cli = CLIHarness()
        let plain = try cli.run("add", "plain", "--at", "2026-10-02 10:00", "--json").jsonObject()
        #expect(plain["availability"] is NSNull)
        let object = try cli.run("add", "focus", "--at", "2026-10-02 10:00", "--availability", "busy", "--json").jsonObject()
        #expect(object["availability"] as? String == "busy")
        let id = try #require(object["id"] as? String)
        #expect(try cli.run("edit", id, "--availability", "free", "--json").jsonObject()["availability"] as? String == "free")
        #expect(try cli.run("edit", id, "--availability", "default", "--json").jsonObject()["availability"] is NSNull)
    }

    @Test func rejectsAnUnknownValue() {
        let result = CLIHarness().run("add", "focus", "--availability", "tentative")
        #expect(result.code == 2)
    }

    @Test func seriesFollowTheDefault() {
        let added = CLIHarness().run("add", "standup", "--at", "2026-10-02 10:00", "--every", "day", "--availability", "busy")
        #expect(added.code == 2)
        #expect(added.err.contains("--availability cannot be used with --every"))
        let edited = CLIHarness().run("edit", "abcdef", "--series", "--availability", "busy")
        #expect(edited.code == 2)
        #expect(edited.err.contains("--series cannot change --availability"))
    }
}
