import SwiftUI
import TicklerCore

struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let count = model.todayCount
        let overdue = model.overdueCount
        let failed = model.loadError != nil
        HStack(spacing: 3) {
            Image(overdue > 0 || failed ? "MenuBarIconAlert" : "MenuBarIcon")
            if failed {
                Image(systemName: "exclamationmark.triangle.fill")
            } else if count > 0 {
                Text("\(count)").monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(failed ? Text("Tickler, database error") : Text("Tickler, \(count) due today, \(overdue) overdue"))
        .onAppear {
            model.registerMainWindowOpener(openWindow)
        }
    }
}

/// The popover under the menu bar icon: the next reminder with its actions, then the day at a glance.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @State private var showLater = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            updateItem
            suggestionsItem
            if let next = model.nextReminder {
                NextCard(reminder: next)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.visibleGroupsForPopover) { group in
                        section(group)
                    }
                    if let error = model.loadError {
                        DatabaseErrorView(error: error)
                    } else if model.open.isEmpty {
                        Text("Nothing planned. Claude will add reminders here.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(16)
                    }
                }
                .padding(.bottom, 6)
            }
            .frame(maxHeight: 420)
            Divider()
            footer
        }
        .frame(width: 380)
        .overlay(alignment: .bottom) { ToastOverlay(toast: model.toast) }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Reminders").font(.system(size: 15, weight: .semibold))
                Text(summary).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { model.showMainWindow(); model.showQuickAdd = true } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless)
                .help("New Reminder")
                .accessibilityLabel("New Reminder")
            Button { model.showMainWindow() } label: { Image(systemName: "sidebar.left") }
                .buttonStyle(.borderless)
                .help("Open Window")
                .accessibilityLabel("Open Window")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var updateItem: some View {
        if let update = model.updates.available {
            let homebrew = model.updates.channel == .homebrew
            Button { model.updates.install() } label: {
                Label(
                    model.updates.installing
                        ? String(localized: "Updating...")
                        : homebrew
                        ? String(localized: "Update to \(update.latest.description)")
                        : String(localized: "Download \(update.latest.description)"),
                    systemImage: "arrow.down.circle"
                )
                .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .disabled(model.updates.installing)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private var suggestionsItem: some View {
        let count = model.suggestions.plan.suggestions.count
        if count > 0 {
            Button {
                model.filter = .today
                model.search = ""
                model.showMainWindow()
            } label: {
                Label(String(localized: "\(count) suggestions"), systemImage: "lightbulb")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private var summary: String {
        let today = model.todayCount
        let overdue = model.overdueCount
        if today == 0 {
            return String(localized: "Nothing due today")
        }
        if overdue == 0 {
            return String(localized: "\(today) today")
        }
        return String(localized: "\(today) today, \(overdue) overdue")
    }

    @ViewBuilder
    private func section(_ group: ReminderGroup) -> some View {
        if group.bucket == .later, !showLater {
            Button { showLater = true } label: {
                HStack {
                    Text("Later")
                    Spacer()
                    Text("\(group.reminders.count)").monospacedDigit()
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
        } else {
            Text(Format.title(for: group.bucket))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(group.bucket == .overdue ? Theme.overdue : .secondary)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 2)
            ForEach(group.reminders) { reminder in
                CompactRow(reminder: reminder)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("Open Window") { model.showMainWindow() }
                .buttonStyle(.borderless)
                .keyboardShortcut("o")
            Spacer()
            CalendarStatusLabel()
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

extension AppModel {
    /// The popover always shows overdue, today, tomorrow and later, whatever the window's filter is.
    var visibleGroupsForPopover: [ReminderGroup] {
        let nextId = nextReminder?.id
        let grouped = Dictionary(grouping: open.filter { $0.id != nextId }) { DueBucket.of($0, now: now) }
        return DueBucket.allCases.compactMap { bucket in grouped[bucket].map { ReminderGroup(bucket: bucket, reminders: $0) } }
    }
}

private struct NextCard: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Next, \(Format.relative(reminder.dueAt, now: model.now))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Spacer()
                Text(Format.time(reminder.dueAt)).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(reminder.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                let detail = [reminder.project, linkSummary].compactMap(\.self).joined(separator: " · ")
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                if reminder.canResume {
                    Button { model.resume(reminder) } label: {
                        Label("Resume", systemImage: "terminal").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                SnoozeMenu(reminderId: reminder.id)
                Button("Done") { model.markDone(reminder.id) }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture { model.reveal(reminder.id) }
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.reveal(reminder.id) }
    }

    private var linkSummary: String? {
        let count = model.links(of: reminder).count
        return count == 0 ? nil : String(localized: "\(count) links")
    }
}

private struct CompactRow: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder
    @State private var hovering = false

    var body: some View {
        let bucket = DueBucket.of(reminder, now: model.now)
        HStack(spacing: 10) {
            AutoRunMark(reminder: reminder, fallback: Theme.dot(for: bucket, soon: reminder.isSoon(now: model.now)))
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.title).font(.system(size: 13)).lineLimit(1)
                Text(subtitle(bucket))
                    .font(.system(size: 11))
                    .foregroundStyle(bucket == .overdue ? Theme.overdue : .secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if hovering {
                HStack(spacing: 2) {
                    if reminder.canResume {
                        iconButton("terminal", help: "Resume Session") { model.resume(reminder) }
                    }
                    iconButton("clock", help: "Snooze 1 hour") { model.snooze(reminder.id, preset: .oneHour) }
                    iconButton("checkmark", help: "Mark Done") { model.markDone(reminder.id) }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(hovering ? Color.primary.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.reveal(reminder.id) }
        .focusable()
        .onKeyPress(.return) {
            model.reveal(reminder.id)
            return .handled
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.reveal(reminder.id) }
        .accessibilityActions {
            if reminder.canResume {
                Button("Resume Session") { model.resume(reminder) }
            }
            Button("Snooze 1 hour") { model.snooze(reminder.id, preset: .oneHour) }
            Button("Mark Done") { model.markDone(reminder.id) }
        }
        .padding(.horizontal, 6)
    }

    private func subtitle(_ bucket: DueBucket) -> String {
        let when = bucket == .overdue || bucket == .today ? Format.time(reminder.dueAt) : Format.dueLabel(reminder.dueAt, now: model.now)
        let relative = bucket == .overdue ? Format.relative(reminder.dueAt, now: model.now) : reminder.project
        return [when, relative, model.autoRunSummary(for: reminder)].compactMap(\.self).joined(separator: " · ")
    }

    private func iconButton(_ symbol: String, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
        .help(help)
        .accessibilityLabel(help)
    }
}

struct SnoozeMenu: View {
    @Environment(AppModel.self) private var model
    let reminderId: String
    /// "Pick a date…" at the bottom, where the caller can show a date field.
    var onPickDate: (() -> Void)?

    var body: some View {
        Menu {
            ForEach(SnoozePreset.available(now: model.now), id: \.self) { preset in
                Button {
                    model.snooze(reminderId, preset: preset)
                } label: {
                    Text(preset.title) + Text(verbatim: "  ") +
                        Text(preset.date(from: model.now).map { Format.dueLabel($0, now: model.now) } ?? "")
                }
            }
            if let onPickDate {
                Divider()
                Button("Pick a Date…", action: onPickDate)
            }
        } label: {
            Label("Snooze", systemImage: "clock")
        }
        .menuStyle(.borderlessButton)
        .help("Snooze")
        .accessibilityLabel("Snooze")
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.12)))
    }
}

extension SnoozePreset {
    var title: LocalizedStringKey {
        switch self {
        case .fifteenMinutes: "15 minutes"
        case .oneHour: "1 hour"
        case .thisAfternoon: "This afternoon"
        case .tomorrowMorning: "Tomorrow morning"
        case .nextMonday: "Monday"
        }
    }
}

struct CalendarStatusLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let (color, text) = describe(model.calendarSync.status)
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).lineLimit(2)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    private func describe(_ status: CalendarService.Status) -> (Color, String) {
        switch status {
        case .disabled: (.secondary, String(localized: "Calendar sync off"))
        case .needsAccess: (.orange, String(localized: "Calendar access needed"))
        case .synced: (.green, String(localized: "Calendar up to date"))
        case let .failed(message): (Theme.overdue, message)
        }
    }
}
