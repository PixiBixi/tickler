import SwiftUI
import TicklerCore

/// Settings in tabs, each as tall as its content.
struct SettingsView: View {
    enum Tab: String {
        case general, schedule, calendar, sessions, live, claude
    }

    @State private var tab = Self.initialTab

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(Tab.general)
            ScheduleSettings()
                .tabItem { Label("Schedule", systemImage: "clock") }
                .tag(Tab.schedule)
            CalendarSettings()
                .tabItem { Label("Calendar", systemImage: "calendar") }
                .tag(Tab.calendar)
            SessionSettings()
                .tabItem { Label("Sessions", systemImage: "terminal") }
                .tag(Tab.sessions)
            LiveStatusSettings()
                .tabItem { Label("Live Status", systemImage: "waveform.path.ecg") }
                .tag(Tab.live)
            ClaudeCodeSettings()
                .tabItem { Label("Claude Code", systemImage: "sparkle") }
                .tag(Tab.claude)
        }
        .frame(width: 560)
    }

    private static var initialTab: Tab {
        #if DEBUG
            ProcessInfo.processInfo.environment["TICKLER_SETTINGS"].flatMap(Tab.init(rawValue:)) ?? .general
        #else
            .general
        #endif
    }
}

/// One tab: a grouped form as tall as its content, so the window resizes per tab instead of scrolling.
struct SettingsTab<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollDisabled(true)
            // The grouped form leaves little room under the last section or footer.
            .padding(.bottom, 12)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = false
    @State private var languageChanged = false

    var body: some View {
        @Bindable var preferences = model.preferences
        SettingsTab {
            Section {
                Picker("Language", selection: Binding(
                    get: { preferences.language },
                    set: { preferences.language = $0; languageChanged = true }
                )) {
                    Text("System").tag(Preferences.Language.system)
                    Text(verbatim: "English").tag(Preferences.Language.en)
                    Text(verbatim: "Français").tag(Preferences.Language.fr)
                }
                if languageChanged {
                    HStack {
                        Text("Takes effect after a relaunch.").font(.caption).foregroundStyle(.secondary)
                        Button("Relaunch Now", action: relaunch).buttonStyle(SecondaryButtonStyle())
                    }
                }
                LabeledContent("Appearance") {
                    HStack(spacing: 6) {
                        appearanceTile("System", systemImage: "circle.lefthalf.filled", .system)
                        appearanceTile("Light", systemImage: "sun.max", .light)
                        appearanceTile("Dark", systemImage: "moon", .dark)
                    }
                    .frame(maxWidth: 300)
                }
                Toggle("Open at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { preferences.launchAtLogin = $0; launchAtLogin = preferences.launchAtLogin }
                ))
            }
            Section("New Reminder") {
                Toggle("New reminder from anywhere", isOn: $preferences.globalShortcut)
                if preferences.globalShortcut {
                    LabeledContent("Shortcut") { ShortcutRecorder(preferences: preferences) }
                }
                Toggle("Notify when a reminder is added from outside the app", isOn: $preferences.announceNewReminders)
            }
            Section("Notch") {
                Toggle("Show the next reminder near the notch", isOn: $preferences.islandEnabled)
                if preferences.islandEnabled {
                    LabeledContent("Show it before the reminder") {
                        HStack(spacing: 6) {
                            TextField("", value: $preferences.islandLeadMinutes, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 52)
                            Text("min").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            UpdateSettingsSection(preferences: preferences)
            Section {
                LabeledContent {
                    Button("Open Assistant…") {
                        model.showOnboarding = true
                        model.showMainWindow()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                } label: {
                    Text("Setup assistant")
                    Text("Permissions, terminal and live status tools, as on first launch.")
                }
                LabeledContent("Version") { Text(verbatim: Tickler.version).textSelection(.enabled) }
            }
        }
        .onAppear { launchAtLogin = preferences.launchAtLogin }
    }

    private func appearanceTile(_ title: LocalizedStringKey, systemImage: String, _ value: Preferences.Appearance) -> some View {
        ChoiceTile(selected: model.preferences.appearance == value, action: { model.preferences.appearance = value }, label: {
            Label(title, systemImage: systemImage)
        })
    }

    private func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // #90: quitting can take seconds while background runs stop; open only once this process is gone,
        // or `open` would just bring the quitting app forward.
        process.arguments = [
            "-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; /usr/bin/open "$0""#,
            Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier),
        ]
        try? process.run()
        NSApp.terminate(nil)
    }
}

private struct UpdateSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Bindable var preferences: Preferences

    var body: some View {
        let updates = model.updates
        let homebrew = updates.channel == .homebrew
        Section("Updates") {
            Toggle("Check for updates", isOn: $preferences.checkForUpdates)
            LabeledContent {
                Toggle("Install updates automatically", isOn: $preferences.installUpdatesAutomatically)
                    .labelsHidden()
                    .disabled(!homebrew)
            } label: {
                Text("Install updates automatically")
                if !homebrew {
                    Text("Tickler was not installed with Homebrew")
                }
            }
            LabeledContent {
                Button("Check Now") { Task { await updates.checkNow() } }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(updates.checking)
            } label: {
                if let last = updates.lastChecked {
                    Text("Last checked \(last.formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("Never checked")
                }
            }
        }
    }
}

private struct CalendarSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SettingsTab {
            if model.calendarSync.hasAccess {
                Section {
                    CalendarPicker(title: "Copy reminders to")
                    CalendarStatusLabel()
                } footer: {
                    Text("In Google Calendar, set this calendar's default notifications to none to avoid double alerts.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    CalendarAvailabilityPicker()
                } header: {
                    Text("Events show as")
                } footer: {
                    Text("Events have no alert. A reminder can choose its own availability in its details.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    CalendarTitlePrefixField()
                } footer: {
                    Text("Added before the title of every event, to spot them at a glance. Leave empty for none.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Section {
                    CalendarAccessButton()
                    if model.calendarSync.isRefused {
                        Text("Access was refused, and macOS only asks once: switch Tickler on in Privacy & Security > Calendars.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    CalendarStatusLabel()
                } footer: {
                    Text("Tickler only writes to the calendar you pick.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear { model.calendarSync.loadCalendars() }
    }
}

/// The calendar reminders are copied to, or none; shared with the setup assistant.
struct CalendarPicker: View {
    @Environment(AppModel.self) private var model
    let title: LocalizedStringKey

    var body: some View {
        Picker(title, selection: Binding(
            get: { model.preferences.calendarId ?? "" },
            set: { value in
                model.preferences.calendarId = value.isEmpty ? nil : value
                model.requestReconcile()
            }
        )) {
            Text("None").tag("")
            ForEach(model.calendarSync.calendars, id: \.calendarIdentifier) { calendar in
                Text("\(calendar.title) (\(calendar.source.title))").tag(calendar.calendarIdentifier)
            }
        }
    }
}

/// Asks for calendar access, or opens System Settings once macOS no longer asks.
struct CalendarAccessButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button(model.calendarSync.isRefused ? "Allow in System Settings" : "Allow Calendar Access") {
            Task { await model.calendarSync.requestOrOpenSettings() }
        }
        .buttonStyle(PrimaryButtonStyle())
    }
}

/// Free (green) or Busy (red) for the events of reminders that do not choose their own. Changing it rewrites those events.
struct CalendarAvailabilityPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Reminder.Availability.allCases, id: \.self) { choice in
                ChoiceTile(selected: model.preferences.calendarAvailability == choice, action: {
                    model.preferences.calendarAvailability = choice
                    model.requestReconcile()
                }, label: {
                    HStack(spacing: 6) {
                        Circle().fill(choice == .busy ? Color.red : Color.green).frame(width: 8, height: 8)
                        Text(AvailabilityText.name(choice))
                    }
                })
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Events show as"))
    }
}

/// Applied when the field is submitted or loses focus, not per keystroke: each change rewrites every event.
struct CalendarTitlePrefixField: View {
    @Environment(AppModel.self) private var model
    /// Each keystroke, before anything is applied: for a live preview.
    var onDraftChange: (String) -> Void = { _ in }
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Title prefix", text: $draft, prompt: Text(verbatim: "[Tickler]"))
            .focused($focused)
            .onAppear { draft = model.preferences.calendarTitlePrefix }
            .onChange(of: draft) { _, text in onDraftChange(text) }
            .onSubmit(commit)
            .onChange(of: focused) { _, isFocused in
                if !isFocused { commit() }
            }
            .onDisappear(perform: commit)
    }

    private func commit() {
        let prefix = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard prefix != model.preferences.calendarTitlePrefix else { return }
        model.preferences.calendarTitlePrefix = prefix
        model.requestReconcile()
    }
}

private struct SessionSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        SettingsTab {
            Section {
                Picker("Terminal", selection: $preferences.terminal) {
                    // Only what is installed, plus the current choice so a removed app does not blank the picker.
                    ForEach(terminalChoices(current: preferences.terminal), id: \.self) { choice in
                        // The footer already says what Automatic does.
                        Text(choice == .auto ? String(localized: "Automatic") : choice.displayName).tag(choice)
                    }
                }
            } footer: {
                Text(
                    "Running sessions are found in any terminal; new tabs open in this one. Automatic uses the first one running."
                )
                .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Allow background runs", isOn: $preferences.allowBackgroundRuns)
            } footer: {
                Text("An auto-run reminder runs its prompt in Claude Code with no one at the keyboard. Off, it notifies when due.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            // Only WezTerm is driven through its binary; Ghostty and iTerm2 go through AppleScript.
            if preferences.terminal == .wezterm || preferences.terminal == .auto {
                Section {
                    TextField(
                        "WezTerm binary",
                        text: $preferences.weztermPath,
                        prompt: Text(WezTermDriver.resolveBinary()?.path ?? "/opt/homebrew/bin/wezterm")
                    )
                    .font(.system(.body, design: .monospaced))
                } footer: {
                    Text("Leave empty to use the one found automatically.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func terminalChoices(current: TerminalChoice) -> [TerminalChoice] {
        let available = TerminalChoice.available(weztermPath: model.preferences.weztermPath)
        return available.contains(current) ? available : available + [current]
    }
}

private struct LiveStatusSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SettingsTab {
            Section {
                ForEach(ExternalTool.allCases, id: \.self) { tool in
                    Toggle(isOn: model.preferences.isEnabled(tool)) {
                        ToolLabel(tool: tool)
                    }
                    .toggleStyle(.switch)
                }
            } footer: {
                Text("Tickler runs these command line tools with your own login to show the status of linked MRs, tickets and PRs.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if model.preferences.enabledTools.contains(.jira) {
                Section {
                    JiraTokenRow()
                }
            }
        }
    }
}

extension Preferences {
    /// The on/off switch of one live status tool.
    func isEnabled(_ tool: ExternalTool) -> Binding<Bool> {
        Binding(
            get: { self.enabledTools.contains(tool) },
            set: { enabled in
                if enabled {
                    self.enabledTools.insert(tool)
                } else {
                    self.enabledTools.remove(tool)
                }
            }
        )
    }
}

/// The service's logo, what it shows, and the command line tool it runs underneath.
private struct ToolLabel: View {
    let tool: ExternalTool

    private var kind: LinkKind {
        switch tool {
        case .glab: .gitlabMR
        case .jira: .jira
        case .gh: .githubPR
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Theme.logo(for: kind)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .foregroundStyle(Theme.tag(for: kind).color)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.purpose)
                Text(verbatim: tool.rawValue)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct ClaudeCodeSettings: View {
    var body: some View {
        SettingsTab {
            Section {
                SkillInstallRow(title: "Claude Code Skill")
                HookInstallRow(title: "Session Start Hook")
            } footer: {
                Text(
                    "The skill teaches Claude when to create a reminder; the hook lists the repository's reminders when a session starts."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}
