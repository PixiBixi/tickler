import SwiftUI
import TicklerCore

/// Under the date: how the reminder repeats, with Stop Repeating while the series is active.
struct DetailSeriesLine: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder

    var body: some View {
        if let id = reminder.seriesId, let series = model.series[id] {
            HStack(spacing: 10) {
                Label(Self.text(series), systemImage: "repeat")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if series.status == .active {
                    Button(String(localized: "Stop Repeating")) { model.stopSeries(series) }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                }
            }
        }
    }

    static func text(_ series: Series) -> String {
        guard series.status != .stopped else { return String(localized: "No longer repeats") }
        let rule = ruleText(series.parsedRule)
        guard let until = series.until else { return rule }
        let day = until.formatted(.dateTime.day().month(.abbreviated))
        return String(localized: "\(rule), until \(day)")
    }

    private static func ruleText(_ rule: SeriesRule?) -> String {
        switch rule {
        case .daily: String(localized: "Every day")
        case .weeks(1): String(localized: "Every week")
        case let .weeks(count): String(localized: "Every \(count) weeks")
        case .monthly: String(localized: "Every month")
        case let .weekdays(days) where days == [2, 3, 4, 5, 6]: String(localized: "Every weekday")
        case let .weekdays(days): String(localized: "Every \(weekdayList(days))")
        case nil: String(localized: "Repeats")
        }
    }

    /// Short weekday names in week order from Monday, in the app's language.
    private static func weekdayList(_ days: Set<Int>) -> String {
        let symbols = Calendar.current.shortWeekdaySymbols
        return [2, 3, 4, 5, 6, 7, 1].filter(days.contains).map { symbols[$0 - 1] }.formatted(.list(type: .and, width: .narrow))
    }
}
