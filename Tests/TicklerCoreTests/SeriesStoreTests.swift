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

    @Test func longGapAddsOneMissedOccurrenceNotOnePerDay() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, _) = try Fixture.store(path: path).addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let before = try Set(Self.occurrences(Fixture.store(path: path), series.id).map(\.id))
        // Reopened 200 days later: the generated dates stopped in early November.
        let later = try Fixture.store(path: path, now: Fixture.date("2027-04-20 10:45"))
        #expect(try later.topUpSeries())
        let added = try Self.occurrences(later, series.id).filter { !before.contains($0.id) }
        let past = added.filter { ($0.occurrenceAt ?? $0.dueAt) <= Fixture.date("2027-04-20 10:45") }
        #expect(past.map(\.occurrenceAt) == [Fixture.date("2027-04-20 09:45")])
        #expect(past.first?.status == .open)
        #expect(added.count == 1 + SeriesGenerator.horizonDays)
        #expect(try later.topUpSeries() == false)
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
        #expect(try Self.occurrences(afternoon, series.id)[0].status == .open)
        let nextDay = try Fixture.store(path: path, now: Fixture.date("2026-10-03 10:00"))
        try nextDay.topUpSeries()
        #expect(try Self.occurrences(nextDay, series.id)[0].skipped)
    }

    @Test func timeChangeKeepsTheWeekday() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.weeks(1), from: "2026-10-05 09:00"))
        try store.editSeries(series.id, SeriesChanges(anchorAt: Fixture.date("2026-10-01 10:30")))
        let open = try Self.occurrences(store, series.id).filter { $0.status == .open }
        #expect(open.first?.occurrenceAt == Fixture.date("2026-10-05 10:30"))
        #expect(open.allSatisfy { Fixture.calendar.component(.weekday, from: $0.dueAt) == 2 })
    }

    @Test func timeChangeKeepsTheDayOfMonth() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.monthly, from: "2026-10-15 09:00"))
        try store.editSeries(series.id, SeriesChanges(anchorAt: Fixture.date("2026-10-01 11:00")))
        let open = try Self.occurrences(store, series.id).filter { $0.status == .open }
        #expect(open.first?.occurrenceAt == Fixture.date("2026-10-15 11:00"))
    }

    @Test func timeChangeKeepsTheMonthEndCadence() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, _) = try Fixture.store(path: path, now: Fixture.date("2026-01-30 10:00"))
            .addSeries(Self.seriesDraft(.monthly, from: "2026-01-31 09:00"))
        let store = try Fixture.store(path: path, now: Fixture.date("2026-02-20 10:00"))
        try store.editSeries(series.id, SeriesChanges(anchorAt: Fixture.date("2026-02-20 11:00")))
        let future = try Self.occurrences(store, series.id).filter { $0.status == .open && $0.dueAt > Fixture.date("2026-02-20 10:00") }
        #expect(future.compactMap(\.occurrenceAt).prefix(2) == ["2026-02-28 11:00", "2026-03-31 11:00"].map(Fixture.date)[...])
        #expect(try store.series(series.id)?.anchorAt == Fixture.date("2026-01-31 11:00"))
        try Fixture.store(path: path, now: Fixture.date("2026-04-20 10:00")).topUpSeries()
        let april = try Self.occurrences(store, series.id).filter { $0.status == .open }.compactMap(\.occurrenceAt)
        #expect(april.contains(Fixture.date("2026-04-30 11:00")) && april.contains(Fixture.date("2026-05-31 11:00")))
    }

    @Test func flexibleOccurrenceGetsNotBefore() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45", fixed: false))
        let row = try #require(try Self.occurrences(store, series.id).first)
        #expect(row.fixed == false)
        #expect(row.notBefore == row.occurrenceAt)
        #expect(row.dueAt == row.occurrenceAt)
    }

    @Test(arguments: [SeriesRule.monthly, .weeks(26)])
    func farStartCreatesItsFirstOccurrence(rule: SeriesRule) throws {
        let store = try Fixture.store()
        let (series, first) = try store.addSeries(Self.seriesDraft(rule, from: "2028-12-11 09:00"))
        #expect(first.occurrenceAt == Fixture.date("2028-12-11 09:00"))
        #expect(try Self.occurrences(store, series.id).count == 2)
    }

    @Test func seriesRefusesTriggerAndDeadline() throws {
        let store = try Fixture.store()
        var draft = Self.seriesDraft(.daily, from: "2026-10-02 09:45")
        draft.template.deadline = Fixture.date("2026-10-03 09:45")
        #expect(throws: StoreError.self) { try store.addSeries(draft) }
    }

    // MARK: Edit and stop

    @Test func editOneOccurrenceDetaches() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let second = try Self.occurrences(store, series.id)[1]
        let edited = try store.edit(second.id, ReminderChanges(title: "Revue IRM (light)"))
        #expect(edited.detached)
        #expect(try store.series(series.id)?.title == "Revue IRM")
    }

    @Test func snoozeDetaches() throws {
        let store = try Fixture.store()
        let (series, first) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        #expect(try store.reschedule(first.id, to: Fixture.date("2026-10-02 11:00")).detached)
        #expect(try Self.occurrences(store, series.id)[1].detached == false)
    }

    @Test func seriesEditLeavesDetachedAndPast() throws {
        let store = try Fixture.store()
        let (series, first) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-01 09:45"))
        let sixth = try Self.occurrences(store, series.id)[5]
        try store.edit(sixth.id, ReminderChanges(title: "mine"))
        try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(title: "Revue IRM v2")))
        let rows = try Self.occurrences(store, series.id)
        #expect(try store.require(first.id).title == "Revue IRM")
        #expect(try store.require(sixth.id).title == "mine")
        #expect(rows.filter { $0.id != first.id && $0.id != sixth.id }.allSatisfy { $0.title == "Revue IRM v2" })
        #expect(try store.series(series.id)?.title == "Revue IRM v2")
    }

    @Test func ruleChangeRegenerates() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.weekdays(Self.workdays), from: "2026-10-02 09:45"))
        let tuesday = try #require(try Self.occurrences(store, series.id).first { $0.occurrenceAt == Fixture.date("2026-10-06 09:45") })
        try store.edit(tuesday.id, ReminderChanges(title: "kept"))
        try store.editSeries(series.id, SeriesChanges(rule: .weekdays([2, 5])))
        let open = try Self.occurrences(store, series.id).filter { $0.status == .open }
        let weekdays = Set(
            open.filter { !$0.detached }
                .compactMap { $0.occurrenceAt.map { Fixture.calendar.component(.weekday, from: $0) } }
        )
        #expect(weekdays == [2, 5])
        #expect(open.contains { $0.id == tuesday.id })
        #expect(try store.series(series.id)?.rule == "mon,thu")
    }

    @Test func timeChangeRegenerates() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        try store.editSeries(series.id, SeriesChanges(anchorAt: Fixture.date("2026-10-02 08:30")))
        let open = try Self.occurrences(store, series.id).filter { $0.status == .open }
        #expect(open.first?.occurrenceAt == Fixture.date("2026-10-02 08:30"))
        #expect(open.allSatisfy { Fixture.calendar.component(.hour, from: $0.dueAt) == 8 })
    }

    @Test func fixedChangeResetsPlacement() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45", fixed: false))
        let second = try Self.occurrences(store, series.id)[1]
        try store.database.pool.write { db in
            try db.execute(
                sql: "UPDATE reminder SET dueAt = ?, notifiedAt = ? WHERE id = ?",
                arguments: [Fixture.date("2026-10-03 11:45"), Fixture.now, second.id]
            )
        }
        try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(fixed: true)))
        let after = try store.require(second.id)
        #expect(after.dueAt == after.occurrenceAt)
        #expect(after.fixed && after.notBefore == nil && after.notifiedAt == nil)
    }

    @Test func shorterBoundDropsLaterOccurrences() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let until = SeriesBound.endOfDay(Fixture.date("2026-10-05 00:00"), calendar: Fixture.calendar)
        try store.editSeries(series.id, SeriesChanges(until: .some(until)))
        #expect(try Self.occurrences(store, series.id).filter { $0.status == .open }.count == 4)
        #expect(try store.series(series.id)?.status == .ended)
    }

    @Test func seriesAutoRunNeedsPromptAndFolder() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let before = try Self.occurrences(store, series.id)
        #expect(throws: StoreError.autoRunNeedsPrompt) {
            try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(autoRun: .some(.read))))
        }
        #expect(try store.series(series.id) == series)
        #expect(try Self.occurrences(store, series.id) == before)
        var draft = Self.seriesDraft(.daily, from: "2026-10-02 09:45")
        draft.template.cwd = nil
        let (noFolder, _) = try store.addSeries(draft)
        #expect(throws: StoreError.autoRunNeedsFolder) {
            try store.editSeries(noFolder.id, SeriesChanges(template: ReminderChanges(resumePrompt: "go", autoRun: .some(.read))))
        }
        #expect(throws: StoreError.self) {
            try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(durationMinutes: 0)))
        }
        try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(resumePrompt: "go", autoRun: .some(.read))))
        #expect(try Self.occurrences(store, series.id).allSatisfy { $0.autoRun == "read" })
    }

    @Test func seriesWithAutoRunStaysFixed() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45", autoRun: .read))
        #expect(throws: StoreError.self) {
            try store.editSeries(series.id, SeriesChanges(template: ReminderChanges(fixed: false)))
        }
        #expect(try store.series(series.id)?.fixed == true)
    }

    @Test func longerBoundRefillsAndKeepsOwnEdits() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let byDay = try Dictionary(uniqueKeysWithValues: Self.occurrences(store, series.id).prefix(12).map {
            (Fixture.calendar.component(.day, from: $0.dueAt), $0.id)
        })
        try store.markDone(#require(byDay[8]))
        try store.edit(#require(byDay[9]), ReminderChanges(title: "mine"))
        try store.delete(#require(byDay[10]))
        try store.editSeries(series.id, SeriesChanges(until: .some(Self.endOfDay("2026-10-05"))))
        try store.editSeries(series.id, SeriesChanges(until: .some(Self.endOfDay("2026-10-13"))))
        let live = try Self.occurrences(store, series.id).filter { $0.status != .deleted }
        let days = live.map { Fixture.calendar.component(.day, from: $0.dueAt) }
        #expect(days == [2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13])
        #expect(live.first { $0.id == byDay[8] }?.status == .done)
        #expect(live.first { $0.id == byDay[9] }?.title == "mine")
        #expect(try store.series(series.id)?.generatedThrough == Fixture.date("2026-10-13 09:45"))
    }

    @Test func topUpRepairsASeriesLengthenedBeforeTheFix() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        // The state the old bound edit left: rows past the short bound deleted, generatedThrough untouched, series ended.
        try store.database.pool.write { db in
            try db.execute(
                sql: "UPDATE reminder SET status = 'deleted' WHERE seriesId = ? AND occurrenceAt > ?",
                arguments: [series.id, Self.endOfDay("2026-10-05")]
            )
            try db.execute(
                sql: "UPDATE series SET until = ?, status = 'ended' WHERE id = ?",
                arguments: [Self.endOfDay("2026-10-13"), series.id]
            )
        }
        #expect(try store.topUpSeries())
        let open = try Self.occurrences(store, series.id).filter { $0.status == .open }
        #expect(open.map { Fixture.calendar.component(.day, from: $0.dueAt) } == Array(2 ... 13))
        #expect(try store.series(series.id)?.status == .ended)
        #expect(try !store.topUpSeries())
    }

    static func endOfDay(_ day: String) -> Date {
        SeriesBound.endOfDay(Fixture.date("\(day) 00:00"), calendar: Fixture.calendar)
    }

    @Test func stopKeepsHistory() throws {
        let path = Fixture.temporaryDatabasePath()
        let (series, first) = try Fixture.store(path: path).addSeries(Self.seriesDraft(.daily, from: "2026-10-01 09:45"))
        try Fixture.store(path: path).markDone(first.id)
        let later = try Fixture.store(path: path, now: Fixture.date("2026-10-05 10:00"))
        try later.stopSeries(later.seriesId(forReminderOrSeries: first.id))
        let rows = try Self.occurrences(later, series.id)
        #expect(try later.require(first.id).status == .done)
        #expect(!rows.contains { $0.status == .open && ($0.occurrenceAt ?? $0.dueAt) > Fixture.date("2026-10-05 10:00") })
        #expect(try later.series(series.id)?.status == .stopped)
        try later.topUpSeries()
        #expect(try Self.occurrences(later, series.id).count == rows.count)
    }

    @Test func seriesIdResolvesBothIds() throws {
        let store = try Fixture.store()
        let (series, first) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        #expect(try store.seriesId(forReminderOrSeries: series.id) == series.id)
        #expect(try store.seriesId(forReminderOrSeries: first.id) == series.id)
        let lone = try store.add(Fixture.draft("lone", at: "2026-10-02 09:00"))
        #expect(throws: StoreError.self) { try store.seriesId(forReminderOrSeries: lone.id) }
    }

    @Test func anchorIsTheFirstMatch() throws {
        let store = try Fixture.store()
        let (series, first) = try store.addSeries(Self.seriesDraft(.weekdays([2, 5]), from: "2026-10-06 09:45"))
        #expect(first.occurrenceAt == Fixture.date("2026-10-08 09:45"))
        #expect(series.anchorAt == Fixture.date("2026-10-08 09:45"))
    }

    @Test func timeChangeKeepsOneOccurrencePerDay() throws {
        let store = try Fixture.store()
        let (series, _) = try store.addSeries(Self.seriesDraft(.daily, from: "2026-10-02 09:45"))
        let third = try Self.occurrences(store, series.id)[2]
        try store.edit(third.id, ReminderChanges(title: "mine"))
        try store.editSeries(series.id, SeriesChanges(anchorAt: Fixture.date("2026-10-02 10:30")))
        let onThatDay = try Self.occurrences(store, series.id).filter {
            $0.status == .open && Fixture.calendar.isDate($0.dueAt, inSameDayAs: third.dueAt)
        }
        #expect(onThatDay.map(\.id) == [third.id])
    }
}
