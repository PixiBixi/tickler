import SwiftUI
import TicklerCore

struct ReminderListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let groups = model.visibleGroups
        // Suggestions are not reminders: neither the done view nor a search lists them.
        let suggested = model.filter == .done || !model.search.isEmpty ? SuggestionPlan() : model.suggestions.plan
        VStack(spacing: 0) {
            header
            DayStrip()
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            if model.filter == .today || model.filter == .week {
                DaySummaryLine()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }
            Divider()
            if groups.isEmpty, suggested.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "checkmark.seal", description: Text(emptyDetail))
                    .frame(maxHeight: .infinity)
            } else {
                List(selection: $model.selection) {
                    if !suggested.isEmpty {
                        SuggestionsSection(plan: suggested)
                    }
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.reminders) { reminder in
                                ReminderRow(reminder: reminder).tag(reminder.id)
                            }
                        } header: {
                            HStack {
                                Text(Format.title(for: group.bucket))
                                Spacer()
                                Text("\(group.reminders.count)").monospacedDigit()
                            }
                            .foregroundStyle(group.bucket == .overdue ? Theme.overdue : .secondary)
                        }
                    }
                }
                .listStyle(.inset)
                .contextMenu(forSelectionType: String.self) { ids in
                    if let id = ids.first {
                        Button("Mark Done") { model.markDone(id) }
                        Menu("Snooze") {
                            ForEach(SnoozePreset.available(now: model.now), id: \.self) { preset in
                                Button(preset.title) { model.snooze(id, preset: preset) }
                            }
                        }
                        Divider()
                        Button("Delete", role: .destructive) { model.delete(id) }
                    }
                }
            }
            Divider()
            ShortcutHints()
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Title, search and add sit in the column itself, level with the traffic lights.
    private var header: some View {
        @Bindable var model = model
        return HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
                TextField("Search", text: $model.search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 8)
            .frame(width: 160, height: 28)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
            Button { model.showQuickAdd = true } label: {
                Image(systemName: "plus").font(.system(size: 13, weight: .medium)).frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
            .help("New Reminder (⌘N)")
            .accessibilityLabel("New Reminder")
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    private var title: String {
        switch model.filter {
        case .today: String(localized: "Today")
        case .week: String(localized: "Next 7 Days")
        case .overdue: String(localized: "Overdue")
        case .all: String(localized: "All Reminders")
        case .done: String(localized: "Done")
        case let .day(day): day.formatted(Date.FormatStyle().weekday(.wide).day().month(.wide).locale(Format.locale))
        case let .project(name): name
        }
    }

    private var emptyTitle: LocalizedStringKey {
        model.search.isEmpty ? "Nothing here" : "No match"
    }

    private var emptyDetail: LocalizedStringKey {
        model.search.isEmpty ? "Enjoy it." : "Try other words."
    }
}

/// Seven days from today, moved a week at a time; a click filters the list on a day, a second click goes back to Today.
struct DayStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: model.stripWeek * 7, to: calendar.startOfDay(for: model.now))!
        // Grouped once for the seven tiles: the strip redraws every minute.
        let byDay = Dictionary(grouping: model.open + model.done) { calendar.startOfDay(for: $0.dueAt) }
        let overdue = model.overdueCount
        HStack(spacing: 4) {
            weekButton("chevron.left", step: -1, help: "Previous week")
            ForEach(0 ..< 7, id: \.self) { offset in
                let day = calendar.date(byAdding: .day, value: offset, to: start)!
                let items = byDay[calendar.startOfDay(for: day)] ?? []
                let late = items.count { $0.status == .open && $0.dueAt < model.now }
                let isToday = calendar.isDateInToday(day)
                DayTile(
                    day: day,
                    isToday: isToday,
                    // Today's tile carries every overdue reminder; its own are already among its items.
                    total: items.count { $0.status == .open } + (isToday ? overdue - late : 0),
                    finished: items.count { $0.status == .done },
                    hasOverdue: late > 0 || (isToday && overdue > 0),
                    isWeekend: calendar.isDateInWeekend(day),
                    isSelected: model.filter == .day(day)
                ) {
                    model.filter = model.filter == .day(day) ? .today : .day(day)
                }
            }
            weekButton("chevron.right", step: 1, help: "Next week")
        }
    }

    private func weekButton(_ symbol: String, step: Int, help: LocalizedStringKey) -> some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { model.stripWeek += step } } label: {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 18, height: 64)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct DayTile: View {
    let day: Date
    let isToday: Bool
    let total: Int
    let finished: Int
    let hasOverdue: Bool
    let isWeekend: Bool
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(isToday ? String(localized: "Today") : Format.weekdayShort(day))
                    .font(.system(size: 10, weight: isToday ? .semibold : .regular))
                    .foregroundStyle(isToday ? Theme.accent : .secondary)
                    .lineLimit(1)
                Text(Format.dayNumber(day))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Theme.accent : (isWeekend ? Color.secondary : Color.primary))
                    .frame(height: 28)
                dots
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(background, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(isSelected ? Theme.accent : .clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(Text("\(spokenDay), \(total) reminders"))
    }

    private var spokenDay: String {
        day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(Format.locale))
    }

    /// Up to five dots, then a total: the load of the day at a glance. Red when something is overdue.
    private var dots: some View {
        HStack(spacing: 3) {
            if total == 0 {
                Color.clear.frame(width: 5, height: 5)
            } else if total <= 5 {
                ForEach(0 ..< total, id: \.self) { index in
                    Circle().fill(index == 0 && hasOverdue ? Theme.overdue : Theme.accent.opacity(0.85)).frame(width: 5, height: 5)
                }
            } else {
                Circle().fill(hasOverdue ? Theme.overdue : Theme.accent.opacity(0.85)).frame(width: 5, height: 5)
                Text(verbatim: "\(total)").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .frame(height: 9)
    }

    private var background: Color {
        if isToday {
            return Theme.accent.opacity(isSelected || hovering ? 0.3 : 0.22)
        }
        if isSelected {
            return Theme.accent.opacity(0.12)
        }
        return Color.primary.opacity(hovering ? 0.08 : (isWeekend ? 0.025 : 0.045))
    }
}

struct ReminderRow: View {
    @Environment(AppModel.self) private var model
    /// Increased on the selected row: tinted text turned unreadable on the accent highlight.
    @Environment(\.backgroundProminence) private var prominence
    let reminder: Reminder

    var body: some View {
        let bucket = reminder.status == .done ? DueBucket.later : DueBucket.of(reminder, now: model.now)
        let soon = reminder.isSoon(now: model.now)
        let isNext = reminder.status == .open && model.nextReminder?.id == reminder.id
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            RowCheck(reminder: reminder, tint: tinted(bucket == .overdue ? Theme.overdue : (soon || isNext ? Theme.accent : .secondary)))
            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title)
                    .font(.system(size: 13, weight: isNext ? .semibold : .regular))
                    .lineLimit(2)
                    .strikethrough(reminder.status == .done, color: .secondary)
                ReminderRowMeta(reminder: reminder, isNext: isNext)
            }
            Spacer(minLength: 6)
            Text(timeLabel(bucket: bucket))
                .font(.system(size: 12, weight: isNext ? .semibold : .regular))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(tinted(bucket == .overdue ? Theme.overdue : (soon || isNext ? Theme.accent : .secondary)))
        }
        .padding(.vertical, 4)
    }

    /// Only the time when the day is already said by the group or the view; the full label otherwise.
    private func timeLabel(bucket: DueBucket) -> String {
        if bucket != .overdue, bucket == .today || model.filter.isSingleDay {
            return Format.time(reminder.dueAt)
        }
        return Format.dueLabel(reminder.dueAt, now: model.now)
    }

    private func tinted(_ color: Color) -> Color {
        prominence == .increased ? .primary.opacity(0.85) : color
    }
}

