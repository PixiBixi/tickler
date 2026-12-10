import Foundation
import Testing
@testable import TicklerCLI
import TicklerCore

struct SeriesCLITests {
    private func series(_ object: [String: Any]) throws -> [String: Any] {
        try #require(object["series"] as? [String: Any])
    }

    @Test func addEveryWeekdayCreatesSeries() throws {
        let cli = CLIHarness()
        let object = try cli.run("add", "Revue IRM", "--at", "2026-10-02 09:45", "--every", "weekday", "--fixed", "--json").jsonObject()
        #expect(object["due"] as? String == "2026-10-02 09:45")
        #expect(try series(object)["rule"] as? String == "mon,tue,wed,thu,fri")
        #expect(try series(object)["until"] is NSNull)
        let all = try cli.run("list", "--due", "all", "--json").jsonArray()
        #expect(all.count == 25)
    }

    @Test func everyRefusesWhenAndDeadline() {
        let cli = CLIHarness()
        let when = cli.run(
            "add",
            "x",
            "--at",
            "2026-10-02 09:45",
            "--every",
            "day",
            "--when",
            "merged",
            "--link",
            "https://gitlab.com/a/b/-/merge_requests/1"
        )
        #expect(when.code != 0)
        #expect(when.err.contains("--every"))
        let deadline = cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--deadline", "2026-10-03")
        #expect(deadline.code != 0)
        #expect(deadline.err.contains("--every"))
    }

    @Test func everyNeedsAt() {
        let result = CLIHarness().run("add", "x", "--every", "day")
        #expect(result.code != 0)
        #expect(result.err.contains("--every needs --at"))
    }

    @Test func everyWithPromptForcesFresh() throws {
        let object = try CLIHarness().run(
            "add", "Revue IRM", "--at", "2026-10-02 09:45", "--every", "day", "--prompt", "run the review", "--cwd", "/tmp/p", "--json"
        ).jsonObject()
        #expect(object["fresh"] as? Bool == true)
        #expect(object["cwd"] as? String == "/tmp/p")
    }

    @Test func untilAndForAreExclusive() {
        let cli = CLIHarness()
        let both = cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--until", "2026-10-09", "--for", "2w")
        #expect(both.code != 0)
        let alone = cli.run("add", "x", "--at", "2026-10-02 09:45", "--for", "2w")
        #expect(alone.code != 0)
        #expect(alone.err.contains("--for needs --every"))
    }

    @Test func boundsLimitOccurrences() throws {
        let cli = CLIHarness()
        let until = try cli.run("add", "a", "--at", "2026-10-02 09:45", "--every", "day", "--until", "2026-10-04", "--json").jsonObject()
        #expect(try series(until)["until"] as? String == "2026-10-04 23:59")
        let forTwo = try cli.run("add", "b", "--at", "2026-10-02 09:45", "--every", "week", "--for", "2w", "--json").jsonObject()
        #expect(try series(forTwo)["status"] as? String == "ended")
        let titles = try cli.run("list", "--due", "all", "--json").jsonArray().compactMap { $0["title"] as? String }
        #expect(titles.filter { $0 == "a" }.count == 3)
        #expect(titles.filter { $0 == "b" }.count == 3)
    }

    @Test func farMonthlyStartIsAccepted() throws {
        let object = try CLIHarness().run("add", "x", "--at", "2028-12-11 09:00", "--every", "month", "--fixed", "--json").jsonObject()
        #expect(object["due"] as? String == "2028-12-11 09:00")
    }

    @Test func unknownRuleIsRefused() {
        let result = CLIHarness().run("add", "x", "--at", "2026-10-02 09:45", "--every", "fortnight")
        #expect(result.code != 0)
        #expect(result.err.contains("day, weekday, week"))
    }

