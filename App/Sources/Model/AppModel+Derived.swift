import Foundation
import SwiftUI
import TicklerCore

/// Derived state, split out of AppModel.swift to keep the class under the SwiftLint body length.
extension AppModel {
    var overdueCount: Int {
        open.count { $0.dueAt < now }
    }

    var todayCount: Int {
        open.count { $0.dueAt < startOfTomorrow }
    }

    var startOfTomorrow: Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
    }

    var nextReminder: Reminder? {
        open.first { $0.dueAt >= now && DueBucket.of($0, now: now, calendar: calendar) != .waiting }
    }

    var selectedReminder: Reminder? {
        guard let selection else { return nil }
        return (open + done).first { $0.id == selection }
    }

    var projects: [(name: String, count: Int)] {
        let names = Dictionary(grouping: open.compactMap(\.project), by: { $0 })
        return names.map { ($0.key, $0.value.count) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Sidebar badges count what is left to do; only the Done view counts finished reminders.
    func count(for filter: SidebarFilter) -> Int {
        let items = reminders(for: filter)
        return filter == .done ? items.count : items.count { $0.status == .open }
    }

    func reminders(for filter: SidebarFilter) -> [Reminder] {
        switch filter {
        // Today matches the day view of today: what was done today stays listed under Done.
        case .today: open.filter { $0.dueAt < startOfTomorrow } + done.filter { calendar.isDateInToday($0.dueAt) }
        case .week: open.filter { $0.dueAt < now.addingTimeInterval(7 * 86400) }
        case .overdue: open.filter { $0.dueAt < now }
        case .all: open
        case .done: done
        case let .day(day): (open + done).filter { calendar.isDate($0.dueAt, inSameDayAs: day) }
        case let .project(name): open.filter { $0.project == name }
        }
    }

    var visibleGroups: [ReminderGroup] {
        var items = reminders(for: filter)
        let query = search.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            items = items.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.notes.localizedCaseInsensitiveContains(query) }
        }
        if filter == .done {
            return items.isEmpty ? [] : [ReminderGroup(bucket: nil, reminders: items)]
        }
        // Day views, today included, also list what was done that day, after what is still open.
        let finished = items.filter { $0.status == .done }
        let grouped = Dictionary(grouping: items.filter { $0.status == .open }) { DueBucket.of($0, now: now, calendar: calendar) }
        let openGroups = DueBucket.allCases.compactMap { bucket in grouped[bucket].map { ReminderGroup(bucket: bucket, reminders: $0) } }
        return openGroups + (finished.isEmpty ? [] : [ReminderGroup(bucket: nil, reminders: finished)])
    }

    /// The palette position of each project, in name order. `reload` keeps it: a row asks for its color at every draw.
    static func projectColorIndex(of open: [Reminder]) -> [String: Int] {
        let names = Set(open.compactMap(\.project)).sorted()
        return Dictionary(uniqueKeysWithValues: zip(names, names.indices))
    }

    func projectColor(_ name: String) -> Color {
        Theme.project(at: projectColorIndex[name] ?? projectColorIndex.count)
    }

    func links(of reminder: Reminder) -> [ReminderLink] {
        links[reminder.id] ?? []
    }
}

extension SidebarFilter {
    /// A view of one day, where a row's time alone says when.
    var isSingleDay: Bool {
        switch self {
        case .today, .day: true
        default: false
        }
    }
}
