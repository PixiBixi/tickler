import Foundation

/// How a series repeats. Weekday numbers follow `Calendar` (1 = Sunday).
public enum SeriesRule: Equatable, Sendable {
    case daily
    case weeks(Int)
    case monthly
    case weekdays(Set<Int>)

    private static let names: [(String, Int)] = [("mon", 2), ("tue", 3), ("wed", 4), ("thu", 5), ("fri", 6), ("sat", 7), ("sun", 1)]

    /// `day`, `weekday` (the working days, resolved now), `week`, `<n>w`, `month`, or weekday names like `mon,thu`.
    public static func parse(_ text: String, workingDays: Set<Int>) -> SeriesRule? {
        let value = text.trimmingCharacters(in: .whitespaces).lowercased()
        switch value {
        case "day": return .daily
        case "weekday": return workingDays.isEmpty ? nil : .weekdays(workingDays)
        case "week": return .weeks(1)
        case "month": return .monthly
        default: return SeriesRule(canonical: value)
        }
    }

    /// Reads the stored form; `parse` also accepts it.
    public init?(canonical: String) {
        if canonical == "day" {
            self = .daily
        } else if canonical == "month" {
            self = .monthly
        } else if canonical.hasSuffix("w"), let count = Int(canonical.dropLast()) {
            guard (1 ... 52).contains(count) else { return nil }
            self = .weeks(count)
        } else {
            let parts = canonical.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            let days = parts.compactMap { part in Self.names.first { $0.0 == part }?.1 }
            guard !parts.isEmpty, days.count == parts.count else { return nil }
            self = .weekdays(Set(days))
        }
    }

    public var canonical: String {
        switch self {
        case .daily: "day"
        case let .weeks(count): "\(count)w"
        case .monthly: "month"
        case let .weekdays(days): Self.names.filter { days.contains($0.1) }.map(\.0).joined(separator: ",")
        }
    }
}

/// The end of a `--for` bound: `<n>d`, `<n>w` or `<n>mo` after the first occurrence, to the end of that day.
public enum SeriesBound {
    /// The largest `<n>` a `--for` length takes.
    public static let maxCount = 9999

    public static func until(for text: String, from first: Date, calendar: Calendar) -> Date? {
        let value = text.trimmingCharacters(in: .whitespaces).lowercased()
        let step: (suffix: String, days: Int?)? = if value.hasSuffix("mo") {
            ("mo", nil)
        } else if value.hasSuffix("d") {
            ("d", 1)
        } else if value.hasSuffix("w") {
            ("w", 7)
        } else {
            nil
        }
        // Capped: an unbounded count overflowed the multiplication, or gave a date the database cannot hold.
        guard let step, let count = Int(value.dropLast(step.suffix.count)), (1 ... maxCount).contains(count) else { return nil }
        let added = calendar.date(byAdding: step.days == nil ? .month : .day, value: count * (step.days ?? 1), to: first)
        guard let end = added.map({ endOfDay($0, calendar: calendar) }), StorableDate.contains(end) else { return nil }
        return end
    }

    /// The last second of the day holding `date`.
    public static func endOfDay(_ date: Date, calendar: Calendar) -> Date {
        let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
        return next.addingTimeInterval(-1)
    }
}