    @Test func showPrintsSeriesLine() throws {
        let cli = CLIHarness()
        let id = try #require(
            try cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "mon,thu", "--until", "2026-12-31", "--json")
                .jsonObject()["id"] as? String
        )
        #expect(cli.run("show", id).out.contains("repeats: mon,thu until 2026-12-31"))
    }

    @Test func seriesListAndStop() throws {
        let cli = CLIHarness()
        let id = try #require(try cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--json").jsonObject()["id"] as? String)
        let listed = try cli.run("series", "list", "--json").jsonArray()
        #expect(listed.count == 1)
        #expect(listed.first?["next"] as? String == "2026-10-02 09:45")
        #expect(cli.run("series", "stop", id).code == 0)
        #expect(try cli.run("series", "list", "--json").jsonArray().isEmpty)
        #expect(try cli.run("list", "--due", "all", "--json").jsonArray().isEmpty)
    }

    @Test func editSeriesRenamesFuture() throws {
        let cli = CLIHarness()
        let id = try #require(try cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--json").jsonObject()["id"] as? String)
        #expect(cli.run("edit", id, "--series", "--title", "y").code == 0)
        let titles = try Set(cli.run("list", "--due", "all", "--json").jsonArray().compactMap { $0["title"] as? String })
        #expect(titles == ["y"])
    }

    @Test func editSeriesTakesTheSeriesId() throws {
        let cli = CLIHarness()
        _ = cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day")
        let seriesId = try #require(try cli.run("series", "list", "--json").jsonArray().first?["id"] as? String)
        #expect(cli.run("edit", seriesId, "--series", "--every", "mon,thu").code == 0)
        #expect(try cli.run("series", "list", "--json").jsonArray().first?["rule"] as? String == "mon,thu")
    }

    @Test func editSeriesAutoRunNeedsAPrompt() throws {
        let cli = CLIHarness()
        let id = try #require(try cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--json").jsonObject()["id"] as? String)
        let result = cli.run("edit", id, "--series", "--auto-run", "read")
        #expect(result.code != 0)
        #expect(result.err.contains("--auto-run: auto-run needs a resume prompt"))
        let rows = try cli.run("list", "--due", "all", "--json").jsonArray()
        #expect(rows.count == 35 && rows.allSatisfy { !($0["autoRun"] is String) })
    }

    @Test func shortenThenLengthenLeavesNoGap() throws {
        let cli = CLIHarness()
        let id = try #require(
            try cli.run("add", "x", "--at", "2026-10-02 09:00", "--every", "day", "--fixed", "--json").jsonObject()["id"] as? String
        )
        #expect(cli.run("edit", id, "--series", "--until", "2026-10-05").code == 0)
        #expect(cli.run("edit", id, "--series", "--until", "2026-10-10").code == 0)
        let dues = try cli.run("list", "--due", "all", "--json").jsonArray().compactMap { $0["due"] as? String }
        #expect(dues == (2 ... 10).map { String(format: "2026-10-%02d 09:00", $0) })
    }

    @Test func editSeriesNeedsASeries() throws {
        let cli = CLIHarness()
        let id = try #require(try cli.run("add", "x", "--at", "2026-10-02 09:45", "--json").jsonObject()["id"] as? String)
        let result = cli.run("edit", id, "--series", "--title", "y")
        #expect(result.code != 0)
        #expect(result.err.contains("does not repeat"))
    }

    @Test func anyCommandTopsUp() throws {
        var cli = CLIHarness()
        _ = cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--fixed")
        cli.clock = CLIHarness.now.addingTimeInterval(7 * 86400)
        let dues = try cli.run("list", "--due", "all", "--json").jsonArray().compactMap { $0["due"] as? String }
        #expect(dues.last == "2026-11-12 09:45")
    }

    @Test func skippedShowsInDone() throws {
        var cli = CLIHarness()
        _ = cli.run("add", "x", "--at", "2026-10-02 09:45", "--every", "day", "--fixed")
        cli.clock = try #require(StrictDate.parse("2026-10-04 10:00", calendar: CLIHarness.calendar))
        let done = try cli.run("list", "--status", "done", "--json").jsonArray()
        #expect(done.count == 2)
        #expect(done.allSatisfy { $0["skipped"] as? Bool == true })
    }

    @Test func forCountsFromTheFirstOccurrence() throws {
        let object = try CLIHarness().run(
            "add", "x", "--at", "2026-10-06 09:45", "--every", "mon,thu", "--for", "1w", "--json"
        ).jsonObject()
        #expect(object["due"] as? String == "2026-10-08 09:45")
        #expect(try series(object)["until"] as? String == "2026-10-15 23:59")
    }

    @Test func topUpFailureDoesNotBlockCommands() throws {
        let cli = CLIHarness()
        _ = cli.run("add", "plain", "--at", "2026-10-02 09:45")
        try cli.store().database.pool.write { db in
            try db.execute(sql: """
            CREATE TRIGGER boom BEFORE INSERT ON reminder WHEN NEW.title = 'boom' BEGIN SELECT RAISE(ABORT, 'boom'); END;
            INSERT INTO series (id, rule, anchorAt, status, title, notes, links, fresh, durationMinutes, fixed, createdAt, updatedAt)
            VALUES ('ser234', 'day', '2026-10-02 07:45:00.000', 'active', 'boom', '', '[]', 0, 15, 1,
                    '2026-10-01 08:00:00.000', '2026-10-01 08:00:00.000');
            """)
        }
        let result = cli.run("list", "--due", "all", "--json")
        #expect(result.code == 0)
        #expect(try result.jsonArray().count == 1)
        #expect(result.err.contains("repeating reminders"))
    }
}
