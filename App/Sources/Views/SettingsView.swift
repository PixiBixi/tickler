import SwiftUI
import TicklerCore

/// Settings as a sidebar and one page at a time, in a window of fixed size: a long page scrolls.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var section = Self.initialSection
    @State private var health = SettingsHealth()

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: $section)
            Divider().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(section.title).font(.system(size: 22, weight: .bold))
                    Text(section.subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 28)
                .padding(.top, 4)
                .padding(.bottom, 2)
                page
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.listBackground.ignoresSafeArea())
        }
        // 548 plus the title bar makes a 580 window. Only the backgrounds run under the title bar, so the
        // sidebar reaches the top edge and the window buttons sit on it.
        .frame(width: 820, height: 548)
        .background(SettingsWindowStyle())
        .toolbarBackground(.hidden, for: .windowToolbar)
        .modifier(WithoutWindowTitle())
        .environment(health)
        .task { await refresh() }
        .onChange(of: section) { Task { await refresh() } }
        // Coming back from System Settings or a terminal: a permission or an install may have changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refresh() }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch section {
        case .overview: SettingsOverview(selection: $section)
        case .general: GeneralSettings()
        case .schedule: ScheduleSettings()
        case .calendar: CalendarSettings()
        case .sessions: SessionSettings()
        case .live: LiveStatusSettings()
        case .claude: ClaudeCodeSettings()
        case .about: AboutSettings()
        }
    }

    private func refresh() async {
        await model.notifications.refreshSettings()
        await health.refresh()
    }

    private static var initialSection: SettingsSection {
        #if DEBUG
            ProcessInfo.processInfo.environment["TICKLER_SETTINGS"].flatMap(SettingsSection.init(rawValue:)) ?? .overview
        #else
            .overview
        #endif
    }
}

/// The pages, with a yellow dot on each one that needs a look.
private struct SettingsSidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(SettingsHealth.self) private var health
    @Binding var selection: SettingsSection

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Settings").font(.system(size: 15, weight: .bold)).padding(.horizontal, 10).padding(.bottom, 12)
            ForEach(SettingsSection.allCases) { section in
                row(section)
            }
            Spacer()
            Text(verbatim: "Tickler \(Tickler.version)")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 10)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .frame(width: 190)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebarBackground.ignoresSafeArea())
    }

    private func row(_ section: SettingsSection) -> some View {
        let selected = selection == section
        let needsLook = !health.warnings(for: section, model: model).isEmpty
        return Button { selection = section } label: {
            HStack(spacing: 8) {
                Circle().fill(selected ? Theme.accent : Color.clear).frame(width: 6, height: 6)
                Text(section.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer()
                if needsLook {
                    Circle().fill(Theme.verdictWatch).frame(width: 7, height: 7)
                        .accessibilityLabel(Text("Needs a look"))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(selected ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Hides the title bar of the Settings window so the backgrounds fill it; the window still drags by its top edge.
private struct SettingsWindowStyle: NSViewRepresentable {
    func makeNSView(context _: Context) -> NSView { Probe() }

    func updateNSView(_ view: NSView, context _: Context) {
        Probe.apply(to: view.window)
    }

    /// The window only exists once the view is in it.
    private final class Probe: NSView {
        private var titleWatch: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            Self.apply(to: window)
            // SwiftUI shows the title again when the window becomes key: hide it each time.
            titleWatch = window?.observe(\.titleVisibility) { window, _ in
                MainActor.assumeIsolated {
                    if window.titleVisibility != .hidden { Self.apply(to: window) }
                }
            }
        }

        static func apply(to window: NSWindow?) {
            guard let window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = true
        }
    }
}

/// macOS 15 can drop the title from the SwiftUI side; before that, `SettingsWindowStyle` hides it.
private struct WithoutWindowTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}

struct CalendarSettings: View {
    @Environment(AppModel.self) private var model
    /// The prefix as typed, before it is applied: the preview follows each keystroke.
    @State private var prefixDraft: String?

    var body: some View {
        SettingsTab {
            if model.calendarSync.hasAccess {
                SettingsGroup(
                    "Sync",
                    footer: "In Google Calendar, set this calendar's default notifications to none to avoid double alerts."
                ) {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Copy reminders to").font(.system(size: 13))
                            CalendarStatusLabel()
                        }
                        Spacer(minLength: 8)
                        CalendarPicker(title: "Copy reminders to", outlined: true)
                    }
                    .settingsRow()
                }
                SettingsGroup("Events", footer: "Events have no alert. A reminder can choose its own availability in its details.") {
                    SettingsRow("Events show as") { CalendarAvailabilityPicker(compact: true) }
                    SettingsRow(
                        "Title prefix",
                        hint: "Added before the title of every event, to spot them at a glance. Leave empty for none."
                    ) {
                        CalendarTitlePrefixField(onDraftChange: { prefixDraft = $0 })
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 170)
                    }
                }
                SettingsGroup("Preview") {
                    CalendarEventPreview(
                        prefix: prefixDraft ?? model.preferences.calendarTitlePrefix,
                        busy: model.preferences.calendarAvailability == .busy,
                        calendar: model.calendarSync.calendars.first { $0.calendarIdentifier == model.preferences.calendarId }
                    )
                    .frame(maxWidth: .infinity)
                    .settingsRow()
                }
            } else {
                SettingsGroup(footer: "Tickler only writes to the calendar you pick.") {
                    SettingsRow(Text("Calendar access"), hint: model.calendarSync.isRefused ? Text(
                        "Access was refused, and macOS only asks once: switch Tickler on in Privacy & Security > Calendars."
                    ) : nil) {
                        CalendarAccessButton()
                    }
                    CalendarStatusLabel().settingsRow()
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

    /// Settings rows: an outlined menu with the calendar's color, instead of the system picker.
    var outlined = false

    private var selection: Binding<String> {
        Binding(
            get: { model.preferences.calendarId ?? "" },
            set: { value in
                model.preferences.calendarId = value.isEmpty ? nil : value
                model.requestReconcile()
            }
        )
    }

    var body: some View {
        if outlined {
            menu
        } else {
            Picker(title, selection: selection) { choices }
        }
    }

    @ViewBuilder
    private var choices: some View {
        Text("None").tag("")
        ForEach(model.calendarSync.calendars, id: \.calendarIdentifier) { calendar in
            Text("\(calendar.title) (\(calendar.source.title))").tag(calendar.calendarIdentifier)
        }
    }

    private var menu: some View {
        let chosen = model.calendarSync.calendars.first { $0.calendarIdentifier == model.preferences.calendarId }
        return OutlinedMenu(title: title) {
            MenuChoice(title: String(localized: "None"), selected: chosen == nil) { selection.wrappedValue = "" }
            ForEach(model.calendarSync.calendars, id: \.calendarIdentifier) { calendar in
                MenuChoice(title: "\(calendar.title) (\(calendar.source.title))", selected: calendar == chosen) {
                    selection.wrappedValue = calendar.calendarIdentifier
                }
            }
        } value: {
            if let color = chosen?.cgColor {
                Circle().fill(Color(cgColor: color)).frame(width: 8, height: 8)
            }
            Text(chosen?.title ?? String(localized: "None"))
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
    var compact = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Reminder.Availability.allCases, id: \.self) { choice in
                ChoiceTile(selected: model.preferences.calendarAvailability == choice, compact: compact, action: {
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
