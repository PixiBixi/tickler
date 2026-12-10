import Foundation
import GRDB
import Testing
@testable import TicklerCore

struct SeriesStoreTests {
    @Test func migratesFromV8WithNoSeries() throws {
        let path = Fixture.temporaryDatabasePath()
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        let queue = try DatabaseQueue(path: path)
        try TicklerDatabase.migrator.migrate(queue, upTo: "v8-schedule-log-index")
        try queue.write { db in
            try db.execute(sql: """
            INSERT INTO reminder (id, title, notes, dueAt, originalDueAt, rescheduleCount, status, source, createdAt, updatedAt)
            VALUES ('abc234', 'old', '', '2026-10-02 08:00:00.000', '2026-10-02 08:00:00.000', 0, 'open', 'claude',
                    '2026-10-01 08:00:00.000', '2026-10-01 08:00:00.000')
            """)
        }
        try queue.close()
        let old = try Fixture.store(path: path).require("abc234")
        #expect(old.seriesId == nil)
        #expect(old.occurrenceAt == nil)
        #expect(old.detached == false)
        #expect(old.skipped == false)
    }

    @Test func seriesRoundTrips() throws {
        let store = try Fixture.store()
        let series = Series(
            id: "ser234", rule: "mon,thu", anchorAt: Fixture.date("2026-10-05 09:45"), until: nil, status: .active,
            title: "Revue IRM", notes: "", links: "[]", sessionId: nil, cwd: "/tmp/p", resumePrompt: "go", autoRun: "read",
            fresh: true, durationMinutes: 15, fixed: true, generatedThrough: nil, createdAt: Fixture.now, updatedAt: Fixture.now
        )
        try store.database.pool.write { db in try series.insert(db) }
        let read = try store.database.pool.read { db in try Series.fetchOne(db, key: "ser234") }
        #expect(read == series)
        #expect(read?.parsedRule == .weekdays([2, 5]))
    }

    @Test func rescheduleReopensSkipped() throws {
        let store = try Fixture.store()
        let added = try store.add(Fixture.draft("x", at: "2026-10-01 09:00"))
        try store.database.pool.write { db in
            try db.execute(
                sql: "UPDATE reminder SET status = 'done', skipped = 1, doneAt = ? WHERE id = ?",
                arguments: [Fixture.now, added.id]
            )
        }
        let reopened = try store.reschedule(added.id, to: Fixture.date("2026-10-02 09:00"))
        #expect(reopened.status == .open)
        #expect(reopened.skipped == false)
        #expect(reopened.doneAt == nil)
    }

    // MARK: Create and top up

    static let workdays: Set<Int> = [2, 3, 4, 5, 6]

    static func seriesDraft(
        _ rule: SeriesRule, from anchor: String, until: Date? = nil, fixed: Bool = true, autoRun: AutoRunMode? = nil
    ) -> SeriesDraft {
        var template = ReminderDraft(title: "Revue IRM", dueAt: Fixture.date(anchor), cwd: "/tmp/p", fixed: fixed)
        if let autoRun {
            template.autoRun = autoRun
            template.resumePrompt = "run the review"
            template.fresh = true
        }
        return SeriesDraft(rule: rule, anchorAt: Fixture.date(anchor), until: until, template: template)
    }

    static func occurrences(_ store: ReminderStore, _ seriesId: String) throws -> [Reminder] {
        try store.database.pool.read { db in
            try Reminder.filter(Column("seriesId") == seriesId).order(Column("occurrenceAt")).fetchAll(db)
        }
    }

    @Test func addSeriesCreatesHorizon() throws {
        let store = try Fixture.store()
        let (series, first) = try store.addSeries(Self.seriesDraft(.weekdays(Self.workdays), from: "2026-10-01 09:45"))
        let rows = try Self.occurrences(store, series.id)
        #expect(rows.count == 26)
        #expect(first.dueAt == Fixture.date("2026-10-01 09:45"))
        #expect(first.occurrenceAt == first.dueAt)
        #expect(rows.last?.occurrenceAt == Fixture.date("2026-11-05 09:45"))
        #expect(rows.allSatisfy { $0.seriesId == series.id && $0.status == .open && $0.title == "Revue IRM" })
        #expect(try store.series(series.id)?.generatedThrough == Fixture.date("2026-11-05 09:45"))
    }