/// A ring that ticks off an open reminder; the auto-run marks take its place while they say something.
private struct RowCheck: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder
    let tint: Color

    private var showsAutoRun: Bool {
        model.autoRunner.isRunning(reminderId: reminder.id) || model.finishedRun(for: reminder) != nil
            || (reminder.status == .open && reminder.autoRunMode != nil)
    }

    var body: some View {
        Group {
            if showsAutoRun {
                AutoRunMark(reminder: reminder, fallback: tint)
            } else if reminder.status == .done {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(.secondary)
            } else {
                Button { model.markDone(reminder.id) } label: {
                    Circle().strokeBorder(tint, lineWidth: 1.5).frame(width: 15, height: 15).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Mark Done")
                .accessibilityLabel(Text("Mark Done"))
            }
        }
        .frame(width: 16, height: 16)
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3.5 }
    }
}

/// The line under a row's title: Next, the project, the first link, then the rarer marks.
private struct ReminderRowMeta: View {
    @Environment(AppModel.self) private var model
    @Environment(\.backgroundProminence) private var prominence
    let reminder: Reminder
    let isNext: Bool

    var body: some View {
        let links = model.links(of: reminder)
        HStack(spacing: 6) {
            if isNext {
                Text("Next")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 4))
            }
            if let project = reminder.project {
                RoundedRectangle(cornerRadius: 2).fill(model.projectColor(project)).frame(width: 7, height: 7)
                Text(project).foregroundStyle(.secondary)
            }
            if let link = links.first {
                RowLinkTag(link: link, plain: prominence == .increased)
                if links.count > 1 {
                    Text(verbatim: "+\(links.count - 1)").foregroundStyle(.secondary)
                }
            }
            if reminder.skipped {
                Text(String(localized: "Skipped")).foregroundStyle(.secondary)
            }
            if let summary = model.autoRunSummary(for: reminder) {
                Text(summary)
                    .foregroundStyle(
                        prominence == .increased ? .primary
                            .opacity(0.85) : (model.finishedRun(for: reminder)?.tint ?? Theme.accent)
                    )
                    .lineLimit(1)
            }
            if reminder.rescheduleCount > 0 {
                Image(systemName: "arrow.uturn.forward").foregroundStyle(.secondary)
                    .help(Text("Rescheduled \(reminder.rescheduleCount) times"))
            }
            ScheduleMarks(reminder: reminder)
        }
        .font(.system(size: 11))
        .lineLimit(1)
    }
}

