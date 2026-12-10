import Foundation

/// The rule, first occurrence and inclusive end of a series.
public struct SeriesPattern: Equatable, Sendable {
    public var rule: SeriesRule
    public var anchor: Date
    public var until: Date?

    public init(rule: SeriesRule, anchor: Date, until: Date? = nil) {
        self.rule = rule
        self.anchor = anchor
        self.until = until
    }
}

/// Occurrence dates of a series. Each date is computed from the anchor, never from the previous one,
/// so month-end clamping does not drift and the local time survives DST.
public enum SeriesGenerator {
    /// How far ahead occurrences exist: 35 days, or the 2nd occurrence after now when that is later.
    public static let horizonDays = 35

    /// Occurrences after `after` (nil: from the anchor), up to `horizon`, never past the pattern's `until`.
    public static func dates(_ pattern: SeriesPattern, after: Date?, through horizon: Date, calendar: Calendar) -> [Date] {
        let (rule, anchor) = (pattern.rule, pattern.anchor)
        let limit = pattern.until.map { min($0, horizon) } ?? horizon
        var result: [Date] = []
        var index = 0
        while let candidate = occurrence(rule, anchor: anchor, index: index, calendar: calendar), candidate <= limit {
            if candidate >= anchor, after.map({ candidate > $0 }) ?? true, matches(rule, candidate, calendar: calendar) {
                result.append(candidate)
            }
            index += 1
        }
        return result
    }

    public static func horizon(rule: SeriesRule, anchor: Date, now: Date, calendar: Calendar) -> Date {
        let base = now.addingTimeInterval(TimeInterval(horizonDays) * 86400)
        let far = calendar.date(byAdding: .year, value: 2, to: now)!
        let upcoming = dates(SeriesPattern(rule: rule, anchor: anchor), after: now, through: far, calendar: calendar).prefix(2)
        guard upcoming.count == 2, let second = upcoming.last else { return base }
        return max(base, second)
    }

    /// The index-th candidate: a day for weekday rules (filtered by `matches`), else the occurrence itself.
    private static func occurrence(_ rule: SeriesRule, anchor: Date, index: Int, calendar: Calendar) -> Date? {
        switch rule {
        case .daily, .weekdays: calendar.date(byAdding: .day, value: index, to: anchor)
        case let .weeks(count): calendar.date(byAdding: .day, value: index * count * 7, to: anchor)
        case .monthly: calendar.date(byAdding: .month, value: index, to: anchor)
        }
    }

    private static func matches(_ rule: SeriesRule, _ date: Date, calendar: Calendar) -> Bool {
        guard case let .weekdays(days) = rule else { return true }
        return days.contains(calendar.component(.weekday, from: date))
    }
}
