import SwiftUI
import TicklerCore

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = false
    @State private var languageChanged = false

    var body: some View {
        @Bindable var preferences = model.preferences
        SettingsTab {
            SettingsGroup {
                NotificationTestRow()
                SettingsRow("Language") {
                    HStack(spacing: 6) {
                        languageTile(Text("System"), .system)
                        languageTile(Text(verbatim: "English"), .en)
                        languageTile(Text(verbatim: "Français"), .fr)
                    }
                }
                if languageChanged {
                    SettingsRow("Takes effect after a relaunch.") {
                        Button("Relaunch Now", action: relaunch).buttonStyle(SecondaryButtonStyle())
                    }
                }
                SettingsRow("Appearance") {
                    HStack(spacing: 6) {
                        appearanceTile("System", .system)
                        appearanceTile("Light", .light)
                        appearanceTile("Dark", .dark)
                    }
                }
                Toggle("Open at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { preferences.launchAtLogin = $0; launchAtLogin = preferences.launchAtLogin }
                ))
            }
            SettingsGroup("New Reminder") {
                Toggle("New reminder from anywhere", isOn: $preferences.globalShortcut)
                if preferences.globalShortcut {
                    SettingsRow("Shortcut") { ShortcutRecorder(preferences: preferences) }
                }
                Toggle("Notify when a reminder is added from outside the app", isOn: $preferences.announceNewReminders)
            }
            SettingsGroup("Notch") {
                Toggle("Show the next reminder near the notch", isOn: $preferences.islandEnabled)
                if preferences.islandEnabled {
                    SettingsRow("Show it before the reminder") {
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
        }
        .onAppear { launchAtLogin = preferences.launchAtLogin }
    }

    private func languageTile(_ title: Text, _ value: Preferences.Language) -> some View {
        ChoiceTile(selected: model.preferences.language == value, compact: true, action: {
            guard model.preferences.language != value else { return }
            model.preferences.language = value
            languageChanged = true
        }, label: { title })
    }

    private func appearanceTile(_ title: LocalizedStringKey, _ value: Preferences.Appearance) -> some View {
        ChoiceTile(selected: model.preferences.appearance == value, compact: true, action: {
            model.preferences.appearance = value
        }, label: { Text(title) })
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

/// Whether macOS lets Tickler notify, with a banner to check it for real.
private struct NotificationTestRow: View {
    @Environment(AppModel.self) private var model
    @State private var sent: Bool?

    var body: some View {
        let allowed = model.notifications.authorized
        SettingsRow(Text("Notifications"), hint: sent == true ? Text("Nothing showed up? Check the Focus mode.") : nil) {
            HStack(spacing: 10) {
                Label(status(allowed: allowed), systemImage: allowed ? "checkmark.seal.fill" : "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundStyle(allowed && sent != false ? Theme.verdictOk : Theme.verdictWatch)
                if allowed {
                    Button("Send Test") {
                        Task { sent = await model.notifications.sendTest() }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                } else {
                    Button(model.notifications.status == .notDetermined ? "Allow Notifications" : "Allow in System Settings") {
                        Task { await model.notifications.requestOrOpenSettings() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
    }

    private func status(allowed: Bool) -> LocalizedStringKey {
        guard allowed else { return "Off" }
        return switch sent {
        case .none: "Allowed"
        case .some(true): "Sent just now"
        case .some(false): "Could not send"
        }
    }
}

struct SessionSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        SettingsTab {
            SettingsGroup(
                "Terminal",
                footer: "Running sessions are found in any terminal; new tabs open in this one. Automatic uses the first one running."
            ) {
                SettingsRow("New tabs open in") {
                    HStack(spacing: 6) {
                        // Only what is installed, plus the current choice so a removed app stays visible.
                        ForEach(terminalChoices(current: preferences.terminal), id: \.self) { choice in
                            ChoiceTile(selected: preferences.terminal == choice, compact: true, action: {
                                preferences.terminal = choice
                            }, label: {
                                // The footer already says what Automatic does.
                                Text(choice == .auto ? String(localized: "Automatic") : choice.displayName)
                            })
                        }
                    }
                }
                // Only WezTerm is driven through its binary; Ghostty and iTerm2 go through AppleScript.
                if preferences.terminal == .wezterm || preferences.terminal == .auto {
                    SettingsRow("WezTerm binary", hint: "Leave empty to use the one found automatically.") {
                        TextField(
                            "WezTerm binary",
                            text: $preferences.weztermPath,
                            prompt: Text(WezTermDriver.resolveBinary()?.path ?? "/opt/homebrew/bin/wezterm")
                        )
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 250)
                    }
                }
            }
            SettingsGroup("Background runs") {
                SettingsRow(
                    "Allow background runs",
                    hint: "An auto-run reminder runs its prompt in Claude Code with no one at the keyboard. Off, it notifies when due."
                ) {
                    AccentSwitch(isOn: $preferences.allowBackgroundRuns) { Text("Allow background runs") }
                }
            }
        }
    }

    private func terminalChoices(current: TerminalChoice) -> [TerminalChoice] {
        let available = TerminalChoice.available(weztermPath: model.preferences.weztermPath)
        return available.contains(current) ? available : available + [current]
    }
}

struct LiveStatusSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(SettingsHealth.self) private var health

    var body: some View {
        @Bindable var preferences = model.preferences
        SettingsTab {
            SettingsGroup(
                "Tools",
                footer: "Tickler runs these command line tools with your own login to show the status of linked MRs, tickets and PRs."
            ) {
                ForEach(ExternalTool.allCases, id: \.self) { tool in
                    ToolRow(tool: tool).settingsRow()
                }
            }
            if model.preferences.enabledTools.contains(.jira) {
                SettingsGroup("Jira") {
                    JiraTokenRow(onChange: { Task { await health.refresh() } }).settingsRow()
                }
            }
            SettingsGroup("Reminders") {
                SettingsRow(
                    "Close a reminder when its links are finished",
                    hint: """
                    Merged or closed MRs and PRs, done Jira issues, only if seen open first. \
                    Not with a trigger, a prompt or a repeat.
                    """
                ) {
                    AccentSwitch(isOn: $preferences.autoCloseFinished) { Text("Close a reminder when its links are finished") }
                }
                SettingsRow(
                    "Suggest reminders for open work",
                    hint: "Your MRs, PRs, review requests and Jira issues in progress that no reminder follows yet."
                ) {
                    AccentSwitch(isOn: $preferences.showSuggestions) { Text("Suggest reminders for open work") }
                }
            }
        }
    }
}

/// One tool: its logo and install state, a login test, and its switch.
private struct ToolRow: View {
    @Environment(AppModel.self) private var model
    @Environment(SettingsHealth.self) private var health
    let tool: ExternalTool
    @State private var result: (ok: Bool, message: String)?
    @State private var testing = false

    private var kind: LinkKind {
        switch tool {
        case .glab: .gitlabMR
        case .jira: .jira
        case .gh: .githubPR
        }
    }

    var body: some View {
        let enabled = model.preferences.enabledTools.contains(tool)
        let installed = health.installed.contains(tool)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Theme.logo(for: kind)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(Theme.tag(for: kind).color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.purpose)
                    Text(verbatim: "\(tool.rawValue) · \(installState(installed: installed))")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(enabled && !installed ? AnyShapeStyle(Theme.verdictWatch) : AnyShapeStyle(.secondary))
                }
                Spacer()
                if enabled, installed {
                    Button("Test", action: test).buttonStyle(SecondaryButtonStyle()).disabled(testing)
                }
                AccentSwitch(isOn: model.preferences.isEnabled(tool)) { Text(tool.purpose) }
            }
            if enabled, let result {
                Text(verbatim: result.message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(result.ok ? Theme.verdictOk : Theme.verdictWatch)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
        }
    }

    private func installState(installed: Bool) -> String {
        guard installed else { return String(localized: "not installed") }
        return health.versions[tool].map { "v\($0)" } ?? String(localized: "installed")
    }

    private func test() {
        testing = true
        Task {
            switch await model.liveStatus.testLogin(tool) {
            case let .success(login): result = (true, String(localized: "Logged in as \(login)"))
            case let .failure(error): result = (false, String(describing: error))
            }
            testing = false
        }
    }
}

struct ClaudeCodeSettings: View {
    @Environment(SettingsHealth.self) private var health

    private static let note: LocalizedStringKey =
        "The skill teaches Claude when to create a reminder; the hook lists the repository's reminders when a session starts."

    var body: some View {
        SettingsTab {
            SettingsGroup(footer: Self.note) {
                SkillInstallRow(title: "Claude Code Skill", onChange: refresh).settingsRow()
                HookInstallRow(title: "Session Start Hook", onChange: refresh).settingsRow()
            }
        }
    }

    private func refresh() {
        Task { await health.refresh() }
    }
}

struct AboutSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        let updates = model.updates
        let homebrew = updates.channel == .homebrew
        SettingsTab {
            SettingsGroup("Updates") {
                if let update = updates.available {
                    SettingsRow(Text("Version \(update.latest.description) is available").foregroundStyle(Theme.verdictWatch)) {
                        Button(
                            updates.installing
                                ? String(localized: "Updating...")
                                : homebrew
                                ? String(localized: "Update to \(update.latest.description)")
                                : String(localized: "Download \(update.latest.description)")
                        ) { updates.install() }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(updates.installing)
                    }
                }
                Toggle("Check for updates", isOn: $preferences.checkForUpdates)
                SettingsRow(
                    Text("Install updates automatically"),
                    hint: homebrew ? nil : Text("Tickler was not installed with Homebrew")
                ) {
                    AccentSwitch(isOn: $preferences.installUpdatesAutomatically) { Text("Install updates automatically") }
                        .disabled(!homebrew)
                }
                SettingsRow(lastChecked(updates.lastChecked)) {
                    Button("Check Now") { Task { await updates.checkNow() } }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(updates.checking)
                }
            }
            SettingsGroup("Tickler") {
                SettingsRow("Setup assistant", hint: "Permissions, terminal and live status tools, as on first launch.") {
                    Button("Open Assistant…") {
                        model.showOnboarding = true
                        model.showMainWindow()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                SettingsRow("Version") {
                    Text(verbatim: Tickler.version).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
    }

    private func lastChecked(_ date: Date?) -> Text {
        if let date {
            Text("Last checked \(date.formatted(date: .abbreviated, time: .shortened))")
        } else {
            Text("Never checked")
        }
    }
}
