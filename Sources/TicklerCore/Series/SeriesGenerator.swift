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
    /// The 2nd occurrence counts only inside two years past the start, which keeps a far series bounded.
    public static let horizonDays = 35

    /// Occurrences after `after` (nil: from the anchor), up to `horizon`, never past the pattern's `until`.
    public static func dates(_ pattern: SeriesPattern, after: Date?, through horizon: Date, calendar: Calendar) -> [Date] {
        collect(pattern, after: after, through: horizon, count: nil, calendar: calendar)
    }

    /// The first occurrence: the first match at or after the anchor, within two years.
    public static func first(_ pattern: SeriesPattern, calendar: Calendar) -> Date? {
        let far = calendar.date(byAdding: .year, value: 2, to: pattern.anchor)!
        return collect(pattern, after: nil, through: far, count: 1, calendar: calendar).first
    }

    /// The search runs from the later of now and the anchor, so a series starting years ahead still gets its first occurrences.
    public static func horizon(rule: SeriesRule, anchor: Date, now: Date, calendar: Calendar) -> Date {
        let base = now.addingTimeInterval(TimeInterval(horizonDays) * 86400)
        let far = calendar.date(byAdding: .year, value: 2, to: max(now, anchor))!
        let upcoming = collect(SeriesPattern(rule: rule, anchor: anchor), after: now, through: far, count: 2, calendar: calendar)
        guard let last = upcoming.last else { return base }
        return max(base, last)
    }

    private static func collect(_ pattern: SeriesPattern, after: Date?, through horizon: Date, count: Int?, calendar: Calendar) -> [Date] {
        let (rule, anchor) = (pattern.rule, pattern.anchor)
        let limit = pattern.until.map { min($0, horizon) } ?? horizon
        var result: [Date] = []
        var index = after.map { startIndex(rule, anchor: anchor, after: $0, calendar: calendar) } ?? 0
        while count.map({ result.count < $0 }) ?? true,
              let candidate = occurrence(rule, anchor: anchor, index: index, calendar: calendar), candidate <= limit
        {
            if candidate >= anchor, after.map({ candidate > $0 }) ?? true, matches(rule, candidate, calendar: calendar) {
                result.append(candidate)
            }
            index += 1
        }
        return result
    }

    /// An index safely before the first candidate after `after`, so an old series does not walk from its anchor.
    private static func startIndex(_ rule: SeriesRule, anchor: Date, after: Date, calendar: Calendar) -> Int {
        guard after > anchor else { return 0 }
        let estimate = switch rule {
        case .daily, .weekdays: (calendar.dateComponents([.day], from: anchor, to: after).day ?? 0) - 2
        case let .weeks(count): (calendar.dateComponents([.day], from: anchor, to: after).day ?? 0) / (7 * count) - 1
        case .monthly: (calendar.dateComponents([.month], from: anchor, to: after).month ?? 0) - 1
        }
        return max(0, estimate)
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
