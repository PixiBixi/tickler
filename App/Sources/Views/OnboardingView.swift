import EventKit
import SwiftUI
import TicklerCore

/// One screen of the setup assistant. The Jira one only exists while jira is among the enabled tools.
enum OnboardingStep: Hashable {
    case notifications, calendar, planning, terminal, tools, skill, jira

    var title: LocalizedStringKey {
        switch self {
        case .notifications: "Notifications"
        case .calendar: "Calendar"
        case .planning: "Planning"
        case .terminal: "Terminal"
        case .tools: "Live status tools"
        case .skill: "Claude Code skill"
        case .jira: "Jira token (optional)"
        }
    }
}

/// First launch: grant what Tickler needs, one screen per step, without scrolling. Every step can be skipped and
/// redone from Settings.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var position = 0
    @State private var prefixDraft: String?
    @State private var tools: [ExternalTool: String] = [:]
    @State private var checkedTools = false
    @State private var installing = false
    @State private var installOutput: String?
    @State private var confirmInstall = false
    @State private var jiraTokenSaved = false
    @State private var skillInstalled = false
    @State private var versions: [ExternalTool: String] = [:]
    @State private var hasHomebrew = false
    @State private var schedule = WorkSchedule.standard

    private var steps: [OnboardingStep] {
        let fixed: [OnboardingStep] = [.notifications, .calendar, .planning, .terminal, .tools, .skill]
        return model.preferences.enabledTools.contains(.jira) ? fixed + [.jira] : fixed
    }

    /// Nil on the closing summary, which comes after the last step.
    private var current: OnboardingStep? {
        position < steps.count ? steps[position] : nil
    }

    var body: some View {
        HStack(spacing: 0) {
            OnboardingRail(steps: steps, position: position, isDone: isDone, select: go)
            Divider()
            VStack(spacing: 0) {
                OnboardingProgressBar(fraction: Double(min(position, steps.count)) / Double(steps.count))
                page
                    .frame(maxWidth: current == .calendar ? 520 : 460, alignment: .leading)
                    .padding(.horizontal, 32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(position)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                footer
            }
            .clipped()
        }
        .frame(width: 780, height: 540)
        .background(Theme.listBackground)
        .task {
            refreshSkill()
            jiraTokenSaved = await JiraToken.loadState() == .saved
            await checkTools()
        }
        .confirmationDialog("Install with Homebrew?", isPresented: $confirmInstall, titleVisibility: .visible) {
            Button("Install") { install() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Tickler will run: brew \(ToolCheck.installArguments(for: toInstall).joined(separator: " "))")
        }
    }

    @ViewBuilder private var page: some View {
        if let current {
            VStack(alignment: .leading, spacing: 12) {
                Text("Step \(position + 1) of \(steps.count)").font(.system(size: 12)).foregroundStyle(.secondary)
                Text(current.title).font(.system(size: 24, weight: .bold))
                content(of: current).font(.system(size: 13))
            }
        } else {
            OnboardingSummary(rows: summaryRows)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if position > 0 {
                Button("Back") { go(to: position - 1) }.buttonStyle(SecondaryButtonStyle())
            }
            Spacer()
            if let current {
                if !isDone(current) {
                    Button("Skip for now") { go(to: position + 1) }.buttonStyle(SecondaryButtonStyle())
                }
                Button("Continue") { go(to: position + 1) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Done") {
                    model.preferences.onboardingDone = true
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
    }

    private func go(to target: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            position = max(0, min(target, steps.count))
        }
    }

    /// Whether the step's own action is done. A step with defaults only (planning, terminal) always is.
    private func isDone(_ step: OnboardingStep) -> Bool {
        switch step {
        case .notifications: model.notifications.authorized
        case .calendar: model.calendarSync.hasAccess && model.preferences.calendarId != nil
        case .planning, .terminal: true
        case .tools: checkedTools && toInstall.isEmpty
        case .skill: skillInstalled
        case .jira: jiraTokenSaved
        }
    }

    @ViewBuilder private func content(of step: OnboardingStep) -> some View {
        switch step {
        case .notifications: notificationsStep
        case .calendar: calendarStep
        case .planning: planningStep
        case .terminal: terminalStep
        case .tools: toolsStep
        case .skill: skillStep
        case .jira: jiraStep
        }
    }

    private var chosenCalendar: EKCalendar? {
        model.calendarSync.calendars.first { $0.calendarIdentifier == model.preferences.calendarId }
    }

    private var summaryRows: [OnboardingSummary.Row] {
        let preferences = model.preferences
        let calendar = chosenCalendar.map { "\($0.title) · \(AvailabilityText.name(preferences.calendarAvailability))" }
        let enabled = ExternalTool.allCases.filter { preferences.enabledTools.contains($0) }.map(\.rawValue)
        var rows: [OnboardingSummary.Row] = [
            .init(label: "Notifications", value: isDone(.notifications) ? String(localized: "Allowed") : nil),
            .init(label: "Calendar", value: calendar),
            .init(
                label: "Title prefix",
                value: preferences.calendarTitlePrefix.isEmpty ? nil : preferences.calendarTitlePrefix,
                optional: true
            ),
            .init(label: "Terminal", value: preferences.terminal.displayName),
            .init(label: "Live status tools", value: enabled.isEmpty ? nil : enabled.joined(separator: ", "), optional: true),
            .init(label: "Claude Code skill", value: skillInstalled ? String(localized: "Installed") : nil),
        ]
        if steps.contains(.jira) {
            rows.append(.init(label: "Jira token (optional)", value: jiraTokenSaved ? String(localized: "Saved") : nil, optional: true))
        }
        return rows
    }

    // MARK: Steps

    private var notificationsStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("A notification at the due time, with Resume, Snooze and Done on it.")
            if model.notifications.authorized {
                Text("Set the alert style to Persistent so reminders stay on screen until you act.").foregroundStyle(.secondary)
                Button("Open Notification Settings") { openSystemSettings("com.apple.Notifications-Settings.extension") }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                Button(model.notifications.status == .denied ? "Allow in System Settings" : "Allow Notifications") {
                    Task { await model.notifications.requestOrOpenSettings() }
                }
                .buttonStyle(PrimaryButtonStyle())
                if model.notifications.status == .denied {
                    Text("Notifications were turned off for Tickler: switch them on in System Settings, then come back.")
                        .foregroundStyle(.secondary)
                }
            }
            NotificationPreview(active: model.notifications.authorized)
        }
    }

    private var calendarStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Each reminder also appears as an event in a calendar you pick. Free leaves the time open to others, Busy blocks it.")
            if model.calendarSync.hasAccess {
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        CalendarPicker(title: "Calendar")
                        CalendarAvailabilityPicker()
                        HStack(spacing: 8) {
                            Text("Title prefix")
                            CalendarTitlePrefixField(onDraftChange: { prefixDraft = $0 })
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                        }
                        Text("Tip: create a \"Claude\" calendar in Google Calendar with default notifications set to none.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    CalendarEventPreview(
                        prefix: prefixDraft ?? model.preferences.calendarTitlePrefix,
                        busy: model.preferences.calendarAvailability == .busy,
                        calendar: chosenCalendar
                    )
                }
            } else {
                CalendarAccessButton()
                if model.calendarSync.isRefused {
                    Text("Access was refused, and macOS only asks once: switch Tickler on in Privacy & Security > Calendars.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var planningStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            SchedulingModeRow(schedule: $schedule)
            WorkingDaysRow(schedule: $schedule)
            WorkingHoursRow(schedule: $schedule)
            BusyCalendarsRow(schedule: $schedule, noAccessHint: "Allow calendar access in the Calendar step.")
        }
        .savesSchedule($schedule)
    }

    private var terminalStep: some View {
        @Bindable var preferences = model.preferences
        return VStack(alignment: .leading, spacing: 12) {
            Text("Resume reopens the Claude session of a reminder. New tabs open in:")
            Picker("Terminal", selection: $preferences.terminal) {
                ForEach(TerminalChoice.available(weztermPath: preferences.weztermPath), id: \.self) { choice in
                    Text(choice.displayName).tag(choice)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            OnboardingSampleCard {
                Text(verbatim: "$ claude --resume").font(.system(size: 12, design: .monospaced))
            }
        }
    }

    private var toolsStep: some View {
        let preferences = model.preferences
        return VStack(alignment: .leading, spacing: 8) {
            Text("Shows pipelines, approvals and ticket status next to reminders. Pick the tools you use.")
            if !checkedTools {
                ProgressView().controlSize(.small)
            } else {
                ForEach(ExternalTool.allCases, id: \.self) { tool in
                    Toggle(isOn: preferences.isEnabled(tool)) {
                        HStack(spacing: 8) {
                            Text(verbatim: tool.rawValue).font(.system(size: 13, design: .monospaced))
                            Text(tool.purpose).foregroundStyle(.secondary)
                            Spacer()
                            if let path = tools[tool] {
                                Label(
                                    versions[tool].map { "v\($0)" } ?? String(localized: "installed"),
                                    systemImage: "checkmark.circle.fill"
                                )
                                .foregroundStyle(.green)
                                .help(path)
                            } else {
                                Text("not installed").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                if !toInstall.isEmpty {
                    if hasHomebrew {
                        HStack {
                            Button(installing ? "Installing…" : "Install with Homebrew") { confirmInstall = true }
                                .buttonStyle(PrimaryButtonStyle())
                                .disabled(installing)
                            if installing {
                                ProgressView().controlSize(.small)
                            }
                        }
                    } else {
                        Text("Homebrew is not installed: install the missing tools yourself.").foregroundStyle(.secondary)
                    }
                }
                if let installOutput {
                    // One screen, no scroll: the end of the brew output is the part that says what happened.
                    Text(installOutput).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(3).truncationMode(.head).textSelection(.enabled)
                }
                if !preferences.enabledTools.isEmpty {
                    Text("Then log in once in a terminal:").foregroundStyle(.secondary)
                    Text(
                        verbatim: ExternalTool.allCases.filter { preferences.enabledTools.contains($0) }.map(\.loginCommand)
                            .joined(separator: "\n")
                    )
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }

    private var skillStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Teaches Claude Code when and how to create reminders, with the session, the links and the prompt to resume with.")
                .foregroundStyle(.secondary)
            SkillInstallRow(onChange: refreshSkill)
            OnboardingSampleCard {
                Text("remind me tomorrow at 9:30 to check the rollout")
                Text(verbatim: "$ tickler add \"Check the rollout\" --at \"tomorrow 9:30\"")
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
            }
            .opacity(skillInstalled ? 1 : 0.5)
        }
    }

    private var jiraStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("jira-cli keeps no token itself: save it here and Tickler hands it to jira. Skip if jira already works from the app.")
                .foregroundStyle(.secondary)
            JiraTokenRow(onChange: { jiraTokenSaved = JiraToken.isSet })
        }
    }

    // MARK: Helpers

    /// Enabled but not found: what the Homebrew button installs, nothing else.
    private var toInstall: [ExternalTool] {
        ExternalTool.allCases.filter { tools[$0] == nil && model.preferences.enabledTools.contains($0) }
    }

    private func refreshSkill() {
        skillInstalled = ClaudeSkill.state(in: ClaudeSkill.directory(environment: ProcessInfo.processInfo.environment)) == .upToDate
    }

    private func checkTools() async {
        // Disk lookups, kept off the main actor.
        let (found, foundVersions, brew) = await Task.detached {
            var found: [ExternalTool: String] = [:]
            var foundVersions: [ExternalTool: String] = [:]
            for tool in ExternalTool.allCases {
                if let path = ToolCheck.locate(tool) {
                    found[tool] = path
                    foundVersions[tool] = ToolCheck.version(of: path)
                }
            }
            return (found, foundVersions, ToolCheck.homebrew() != nil)
        }.value
        tools = found
        versions = foundVersions
        hasHomebrew = brew
        // First setup: start from what is already installed.
        if !checkedTools, !model.preferences.onboardingDone, UserDefaults.standard.object(forKey: "enabledTools") == nil {
            model.preferences.enabledTools = Set(found.keys)
        }
        checkedTools = true
    }

    private func install() {
        guard let brew = ToolCheck.homebrew() else { return }
        let targets = toInstall
        installing = true
        installOutput = nil
        Task {
            do {
                installOutput = try await ToolCheck.install(targets, brew: brew)
            } catch {
                installOutput = String(describing: error)
            }
            installing = false
            await checkTools()
        }
    }

    private func openSystemSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

extension ExternalTool {
    var purpose: String {
        switch self {
        case .glab: String(localized: "GitLab merge requests")
        case .jira: String(localized: "Jira issues")
        case .gh: String(localized: "GitHub pull requests")
        }
    }
}

extension TerminalChoice {
    var displayName: String {
        switch self {
        case .auto: String(localized: "Automatic (the first one running)")
        case .wezterm: "WezTerm"
        case .ghostty: "Ghostty"
        case .iterm: "iTerm2"
        }
    }
}
