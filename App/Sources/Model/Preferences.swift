import AppKit
import ServiceManagement
import TicklerCore

/// User settings, stored in the app's defaults.
@MainActor
@Observable
final class Preferences {
    enum Language: String, CaseIterable, Identifiable {
        case system
        case en
        case fr

        var id: String {
            rawValue
        }
    }

    enum Appearance: String, CaseIterable, Identifiable {
        case system
        case light
        case dark

        var id: String {
            rawValue
        }
    }

    private let defaults = UserDefaults.standard

    var calendarId: String? {
        didSet { defaults.set(calendarId, forKey: "calendarId") }
    }

    /// The calendar event's availability for a reminder that does not choose its own. Free until changed.
    var calendarAvailability: Reminder.Availability {
        didSet { defaults.set(calendarAvailability.rawValue, forKey: "calendarAvailability") }
    }

    /// Put before the title of every calendar event, so they stand out in a shared calendar. Empty for none.
    var calendarTitlePrefix: String {
        didSet { defaults.set(calendarTitlePrefix, forKey: "calendarTitlePrefix") }
    }

    var weztermPath: String {
        didSet { defaults.set(weztermPath, forKey: "weztermPath") }
    }

    /// Which CLIs live status may call. Never set: all of them, so an upgrade keeps working.
    var enabledTools: Set<ExternalTool> {
        didSet {
            defaults.set(enabledTools.map(\.rawValue).sorted(), forKey: "enabledTools")
            AppModel.shared.suggestions.refresh()
        }
    }

    var globalShortcut: Bool {
        didSet {
            defaults.set(globalShortcut, forKey: "globalShortcut")
            GlobalHotKey.shared.setEnabled(globalShortcut, shortcut: shortcut)
        }
    }

    /// Change it through `changeShortcut`, which keeps the old one when the new one is taken.
    private(set) var shortcut: HotKeyShortcut {
        didSet {
            defaults.set(Int(shortcut.keyCode), forKey: "shortcutKeyCode")
            defaults.set(Int(shortcut.modifiers), forKey: "shortcutModifiers")
            defaults.set(shortcut.key, forKey: "shortcutKey")
        }
    }

    /// Consent for unattended `claude -p` runs: off, a due auto-run reminder notifies instead. "Run now" still works.
    var allowBackgroundRuns: Bool {
        didSet {
            defaults.set(allowBackgroundRuns, forKey: "allowBackgroundRuns")
            // Catch-up: a reminder already due while runs were allowed was never notified.
            AppModel.shared.requestReconcile(catchUp: true)
        }
    }

    var announceNewReminders: Bool {
        didSet { defaults.set(announceNewReminders, forKey: "announceNewReminders") }
    }

    var autoCloseFinished: Bool {
        didSet { defaults.set(autoCloseFinished, forKey: "autoCloseFinished") }
    }

    /// Propose reminders for the open MRs, PRs and issues none follows.
    var showSuggestions: Bool {
        didSet {
            defaults.set(showSuggestions, forKey: "showSuggestions")
            AppModel.shared.suggestions.enabledChanged()
        }
    }

    var checkForUpdates: Bool {
        didSet { defaults.set(checkForUpdates, forKey: "checkForUpdates") }
    }

    /// Homebrew installs only: the app starts `tickler upgrade --relaunch` when a new version is found.
    var installUpdatesAutomatically: Bool {
        didSet { defaults.set(installUpdatesAutomatically, forKey: "installUpdatesAutomatically") }
    }

    /// The pill under the notch showing the next reminder.
    var islandEnabled: Bool {
        didSet {
            defaults.set(islandEnabled, forKey: "islandEnabled")
            AppModel.shared.island.update()
        }
    }

