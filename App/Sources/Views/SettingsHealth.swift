import SwiftUI
import TicklerCore

/// The pages of the Settings window, in sidebar order.
enum SettingsSection: String, CaseIterable, Identifiable {
    case overview, general, schedule, calendar, sessions, live, claude, about

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .general: "General"
        case .schedule: "Schedule"
        case .calendar: "Calendar"
        case .sessions: "Sessions"
        case .live: "Live Status"
        case .claude: "Claude Code"
        case .about: "About"
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .overview: "Everything at a glance. Yellow needs a look."
        case .general: "Language, look and shortcuts"
        case .schedule: "When flexible reminders get placed"
        case .calendar: "Reminders copied as calendar events"
        case .sessions: "How Resume reopens Claude Code"
        case .live: "Status of linked MRs, tickets and PRs"
        case .claude: "What Claude Code knows about Tickler"
        case .about: "Updates and setup"
        }
    }
}

/// What Settings cannot read from the model: tools on disk, the Jira token, the skill and the hook.
/// Starts as "all fine" so no warning flashes before the first read.
@MainActor
@Observable
final class SettingsHealth {
    private(set) var installed = Set(ExternalTool.allCases)
    private(set) var versions: [ExternalTool: String] = [:]
    private(set) var jiraTokenSaved = true
    private(set) var skill = ClaudeSkill.State.upToDate
    private(set) var hook = ClaudeHook.State.upToDate

    private struct Disk: Sendable {
        var installed: Set<ExternalTool> = []
        var versions: [ExternalTool: String] = [:]
        var skill = ClaudeSkill.State.notInstalled
        var hook = ClaudeHook.State.notInstalled
    }

    func refresh() async {
        let disk = await Task.detached { Self.readDisk() }.value
        installed = disk.installed
        versions = disk.versions
        skill = disk.skill
        hook = disk.hook
        jiraTokenSaved = await JiraToken.loadState() == .saved
    }

    private nonisolated static func readDisk() -> Disk {
        var disk = Disk()
        for tool in ExternalTool.allCases {
            guard let path = ToolCheck.locate(tool) else { continue }
            disk.installed.insert(tool)
            disk.versions[tool] = ToolCheck.version(of: path)
        }
        disk.skill = ClaudeSkill.state(in: ClaudeSkill.directory(environment: ProcessInfo.processInfo.environment))
        disk.hook = HookInstallRow.currentState()
        return disk
    }

    /// What needs a look on one page, most important first. Empty when all is fine.
    func warnings(for section: SettingsSection, model: AppModel) -> [String] {
        switch section {
        case .general: model.notifications.authorized ? [] : [String(localized: "Notifications are off")]
        case .calendar: model.calendarSync.isRefused ? [String(localized: "Calendar access was refused")] : []
        case .live: liveWarnings(enabled: model.preferences.enabledTools)
        case .claude: claudeWarnings
        case .about: model.updates.available.map { [String(localized: "Version \($0.latest.description) is available")] } ?? []
        case .overview, .schedule, .sessions: []
        }
    }

    private func liveWarnings(enabled: Set<ExternalTool>) -> [String] {
        var result = ExternalTool.allCases.filter { enabled.contains($0) && !installed.contains($0) }
            .map { String(localized: "\($0.rawValue) is not installed") }
        if enabled.contains(.jira), !jiraTokenSaved {
            result.append(String(localized: "Jira has no API token"))
        }
        return result
    }

    private var claudeWarnings: [String] {
        var result: [String] = []
        switch skill {
        case .notInstalled: result.append(String(localized: "Skill not installed"))
        case .outdated: result.append(String(localized: "Skill out of date"))
        // An edited skill is the user's choice.
        case .upToDate, .edited: break
        }
        switch hook {
        case .notInstalled: result.append(String(localized: "Session start hook not installed"))
        case .outdated: result.append(String(localized: "Session start hook uses another path"))
        case .upToDate: break
        }
        return result
    }
}

/// One card per page: what is set, and what needs a look. A click opens the page.
struct SettingsOverview: View {
    @Environment(AppModel.self) private var model
    @Environment(SettingsHealth.self) private var health
    @Binding var selection: SettingsSection

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(SettingsSection.allCases.filter { $0 != .overview }) { section in
                    card(section)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
        .onAppear { model.calendarSync.loadCalendars() }
    }

    private func card(_ section: SettingsSection) -> some View {
        let warning = health.warnings(for: section, model: model).first
        let summary = summary(for: section)
        return Button { selection = section } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Text(section.title).font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Circle().fill(warning == nil ? Theme.verdictOk : Theme.verdictWatch).frame(width: 8, height: 8)
                }
                Text(verbatim: summary.value).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(verbatim: warning ?? summary.note)
                    .font(.system(size: 11.5))
                    .foregroundStyle(warning == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.verdictWatch))
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(warning == nil ? Color.primary.opacity(0.1) : Theme.verdictWatch.opacity(0.5))
            )
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func summary(for section: SettingsSection) -> (value: String, note: String) {
        switch section {
        case .overview: ("", "")
        case .general: general
        case .schedule: schedule
        case .calendar: calendar
        case .sessions: sessions
        case .live: live
        case .claude: claude
        case .about: (String("Tickler \(Tickler.version)"), String(localized: "Up to date"))
        }
    }

    private var general: (String, String) {
        (
            model.notifications.authorized ? String(localized: "Notifications allowed") : String(localized: "Notifications off"),
            model.preferences.globalShortcut
                ? String(localized: "New reminder from anywhere") : String(localized: "No global shortcut")
        )
    }

    private var schedule: (String, String) {
        let schedule = model.currentSchedule()
        let mode = switch schedule.mode {
        case .auto: String(localized: "Automatic")
        case .placeOnly: String(localized: "Place only")
        case .off: String(localized: "Off")
        }
        return (mode, String(localized: "\(schedule.workingDays.count) working days, \(schedule.start.text) to \(schedule.end.text)"))
    }

    private var calendar: (String, String) {
        let prefix = model.preferences.calendarTitlePrefix
        let note = prefix.isEmpty ? String(localized: "No title prefix") : String(localized: "Prefix \(prefix)")
        guard model.calendarSync.hasAccess else { return (String(localized: "Not connected"), note) }
        guard let chosen = model.calendarSync.calendars.first(where: { $0.calendarIdentifier == model.preferences.calendarId }) else {
            return (String(localized: "No calendar chosen"), note)
        }
        return ("\(chosen.title) · \(AvailabilityText.name(model.preferences.calendarAvailability))", note)
    }

    private var sessions: (String, String) {
        let terminal = model.preferences.terminal
        return (
            terminal == .auto ? String(localized: "Automatic") : terminal.displayName,
            model.preferences.allowBackgroundRuns
                ? String(localized: "Background runs allowed") : String(localized: "Background runs off")
        )
    }

    private var live: (String, String) {
        let enabled = ExternalTool.allCases.filter(model.preferences.enabledTools.contains)
        guard !enabled.isEmpty else { return (String(localized: "No tool enabled"), String(localized: "Links show no status")) }
        return (enabled.map(\.rawValue).joined(separator: ", "), String(localized: "All installed"))
    }

    private var claude: (String, String) {
        let skill = switch health.skill {
        case .upToDate: String(localized: "Skill up to date")
        case .edited: String(localized: "Skill edited")
        case .outdated: String(localized: "Skill out of date")
        case .notInstalled: String(localized: "Skill not installed")
        }
        return (skill, String(localized: "Session start hook installed"))
    }
}
