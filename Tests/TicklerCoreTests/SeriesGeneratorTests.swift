import Foundation
import Testing
@testable import TicklerCore

struct SeriesGeneratorTests {
    private let calendar = Fixture.calendar
    private let workdays: Set<Int> = [2, 3, 4, 5, 6]

    private func dates(_ rule: SeriesRule, from anchor: String, after: String? = nil, through: String, until: Date? = nil) -> [Date] {
        SeriesGenerator.dates(
            SeriesPattern(rule: rule, anchor: Fixture.date(anchor), until: until),
            after: after.map(Fixture.date), through: Fixture.date(through), calendar: calendar
        )
    }

    @Test func weekdayFromThursday() {
        let got = dates(.weekdays(workdays), from: "2026-10-01 09:45", through: "2026-10-07 23:59")
        let want = ["2026-10-01 09:45", "2026-10-02 09:45", "2026-10-05 09:45", "2026-10-06 09:45", "2026-10-07 09:45"]
        #expect(got == want.map(Fixture.date))
    }

    @Test func weekdaysAnchorOffRuleStartsAtNextMatch() {
        let got = dates(.weekdays([2]), from: "2026-10-01 09:45", through: "2026-10-13 23:59")
        #expect(got == ["2026-10-05 09:45", "2026-10-12 09:45"].map(Fixture.date))
    }

    @Test func everyTwoWeeksOnAnchorWeekday() {
        let got = dates(.weeks(2), from: "2026-10-01 09:45", through: "2026-11-04 23:59")
        #expect(got == ["2026-10-01 09:45", "2026-10-15 09:45", "2026-10-29 09:45"].map(Fixture.date))
    }

    @Test func monthClampsWithoutDrift() {
        let got = dates(.monthly, from: "2027-01-31 09:00", through: "2027-04-30 23:59")
        #expect(got == ["2027-01-31 09:00", "2027-02-28 09:00", "2027-03-31 09:00", "2027-04-30 09:00"].map(Fixture.date))
    }

    @Test func dailyKeepsLocalTimeAcrossDST() {
        let got = dates(.daily, from: "2026-10-24 09:45", through: "2026-10-26 23:59")
        #expect(got == ["2026-10-24 09:45", "2026-10-25 09:45", "2026-10-26 09:45"].map(Fixture.date))
    }

    @Test func untilIsInclusiveAndStops() throws {
        let until = try #require(SeriesBound.until(for: "1w", from: Fixture.date("2026-10-01 09:45"), calendar: calendar))
        let got = dates(.daily, from: "2026-10-01 09:45", through: "2026-10-31 23:59", until: until)
        #expect(got.count == 8)
        #expect(got.last == Fixture.date("2026-10-08 09:45"))
    }

    @Test func boundForms() {
        let first = Fixture.date("2026-10-01 09:45")
        #expect(SeriesBound.until(for: "3d", from: first, calendar: calendar) == Fixture.date("2026-10-04 23:59").addingTimeInterval(59))
        #expect(SeriesBound.until(for: "2mo", from: first, calendar: calendar) == Fixture.date("2026-12-01 23:59").addingTimeInterval(59))
        #expect(SeriesBound.until(for: "0w", from: first, calendar: calendar) == nil)
        #expect(SeriesBound.until(for: "2y", from: first, calendar: calendar) == nil)
    }

    @Test(arguments: ["9223372036854775807w", "10000d", "4000000d", "99999mo"])
    func boundRefusesACountTooLarge(length: String) {
        #expect(SeriesBound.until(for: length, from: Fixture.date("2026-10-01 09:45"), calendar: calendar) == nil)
    }

    @Test func boundTakesTheLargestCount() {
        #expect(SeriesBound.until(for: "9999d", from: Fixture.date("2026-10-01 09:45"), calendar: calendar) != nil)
    }

    @Test func afterExcludesAlreadyGenerated() {
        let got = dates(.weekdays(workdays), from: "2026-10-01 09:45", after: "2026-10-05 09:45", through: "2026-10-06 23:59")
        #expect(got == [Fixture.date("2026-10-06 09:45")])
    }