/// A link as a small tinted tag: the ticket key, the MR or PR number, else the service name.
private struct RowLinkTag: View {
    let link: ReminderLink
    var plain = false

    var body: some View {
        let tag = Theme.tag(for: link.kind)
        Text(verbatim: Self.text(link, fallback: tag.text))
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(plain ? Color.primary.opacity(0.85) : tag.color)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(tag.color.opacity(plain ? 0.2 : 0.16), in: RoundedRectangle(cornerRadius: 4))
    }

    static func text(_ link: ReminderLink, fallback: String) -> String {
        switch link.kind {
        case .jira: link.label
        case .gitlabMR: "MR " + (link.label.split(separator: " ").last.map(String.init) ?? link.label)
        case .githubPR: "PR " + (link.label.split(separator: " ").last.map(String.init) ?? link.label)
        case .grafana, .slack, .other: fallback
        }
    }
}

/// The list's keyboard shortcuts, always in sight at the foot of the column.
private struct ShortcutHints: View {
    var body: some View {
        HStack(spacing: 14) {
            hint("↑↓", "navigate")
            hint("⌘↩", "done")
            hint("⌘R", "resume")
            hint("⌘N", "new")
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .frame(height: 32)
    }

    private func hint(_ keys: String, _ action: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: keys).fontWeight(.semibold).foregroundStyle(.primary.opacity(0.75))
            Text(action)
        }
    }
}