    @Test func topUpTwiceInsertsOnce() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let before = try Self.occurrences(store, series.id).count
        #expect(try store.topUpSeries() == false)
        #expect(try store.topUpSeries() == false)
        #expect(try Self.occurrences(store, series.id).count == before)
    }

    @Test func topUpExtendsAsTimeMoves() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, _) = try Fixture.store(path: path).addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let later = try Fixture.store(path: path, now: Fixture.date("2026-10-08 10:45"))
        #expect(try later.topUpSeries())
        #expect(try Self.occurrences(later, series.id).last?.occurrenceAt == Fixture.date("2026-11-12 09:45"))
    }

    @Test func boundedSeriesEnds() throws {
        let store = try Fixture.store()
        let until = SeriesBound.endOfDay(Fixture.date("2026-10-08 00:00"), calendar: Fixture.calendar)
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45", until: until))
        #expect(try Self.occurrences(store, series.id).count == 7)
        #expect(try store.series(series.id)?.status == .ended)
    }

    @Test func topUpAfterThreeDaysSkipsAllButLatest() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, _) = try Fixture.store(path: path).addSeries(Self.seriesDraft(.daily, from: "2026-10-01 09:45"))
        let later = try Fixture.store(path: path, now: Fixture.date("2026-10-04 10:00"))
        try later.topUpSeries()
        let rows = try Self.occurrences(later, series.id)
        #expect(rows.prefix(3).allSatisfy { $0.status == .done && $0.skipped && $0.doneAt == Fixture.date("2026-10-04 10:00") })
        #expect(rows[3].status == .open && !rows[3].skipped)
        #expect(rows.dropFirst(4).allSatisfy { $0.status == .open })
    }

    @Test func runningAutoRunIsNotSkipped() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, first) = try Fixture.store(path: path)
            .addSeries(Self.seriesDraft(.daily, from: "2026-10-01 09:45", autoRun: .read))
        let later = try Fixture.store(path: path, now: Fixture.date("2026-10-02 10:00"))
        #expect(try later.startRun(first.id, at: Fixture.date("2026-10-01 09:45")) != nil)
        try later.topUpSeries()
        #expect(try Self.occurrences(later, series.id)[0].status == .open)
    }

    @Test func finishedRunIsSkipped() throws {
        let path = Fixture.temporaryDatabasePath()
        let store = try Fixture.store(path: path)
        let (series, first) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-01 09:45", autoRun: .read))
        let run = try #require(try store.startRun(first.id, at: Fixture.date("2026-10-01 09:45")))
        #expect(try store.finishRun(run.id, RunResult(
            state: .succeeded, verdict: .ok, headline: "ok", figures: [], nextStep: nil,
            output: "out", error: nil, sessionId: nil, denials: 0, costUsd: nil, durationMs: 1
        ), at: Fixture.date("2026-10-01 09:50")))
        let later = try Fixture.store(path: path, now: Fixture.date("2026-10-02 10:00"))
        try later.topUpSeries()
        #expect(try Self.occurrences(later, series.id)[0].skipped)
    }

    @Test func snoozedOlderWaitsForItsTime() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, first) = try Fixture.store(path: path).addSeries(Self.seriesDraft(.daily, from: "2026-10-01 09:45"))
        try Fixture.store(path: path).reschedule(first.id, to: Fixture.date("2026-10-02 14:00"))
        let morning = try Fixture.store(path: path, now: Fixture.date("2026-10-02 10:00"))
        try morning.topUpSeries()
        #expect(try Self.occurrences(morning, series.id)[0].status == .open)
        let afternoon = try Fixture.store(path: path, now: Fixture.date("2026-10-02 15:00"))
        try afternoon.topUpSeries()
        #expect(try Self.occurrences(afternoon, series.id)[0].skipped)
    }

    @Test func flexibleOccurrenceGetsNotBefore() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45", fixed: false))
        let row = try #require(try Self.occurrences(store, series.id).first)
        #expect(row.fixed == false)
        #expect(row.notBefore == row.occurrenceAt)
        #expect(row.dueAt == row.occurrenceAt)
    }

    @Test func seriesRefusesTriggerAndDeadline() throws {
        let store = try Fixture.store()
        var draft = Self.seriesDraft(.daily, from: "2026-10-02 09:45")
        draft.template.deadline = Fixture.date("2026-10-03 09:45")
        #expect(throws: StoreError.self) { try store.addSeries(draft) }
    }
}