    @Test func horizonCoversTwoMonthlyOccurrences() {
        let horizon = SeriesGenerator.horizon(
            rule: .monthly,
            anchor: Fixture.date("2026-10-01 09:45"),
            now: Fixture.now,
            calendar: calendar
        )
        #expect(horizon >= Fixture.date("2026-12-01 09:45"))
    }

    @Test func horizonIsFiveWeeksForDaily() {
        let horizon = SeriesGenerator.horizon(rule: .daily, anchor: Fixture.date("2026-10-01 09:45"), now: Fixture.now, calendar: calendar)
        #expect(horizon == Fixture.now.addingTimeInterval(35 * 86400))
    }

    @Test(arguments: [SeriesRule.monthly, .weeks(52), .daily])
    func horizonReachesAFarAnchor(rule: SeriesRule) {
        let anchor = Fixture.date("2028-12-11 09:00")
        let horizon = SeriesGenerator.horizon(rule: rule, anchor: anchor, now: Fixture.now, calendar: calendar)
        let dates = SeriesGenerator.dates(SeriesPattern(rule: rule, anchor: anchor), after: nil, through: horizon, calendar: calendar)
        #expect(dates.first == anchor)
        #expect(dates.count == 2)
    }

    @Test func parseAndCanonicalRoundTrip() {
        #expect(SeriesRule.parse("weekday", workingDays: workdays)?.canonical == "mon,tue,wed,thu,fri")
        #expect(SeriesRule.parse("2w", workingDays: workdays) == .weeks(2))
        #expect(SeriesRule.parse("week", workingDays: workdays) == .weeks(1))
        #expect(SeriesRule.parse("thu,mon", workingDays: workdays)?.canonical == "mon,thu")
        #expect(SeriesRule.parse("day", workingDays: workdays)?.canonical == "day")
        #expect(SeriesRule.parse("month", workingDays: workdays)?.canonical == "month")
        #expect(SeriesRule(canonical: "mon,thu") == .weekdays([2, 5]))
        #expect(SeriesRule(canonical: "1w") == .weeks(1))
        for bad in ["0w", "53w", "fortnight", "", "mon,,thu"] {
            #expect(SeriesRule.parse(bad, workingDays: workdays) == nil)
        }
    }

    @Test func oldSeriesStaysFast() {
        let pattern = SeriesPattern(rule: .daily, anchor: Fixture.date("1950-01-02 09:45"))
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0 ..< 50 {
                _ = SeriesGenerator.dates(
                    pattern,
                    after: Fixture.date("2026-10-05 09:45"),
                    through: Fixture.date("2026-10-07 23:59"),
                    calendar: calendar
                )
                _ = SeriesGenerator.horizon(rule: .daily, anchor: pattern.anchor, now: Fixture.now, calendar: calendar)
            }
        }
        #expect(elapsed < .milliseconds(500))
        let got = SeriesGenerator.dates(
            pattern,
            after: Fixture.date("2026-10-05 09:45"),
            through: Fixture.date("2026-10-07 23:59"),
            calendar: calendar
        )
        #expect(got == ["2026-10-06 09:45", "2026-10-07 09:45"].map(Fixture.date))
    }

    @Test func monthlyAfterSkipKeepsClamping() {
        let pattern = SeriesPattern(rule: .monthly, anchor: Fixture.date("2020-01-31 09:00"))
        let got = SeriesGenerator.dates(
            pattern,
            after: Fixture.date("2027-01-31 09:00"),
            through: Fixture.date("2027-03-31 23:59"),
            calendar: calendar
        )
        #expect(got == ["2027-02-28 09:00", "2027-03-31 09:00"].map(Fixture.date))
    }

    @Test func firstMatchesTheRule() {
        let pattern = SeriesPattern(rule: .weekdays([2, 5]), anchor: Fixture.date("2026-10-06 09:45"))
        #expect(SeriesGenerator.first(pattern, calendar: calendar) == Fixture.date("2026-10-08 09:45"))
    }
}
