import Foundation
import Testing
@testable import TicklerCLI

struct TriggerCLITests {
    let mr = "https://gitlab.com/acme/app/-/merge_requests/412"

    @Test func addWithWhenAndNoDateUsesTheDefaultDeadline() throws {
        let object = try CLIHarness().run("add", "rebase", "--link", mr, "--when", "merged", "--json").jsonObject()
        #expect(object["trigger"] as? String == "merged")
        #expect(object["waiting"] as? Bool == true)
        #expect(object["due"] as? String == "2026-10-06 09:30")
        #expect(object["firedAt"] is NSNull)
        #expect(object["firedReason"] is NSNull)
    }

    @Test func addWithWhenAndAt() throws {
        let object = try CLIHarness().run("add", "rebase", "--link", mr, "--when", "approved", "--at", "2026-10-08 10:00", "--json")
            .jsonObject()
        #expect(object["due"] as? String == "2026-10-08 10:00")
        #expect(object["trigger"] as? String == "approved")
    }

    @Test func aTriggerFoundInTheNotesLinkIsAccepted() {
        #expect(CLIHarness().run("add", "rebase", "--notes", "see \(mr)", "--when", "merged").code == 0)
    }

    @Test func addRefusesBadTriggers() {
        let cli = CLIHarness()
        #expect(cli.run("add", "rebase", "--when", "merged").code == 2)
        #expect(cli.run("add", "rebase", "--link", mr, "--when", "soon").code == 2)
        let unsupported = cli.run("add", "rebase", "--link", mr, "--when", "jira:done")
        #expect(unsupported.code == 2)
        #expect(unsupported.err.contains("jira:done"))
        #expect(cli.run("add", "rebase", "--when", "merged").code == 2)
    }

    @Test func addRefusesAGitLabHostGlabHasNoLoginFor() {
        var cli = CLIHarness()
        cli.environment["GLAB_CONFIG_DIR"] = "/nonexistent/glab"
        let result = cli.run("add", "rebase", "--link", "https://gitlab.attacker.example/g/p/-/merge_requests/1", "--when", "merged")
        #expect(result.code == 2)
        #expect(result.err.contains("glab has no login for gitlab.attacker.example"))
    }

    @Test func addRefusesAJiraLinkToAnotherServer() {
        var cli = CLIHarness()
        cli.environment["JIRA_SERVER"] = "https://acme.atlassian.net"
        let other = cli.run("add", "ship", "--link", "https://jira.other.example/browse/OPS-12", "--when", "jira:done")
        #expect(other.code == 2)
        #expect(other.err.contains("another server than jira.other.example"))
        #expect(cli.run("add", "ship", "--link", "https://acme.atlassian.net/browse/OPS-12", "--when", "jira:done").code == 0)
    }

    @Test func addRefusesALinkTheWatcherCannotQuery() {
        let lowercase = CLIHarness().run("add", "ship", "--link", "https://acme.atlassian.net/browse/ops-12", "--when", "jira:done")
        #expect(lowercase.code == 2)
        #expect(lowercase.err.contains("cannot watch https://acme.atlassian.net/browse/ops-12"))
        #expect(CLIHarness().run("add", "ship", "--link", "https://acme.atlassian.net/browse/OPS-12", "--when", "jira:done").code == 0)
    }

    @Test func plainReminderJSONHasNullTrigger() throws {
        let object = try CLIHarness().run("add", "Thing", "--at", "2026-10-01 16:00", "--json").jsonObject()
        #expect(object["trigger"] is NSNull)
        #expect(object["waiting"] as? Bool == false)
    }

    @Test func editSetsReplacesAndRemovesTheTrigger() throws {
        let cli = CLIHarness()
        let id = try #require(cli.run("add", "rebase", "--link", mr, "--at", "2026-10-02 10:00", "--json").jsonObject()["id"] as? String)
        #expect(try cli.run("edit", id, "--when", "pipeline-green", "--json").jsonObject()["trigger"] as? String == "pipeline-green")
        #expect(cli.run("edit", id, "--when", "jira:done").code == 2)
        let cleared = try cli.run("edit", id, "--when", "", "--json").jsonObject()
        #expect(cleared["trigger"] is NSNull)
        #expect(cleared["waiting"] as? Bool == false)
    }