    /// How long before its due date a reminder shows under the notch.
    var islandLeadMinutes: Int {
        didSet {
            // @Observable routes this write back through didSet: assign only when out of range, or it recurses forever.
            let clamped = min(max(islandLeadMinutes, 1), 120)
            guard clamped == islandLeadMinutes else {
                islandLeadMinutes = clamped
                return
            }
            defaults.set(islandLeadMinutes, forKey: "islandLeadMinutes")
            AppModel.shared.island.update()
        }
    }

    var bannerHintDismissed: Bool {
        didSet { defaults.set(bannerHintDismissed, forKey: "bannerHintDismissed") }
    }

    var onboardingDone: Bool {
        didSet { defaults.set(onboardingDone, forKey: "onboardingDone") }
    }

    var terminal: TerminalChoice {
        didSet { defaults.set(terminal.rawValue, forKey: "terminal") }
    }

    var language: Language {
        didSet { applyLanguage() }
    }

    var appearance: Appearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: "appearance")
            applyAppearance()
        }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                AppModel.shared.showError(String(localized: "Could not change the login item: \(error.localizedDescription)"))
            }
        }
    }

    init() {
        calendarId = defaults.string(forKey: "calendarId")
        calendarAvailability = defaults.string(forKey: "calendarAvailability").flatMap(Reminder.Availability.init) ?? .free
        calendarTitlePrefix = defaults.string(forKey: "calendarTitlePrefix") ?? ""
        weztermPath = defaults.string(forKey: "weztermPath") ?? ""
        onboardingDone = defaults.bool(forKey: "onboardingDone")
        bannerHintDismissed = defaults.bool(forKey: "bannerHintDismissed")
        allowBackgroundRuns = defaults.object(forKey: "allowBackgroundRuns") as? Bool ?? AutoRunPlanner.backgroundRunsAllowedByDefault
        announceNewReminders = defaults.object(forKey: "announceNewReminders") as? Bool ?? true
        autoCloseFinished = defaults.object(forKey: "autoCloseFinished") as? Bool ?? true
        showSuggestions = defaults.object(forKey: "showSuggestions") as? Bool ?? true
        checkForUpdates = defaults.object(forKey: "checkForUpdates") as? Bool ?? true
        installUpdatesAutomatically = defaults.object(forKey: "installUpdatesAutomatically") as? Bool ?? false
        globalShortcut = defaults.object(forKey: "globalShortcut") as? Bool ?? true
        islandEnabled = defaults.object(forKey: "islandEnabled") as? Bool ?? false
        islandLeadMinutes = defaults.object(forKey: "islandLeadMinutes") as? Int ?? 5
        if let keyCode = defaults.object(forKey: "shortcutKeyCode") as? Int,
           let modifiers = defaults.object(forKey: "shortcutModifiers") as? Int,
           let key = defaults.string(forKey: "shortcutKey")
        {
            shortcut = HotKeyShortcut(keyCode: UInt32(keyCode), modifiers: UInt32(modifiers), key: key)
        } else {
            shortcut = .standard
        }
        enabledTools = defaults.stringArray(forKey: "enabledTools")
            .map { Set($0.compactMap(ExternalTool.init(rawValue:))) } ?? Set(ExternalTool.allCases)
        terminal = TerminalChoice(rawValue: defaults.string(forKey: "terminal") ?? "") ?? .auto
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
    }

    /// Applies to every window and the menu bar panel at once; nil follows the system setting live.
    func applyAppearance() {
        NSApp.appearance = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// False when another app holds the new shortcut: the old one stays registered.
    func changeShortcut(_ new: HotKeyShortcut) -> Bool {
        guard GlobalHotKey.shared.setEnabled(globalShortcut, shortcut: new) else {
            GlobalHotKey.shared.setEnabled(globalShortcut, shortcut: shortcut)
            return false
        }
        shortcut = new
        return true
    }

    /// Takes effect at the next launch: AppKit reads AppleLanguages once.
    private func applyLanguage() {
        defaults.set(language.rawValue, forKey: "language")
        if language == .system {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([language.rawValue], forKey: "AppleLanguages")
        }
    }
}
