import Foundation

/// Fixed English 24 h dates in a calendar's time zone, for text that must not follow the user's locale: CLI output
/// (columns line up) and what Claude reads.
public enum EnglishDate {
    /// "09:30"
    public static let clock = "HH:mm"
    /// "Mon 5 Oct 09:30"
    public static let stamp = "EEE d MMM HH:mm"

    public static func string(_ date: Date, _ pattern: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