    @Test func editAtKeepsTheReminderWaiting() throws {
        let cli = CLIHarness()
        let id = try #require(cli.run("add", "rebase", "--link", mr, "--when", "merged", "--json").jsonObject()["id"] as? String)
        let moved = try cli.run("edit", id, "--at", "2026-10-09 09:30", "--json").jsonObject()
        #expect(moved["due"] as? String == "2026-10-09 09:30")
        #expect(moved["trigger"] as? String == "merged")
    }

    @Test func listWaitingShowsOnlyWaitingRemindersAtAnyDate() throws {
        let cli = CLIHarness()
        _ = cli.run("add", "plain", "--at", "2026-10-01 16:00")
        let id = try #require(cli.run("add", "rebase", "--link", mr, "--when", "merged", "--json").jsonObject()["id"] as? String)
        #expect(try cli.run("list", "--waiting", "--json").jsonArray().map { $0["id"] as? String } == [id])
        #expect(try cli.run("list", "--json").jsonArray().count == 1)
    }

    @Test func tableShowsAWaitingGroup() throws {
        let cli = CLIHarness()
        _ = cli.run("add", "rebase", "--link", mr, "--when", "merged")
        let table = try ReminderTable(now: CLIHarness.now, calendar: CLIHarness.calendar, width: 100, color: false)
            .render(cli.store().list(.init(due: .all)))
        #expect(table.contains("Waiting (1)"))
        #expect(!table.contains("Later"))
    }

    @Test func editRefusesATriggerWhenNewNotesDropTheOnlyLink() throws {
        let cli = CLIHarness()
        let id = try #require(cli.run("add", "rebase", "--notes", "see \(mr)", "--at", "2026-10-02 10:00", "--json")
            .jsonObject()["id"] as? String)
        let refused = cli.run("edit", id, "--notes", "no link", "--when", "merged")
        #expect(refused.code == 2)
        #expect(refused.err.contains("merged"))
        let object = try cli.run("show", id, "--json").jsonObject()
        #expect(object["notes"] as? String == "see \(mr)")
        #expect((object["links"] as? [[String: Any]])?.count == 1)
        #expect(object["trigger"] is NSNull)
    }

    @Test func editRefusesNotesThatDropTheOnlyLinkTheTriggerWatches() throws {
        let cli = CLIHarness()
        let id = try #require(cli.run("add", "rebase", "--notes", "see \(mr)", "--when", "merged", "--json").jsonObject()["id"] as? String)
        let refused = cli.run("edit", id, "--notes", "no link")
        #expect(refused.code == 2)
        #expect(refused.err.contains("--when merged needs"))
        let object = try cli.run("show", id, "--json").jsonObject()
        #expect(object["notes"] as? String == "see \(mr)")
        #expect(object["trigger"] as? String == "merged")
    }

    @Test func editAcceptsNotesThatClearTheTriggerOrKeepAnotherLink() throws {
        let cli = CLIHarness()
        let other = "https://gitlab.com/acme/prober/-/merge_requests/9"
        let id = try #require(cli.run("add", "rebase", "--notes", "see \(mr)", "--when", "merged", "--json").jsonObject()["id"] as? String)
        #expect(cli.run("edit", id, "--notes", "now \(other)").code == 0)
        let cleared = try cli.run("edit", id, "--notes", "no link", "--when", "", "--json").jsonObject()
        #expect(cleared["trigger"] is NSNull)
        #expect((cleared["links"] as? [[String: Any]])?.isEmpty == true)
    }

    @Test func editNotesKeepsAnExplicitLinkTheOldNotesAlsoHad() throws {
        let cli = CLIHarness()
        let id = try #require(cli.run("add", "rebase", "--notes", "see \(mr)", "--link", mr, "--when", "merged", "--json")
            .jsonObject()["id"] as? String)
        let edited = cli.run("edit", id, "--notes", "done", "--json")
        #expect(edited.code == 0, "\(edited.err)")
        let links = try edited.jsonObject()["links"] as? [[String: Any]]
        #expect(links?.compactMap { $0["url"] as? String } == [mr])
    }

    @Test func editRefusesAnUnsupportedTriggerWithoutTouchingTheTitle() throws {
        let cli = CLIHarness()
        let id = try #require(cli.run("add", "rebase", "--link", mr, "--at", "2026-10-02 10:00", "--json").jsonObject()["id"] as? String)
        let refused = cli.run("edit", id, "--title", "X", "--when", "jira:done")
        #expect(refused.code == 2)
        #expect(refused.err.contains("jira:done"))
        #expect(try cli.run("show", id, "--json").jsonObject()["title"] as? String == "rebase")
    }
}
