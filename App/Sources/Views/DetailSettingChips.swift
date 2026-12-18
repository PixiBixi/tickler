import SwiftUI
import TicklerCore

/// The wrapping row under the title: when, how long, then the optional settings, filled when set and dashed when not.
struct DetailChipRow: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder
    @Binding var editingDate: Bool
    let dateText: String
    /// The unset settings stay behind one "+ more" chip until asked for.
    @State private var showUnset = false

    var body: some View {
        let open = reminder.status == .open
        let unset = open &&
            (!reminder.holdsItsTime || reminder.deadline == nil || (reminder.autoRunMode == nil && AutoRunChip.canOffer(reminder)))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 1) {
                WhenChip(reminder: reminder, editing: $editingDate, dateText: dateText, cell: true)
                DurationChip(reminder: reminder, cell: true)
                if model.preferences.calendarId != nil, open || reminder.availability != nil {
                    AvailabilityChip(reminder: reminder, cell: true)
                }
            }
            .background(Color.primary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            extras(open: open, unset: unset)
        }
    }

    /// What "+ Add" would offer: only the settings still unset.
    private var unsetNames: [String] {
        var names: [String] = []
        if !reminder.holdsItsTime {
            names.append(String(localized: "a fixed time"))
        }
        if reminder.deadline == nil {
            names.append(String(localized: "a deadline"))
        }
        if reminder.autoRunMode == nil, AutoRunChip.canOffer(reminder) {
            names.append(String(localized: "an auto-run"))
        }
        return names
    }

    private func extras(open: Bool, unset: Bool) -> some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            if reminder.holdsItsTime || (open && showUnset) {
                FixedTimeChip(reminder: reminder)
            }
            if reminder.deadline != nil || (open && showUnset) {
                DeadlineChip(reminder: reminder)
            }
            if reminder.autoRunMode != nil || (open && showUnset && AutoRunChip.canOffer(reminder)) {
                AutoRunChip(reminder: reminder)
            }
            if unset, !showUnset {
                Button { withAnimation(.easeOut(duration: 0.15)) { showUnset = true } } label: {
                    ChipLabel(style: .dashed) { Text("+ Add \(unsetNames.formatted(.list(type: .or)))") }
                }
                .buttonStyle(.plain)
            }
            if !reminder.claudeArguments.isEmpty {
                ClaudeArgsChip(flags: reminder.claudeArguments)
            }
            // Once or twice is the planner doing its job; from three it says the reminder keeps being pushed back.
            if reminder.rescheduleCount >= 3 {
                Text("rescheduled \(reminder.rescheduleCount)×")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.verdictWatch)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// Pinned: the planner never moves it. A pin that comes from the auto-run or a fired trigger cannot be cleared here.
struct FixedTimeChip: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder

    private var lockReason: LocalizedStringKey? {
        if reminder.autoRun != nil {
            return "Pinned by its auto-run"
        }
        if reminder.firedAt != nil {
            return "Pinned by its fired trigger"
        }
        return nil
    }

    var body: some View {
        if reminder.holdsItsTime {
            Button { model.setFixed(reminder.id, false) } label: {
                ChipLabel(style: .neutral) {
                    Label("Fixed time", systemImage: "pin.fill").labelStyle(.titleAndIcon)
                }
            }
            .buttonStyle(.plain)
            .disabled(lockReason != nil || reminder.status != .open)
            .help(lockReason ?? "Let the planner move it again")
        } else {
            Button { model.setFixed(reminder.id, true) } label: {
                ChipLabel(style: .dashed) { Text("+ fixed time") }
            }
            .buttonStyle(.plain)
            .help("Pin it: the planner never moves it")
            .accessibilityLabel(Text("Add a fixed time"))
        }
    }
}

