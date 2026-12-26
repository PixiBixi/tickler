import SwiftUI
import TicklerCore

/// New reminder (⌘N), as designed: big title, a "when" field that shows what it understood, quick picks,
/// and notes whose links show up as they are typed.
struct QuickAddSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var when = ""
    @State private var picked: SnoozePreset?
    @State private var notes = ""
    /// Nil until the user steps it: the default duration of the schedule applies.
    @State private var minutes: Int?
    @State private var fixed = false
    /// Nil follows the default from Settings.
    @State private var availability: Reminder.Availability?
    @FocusState private var focus: Field?

    private enum Field { case title, when, notes }

    var body: some View {
        let due = dueDate
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().padding(.horizontal, 22)
            VStack(alignment: .leading, spacing: 18) {
                whenSection(due)
                planningSection(due)
                notesSection
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            footer(due ?? flexibleStart)
        }
        .frame(width: 560)
        .background(Theme.listBackground)
        .onAppear { focus = .title }
        .onChange(of: model.demoTyping?.title) { _, value in title = value ?? title }
        .onChange(of: model.demoTyping?.when) { _, value in
            when = value ?? when
            if value != nil {
                focus = .when
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26, height: 26)
                    .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 7))
                Text("New Reminder").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("Esc to close").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
            TextField("Title", text: $title, prompt: Text("What needs doing?").foregroundStyle(.tertiary), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
                .lineLimit(1 ... 3)
                .focused($focus, equals: .title)
                .onSubmit { focus = .when }
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    private func whenSection(_ due: Date?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            label("When")
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 13))
                    .foregroundStyle(due == nil ? Color.secondary : Theme.accent)
                TextField("When", text: $when, prompt: Text("tomorrow 9:30, lundi 10h, in 2h").foregroundStyle(.tertiary))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focus, equals: .when)
                    .onChange(of: when) { _, typed in
                        if !typed.isEmpty {
                            picked = nil
                        }
                    }
                    .onSubmit { focus = .notes }
                if let due {
                    Text(Format.dueLabel(due, now: model.now))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 6))
                    Text(Format.relative(due, now: model.now)).font(.system(size: 12)).foregroundStyle(.secondary)
                } else if !when.isEmpty {
                    Text("Not understood yet").font(.system(size: 12)).foregroundStyle(Theme.overdue)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(due == nil ? Color.primary.opacity(0.12) : Theme.accent.opacity(0.7)))
            FlowLayout(spacing: 6) {
                ForEach(SnoozePreset.quickPicks(now: model.now), id: \.self) { preset in
                    PickChip(title: preset.chipTitle, selected: picked == preset) {
                        when = ""
                        picked = preset
                    }
                }
            }
        }
    }

    /// No time typed: the reminder is flexible from now and the planner picks the slot.
    private var flexibleStart: Date? {
        picked == nil && when.trimmingCharacters(in: .whitespaces).isEmpty ? model.now : nil
    }

    private func planningSection(_ due: Date?) -> some View {
        let defaultMinutes = model.currentSchedule().defaultDurationMinutes
        return VStack(alignment: .leading, spacing: 10) {
            label("Schedule")
            HStack(spacing: 16) {
                Stepper(value: Binding(get: { minutes ?? defaultMinutes }, set: { minutes = $0 }), in: 5 ... 480, step: 5) {
                    Text("\(minutes ?? defaultMinutes) min").font(.system(size: 13)).monospacedDigit()
                }
                Toggle("Fixed time", isOn: $fixed)
                    .font(.system(size: 13))
                    .disabled(due == nil)
                if model.preferences.calendarId != nil {
                    Toggle("Busy in the calendar", isOn: busyBinding)
                        .font(.system(size: 13))
                        .help("Busy blocks the time for others who see the calendar")
                }
                Spacer()
            }
            if due == nil, flexibleStart != nil {
                Text("Without a time, the reminder is placed in the next free slot.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    /// Matching the default stores nil, so the reminder keeps following Settings.
    private var busyBinding: Binding<Bool> {
        let fallback = model.preferences.calendarAvailability
        return Binding(
            get: { (availability ?? fallback) == .busy },
            set: { busy in
                let chosen: Reminder.Availability = busy ? .busy : .free
                availability = chosen == fallback ? nil : chosen
            }
        )
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("Notes")
            ZStack(alignment: .topLeading) {
                if notes.isEmpty {
                    Text("Context, command, links (MR, ticket, Slack thread)…")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $notes)
                    .font(.system(size: 13))
                    .lineSpacing(2)
                    .scrollContentBackground(.hidden)
                    .focused($focus, equals: .notes)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
            .frame(height: 120)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(focus == .notes ? 0.25 : 0.12)))
            let links = LinkExtractor.links(reminderId: "", notes: notes, explicit: [])
            if !links.isEmpty {
                HStack(spacing: 6) {
                    Text("Detected:").font(.system(size: 11)).foregroundStyle(.secondary)
                    ForEach(links, id: \.position) { link in
                        HStack(spacing: 5) {
                            LinkBadge(kind: link.kind)
                            Text(link.label).font(.system(size: 11, weight: .medium)).lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private func footer(_ due: Date?) -> some View {
        HStack(spacing: 8) {
            Text("⌘↩ to add").font(.system(size: 11)).foregroundStyle(.tertiary)
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Add") { add(due) }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(due == nil || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.03))
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: Helpers

    /// A quick pick wins until the user types a date again.
    private var dueDate: Date? {
        if let picked {
            return picked.date(from: model.now)
        }
        return DateParser.appLanguage.parse(when)
    }

    private func label(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
    }

    private func add(_ due: Date?) {
        guard let due else { return }
        let pinned = fixed && dueDate != nil
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.add(title: trimmed, notes: notes, dueAt: due, durationMinutes: minutes, fixed: pinned, availability: availability)
        dismiss()
    }
}

/// One quick pick of a date or a time, in the new reminder sheet and the reschedule panel.
struct PickChip: View {
    let title: LocalizedStringKey
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .frame(height: 26)
                .foregroundStyle(selected ? Theme.accent : Color.primary.opacity(0.85))
                .background(selected ? Theme.accent.opacity(0.16) : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? Theme.accent : Color.primary.opacity(0.18)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension DateParser {
    /// Reads an ambiguous date in the language the app is shown in.
    static var appLanguage: DateParser {
        DateParser(preferred: Format.locale.language.languageCode?.identifier ?? "en")
    }
}

extension SnoozePreset {
    /// The date chips still ahead of `now`.
    static func quickPicks(now: Date) -> [SnoozePreset] {
        [.oneHour, .thisAfternoon, .tomorrowMorning, .nextMonday].filter { $0.date(from: now) != nil }
    }

    /// Quick picks in the new reminder sheet: they name the time, unlike snooze ("1 hour").
    var chipTitle: LocalizedStringKey {
        switch self {
        case .fifteenMinutes: "In 15 min"
        case .oneHour: "In 1 hour"
        case .thisAfternoon: "This afternoon"
        case .tomorrowMorning: "Tomorrow 9:30"
        case .nextMonday: "Monday 9:30"
        }
    }
}