/// Its calendar event shows Busy (red) or Free (green); "(default)" while it follows Settings.
struct AvailabilityChip: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder
    var cell = false

    var body: some View {
        let fallback = model.preferences.calendarAvailability
        Menu {
            Button { model.setAvailability(reminder.id, nil) } label: {
                choiceLabel(Text("Default (\(AvailabilityText.name(fallback)))"), selected: reminder.availability == nil)
            }
            ForEach(Reminder.Availability.allCases, id: \.self) { choice in
                Button { model.setAvailability(reminder.id, choice) } label: {
                    choiceLabel(Text(AvailabilityText.name(choice)), selected: reminder.availability == choice)
                }
            }
        } label: {
            // Always tinted: red blocks the time for others, green leaves it open, default or not.
            let shown = reminder.availability ?? fallback
            if cell {
                SummaryCell(caption: "Calendar", detail: reminder.availability == nil ? String(localized: "default") : "") {
                    HStack(spacing: 6) {
                        Circle().fill(shown == .busy ? Color.red : Color.green).frame(width: 7, height: 7)
                        Text(AvailabilityText.name(shown))
                    }
                }
            } else {
                ChipLabel(style: .tinted(shown == .busy ? .red : .green)) {
                    HStack(spacing: 6) {
                        Circle().fill(shown == .busy ? Color.red : Color.green).frame(width: 8, height: 8)
                        Text(
                            reminder.availability == nil
                                ? String(localized: "\(AvailabilityText.name(shown)) (default)")
                                : AvailabilityText.name(shown)
                        )
                    }
                }
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: !cell, vertical: true)
        .disabled(reminder.status != .open)
        .help("How its calendar event shows: Busy blocks the time for others")
        .accessibilityLabel(Text("Calendar availability"))
        .accessibilityValue(Text(AvailabilityText.name(reminder.availability ?? fallback)))
    }

    @ViewBuilder
    private func choiceLabel(_ text: Text, selected: Bool) -> some View {
        if selected {
            Label { text } icon: { Image(systemName: "checkmark") }
        } else {
            text
        }
    }
}

enum AvailabilityText {
    static func name(_ availability: Reminder.Availability) -> String {
        switch availability {
        case .free: String(localized: "Free")
        case .busy: String(localized: "Busy")
        }
    }
}

/// "Before Mon 18:00": a date picker and Clear in a popover.
struct DeadlineChip: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder
    @State private var editing = false

    var body: some View {
        Group {
            if let deadline = reminder.deadline {
                Button { editing = true } label: {
                    ChipLabel(style: reminder.isLate ? .tinted(Theme.overdue) : .neutral) {
                        Text("Before \(Format.dueLabel(deadline, now: model.now))")
                    }
                }
                .buttonStyle(.plain)
                .disabled(reminder.status != .open)
                .help(reminder.isLate ? Text("Late for its deadline") : Text("Change the deadline"))
            } else {
                Button {
                    model.setDeadline(reminder.id, reminder.dueAt)
                    editing = true
                } label: {
                    ChipLabel(style: .dashed) { Text("+ deadline") }
                }
                .buttonStyle(.plain)
                .help("Set a deadline")
                .accessibilityLabel(Text("Add a deadline"))
            }
        }
        .popover(isPresented: $editing, arrowEdge: .bottom) {
            if let deadline = reminder.deadline {
                ReschedulePopover(
                    current: deadline,
                    confirmTitle: "Save",
                    clearTitle: "Clear the deadline",
                    onClear: {
                        editing = false
                        model.setDeadline(reminder.id, nil)
                    },
                    onFinish: { date in
                        editing = false
                        if let date {
                            model.setDeadline(reminder.id, date)
                        }
                    }
                )
            }
        }
    }
}

/// Read only: the flags Tickler adds to the `claude` command it starts; `tickler edit --claude-arg` changes them.
struct ClaudeArgsChip: View {
    let flags: [String]

    var body: some View {
        ChipLabel(style: .neutral) {
            Label {
                Text(verbatim: flags.joined(separator: " "))
            } icon: {
                Image(systemName: "terminal")
            }
        }
        .help("Added to the claude command Tickler starts for it")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Claude flags"))
        .accessibilityValue(Text(verbatim: flags.joined(separator: " ")))
    }
}

/// "Runs on its own: read only": the toggle and its mode open in a popover, with the reason it cannot be turned on.
struct AutoRunChip: View {
    let reminder: Reminder
    @State private var editing = false

    /// The chip is offered when a resume could run: a session or a folder.
    static func canOffer(_ reminder: Reminder) -> Bool {
        reminder.sessionId != nil || reminder.cwd != nil
    }

    var body: some View {
        Button { editing = true } label: {
            if let mode = reminder.autoRunMode {
                ChipLabel(style: .tinted(Theme.accent)) {
                    let title: LocalizedStringKey = mode == .read ? "Runs on its own: read only" : "Runs on its own: can modify"
                    Label(title, systemImage: "bolt.fill")
                }
            } else {
                ChipLabel(style: .dashed) { Text("+ auto-run") }
            }
        }
        .buttonStyle(.plain)
        .disabled(reminder.status != .open)
        .help("Run the resume prompt in the background when due")
        .accessibilityLabel(reminder.autoRunMode == nil ? Text("Add auto-run") : Text("Auto-run"))
        .popover(isPresented: $editing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                ReminderAutoRunToggle(reminder: reminder)
                if reminder.autoRunMode == nil, (reminder.resumePrompt ?? "").isEmpty || (reminder.cwd ?? "").isEmpty {
                    Text("Needs a resume prompt and a session folder").font(.caption).foregroundStyle(.secondary)
                }
                if reminder.autoRunMode != nil {
                    Text("Pinned by its auto-run").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(width: 300)
        }
    }
}
