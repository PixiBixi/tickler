import AppKit
import os
import TicklerCore
@preconcurrency import UserNotifications

private let notificationLog = Logger(subsystem: "io.github.pixibixi.tickler", category: "notifications")

/// Applies `NotificationPlanner` to UNUserNotificationCenter and routes notification actions back to the model.
@MainActor
@Observable
final class NotificationService: NSObject {
    enum Action: String {
        case resume = "tickler.resume"
        case snooze15 = "tickler.snooze.15m"
        case snooze60 = "tickler.snooze.1h"
        case tomorrow = "tickler.snooze.tomorrow"
        case reschedule = "tickler.reschedule"
        case openTicket = "tickler.open.ticket"
        case openSlack = "tickler.open.slack"
        case openLink = "tickler.open.link"
        case done = "tickler.done"
        case showResult = "tickler.run.show"
        case runAgain = "tickler.run.again"
    }

    /// The Tickler pane of System Settings > Notifications.
    static let settingsURL =
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(Tickler.bundleIdentifier)")

    private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var lastFailure: String?
    private(set) var authorized = false
    /// Banner style hides the actions after a few seconds; the window suggests switching to Alerts.
    private(set) var usesBanners = false

    func setUp() {
        center.delegate = self
        center.setNotificationCategories(Self.categories())
        Task {
            authorized = await (try? center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            await refreshSettings()
        }
    }

    private(set) var status: UNAuthorizationStatus = .notDetermined

    func refreshSettings() async {
        let settings = await center.notificationSettings()
        status = settings.authorizationStatus
        authorized = [.authorized, .provisional].contains(settings.authorizationStatus)
        usesBanners = settings.alertStyle == .banner
    }

    /// macOS shows its prompt only once: after a refusal, the only way is System Settings.
    func requestOrOpenSettings() async {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            AppModel.shared.bringToFront()
        } else if let url = Self.settingsURL {
            NSWorkspace.shared.open(url)
        }
        await refreshSettings()
    }

    /// Applies the plan and clears banners of reminders done, deleted or moved since. Returns the reminders whose
    /// banner is on screen but not yet recorded as notified: the app was in the background when they fired.
    func reconcile(reminders: [Reminder], links: [String: [ReminderLink]], backgroundRunsAllowed: Bool) async -> [String] {
        let pending = await center.pendingNotificationRequests().map(\.identifier)
            .filter { !$0.hasPrefix(NotificationCategory.summaryIdentifier) }
        let plan = NotificationPlanner.plan(
            reminders: reminders, links: links, pendingIds: Set(pending), now: Date(), backgroundRunsAllowed: backgroundRunsAllowed
        )
        center.removePendingNotificationRequests(withIdentifiers: plan.remove)
        for planned in plan.add {
            let components = NotificationPlanner.triggerComponents(for: planned.reminder.dueAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: planned.id,
                content: content(for: planned.reminder, category: planned.category),
                trigger: trigger
            )
            await add(request)
        }
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: NotificationPlanner.staleDelivered(
            deliveredIds: delivered,
            reminders: reminders
        ))
        return NotificationPlanner.deliveredUnrecorded(deliveredIds: delivered, reminders: reminders)
    }

    /// Returns the ids of the reminders whose banner macOS accepted, for the model to record: a failed request
    /// leaves its reminders unrecorded, so the next catch-up retries them (#78).
    func catchUp(reminders: [Reminder], links: [String: [ReminderLink]], backgroundRunsAllowed: Bool) async -> [String] {
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let plan = NotificationPlanner.catchUp(
            reminders: reminders, alreadyShownIds: Set(delivered + pending), now: Date(), backgroundRunsAllowed: backgroundRunsAllowed
        )
        var individual: [Reminder] = []
        var summary: [Reminder] = []
        switch plan {
        case .none: return []
        case let .individual(missed): individual = missed
        case let .summary(missed): summary = missed
        case let .summaryAndIndividual(summarized, single): (summary, individual) = (summarized, single)
        }
        var notified: [String] = []
        for reminder in individual {
            let reminderLinks = links[reminder.id] ?? []
            let category = NotificationCategory.for(links: reminderLinks)
            let request = UNNotificationRequest(
                identifier: NotificationPlanner.requestId(for: reminder, links: reminderLinks),
                content: content(for: reminder, category: category),
                trigger: nil
            )
            if await add(request) {
                notified.append(reminder.id)
            }
        }
        if !summary.isEmpty {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "\(summary.count) overdue reminders")
            content.body = summary.prefix(4).map(\.title).joined(separator: "\n")
            content.sound = .default
            content.categoryIdentifier = NotificationCategory.summaryIdentifier
            let request = UNNotificationRequest(
                identifier: "\(NotificationCategory.summaryIdentifier)@\(Int(Date().timeIntervalSince1970))",
                content: content,
                trigger: nil
            )
            if await add(request) {
                notified += summary.map(\.id)
            }
        }
        return notified
    }

    /// One banner per version found; its default action installs (Homebrew) or opens the release page.
    @discardableResult
    func announceUpdate(_ version: ReleaseVersion) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Tickler \(version.description) is available")
        content.threadIdentifier = NotificationCategory.updatePrefix
        content.userInfo = ["update": version.description]
        return await add(UNNotificationRequest(
            identifier: "\(NotificationCategory.updatePrefix)@available-\(version.description)", content: content, trigger: nil
        ))
    }

    /// A banner sent from Settings to check that notifications get through. The announcement prefix keeps it
    /// out of the stale banner cleanup.
    func sendTest() async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Tickler notifications work")
        content.body = String(localized: "Reminders will show up like this one.")
        content.sound = .default
        content.threadIdentifier = NotificationCategory.announcementPrefix
        return await add(UNNotificationRequest(
            identifier: "\(NotificationCategory.announcementPrefix)@test-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        ))
    }

    /// The outcome of an upgrade the app started: "Updated to x" or "Update failed at <step>" (its action opens the log).
    func announceUpgrade(_ result: UpgradeResult) async {
        let content = UNMutableNotificationContent()
        content.threadIdentifier = NotificationCategory.updatePrefix
        if result.ok, let version = result.to {
            content.title = String(localized: "Updated to \(version.description)")
        } else {
            content.title = String(localized: "Update failed at \(result.step ?? "unknown")")
            content.body = String(localized: "Open the log")
            content.userInfo = ["updateLog": true]
        }
        await add(UNNotificationRequest(
            identifier: "\(NotificationCategory.updatePrefix)@result-\(Int(result.finishedAt.timeIntervalSince1970))",
            content: content,
            trigger: nil
        ))
    }

    /// "Claude added a reminder": one banner each, a single summary beyond three (an import, a burst of follow-ups).
    func announce(_ added: [Reminder]) async {
        guard !added.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.threadIdentifier = NotificationCategory.announcementPrefix
        if added.count <= 3 {
            for reminder in added {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "New reminder: \(reminder.title)")
                content.subtitle = [Format.dueLabel(reminder.dueAt, now: Date()), reminder.project].compactMap(\.self)
                    .joined(separator: " · ")
                content.body = Format.preview(reminder.notes)
                content.threadIdentifier = NotificationCategory.announcementPrefix
                content.userInfo = ["reminderId": reminder.id]
                let request = UNNotificationRequest(
                    identifier: "\(NotificationCategory.announcementPrefix)@\(reminder.id)",
                    content: content,
                    trigger: nil
                )
                await add(request)
            }
            return
        }
        content.title = String(localized: "\(added.count) new reminders")
        content.body = added.prefix(4).map(\.title).joined(separator: "\n")
        let request = UNNotificationRequest(
            identifier: "\(NotificationCategory.announcementPrefix)@batch-\(Int(Date().timeIntervalSince1970))", content: content,
            trigger: nil
        )
        await add(request)
    }

    /// Posted right away when a background run ends or is skipped, under the run's own request id.
    func postRun(reminder: Reminder, runId: String, notice: RunNotice) async {
        let content = UNMutableNotificationContent()
        content.title = "\(notice.mark) \(Self.truncated(reminder.title))"
        content.subtitle = reminder.project ?? ""
        content.body = notice.body
        content.sound = .default
        content.categoryIdentifier = (notice.failed ? NotificationCategory.autoRunFailed : .autoRunResult).rawValue
        content.threadIdentifier = "tickler"
        content.userInfo = ["reminderId": reminder.id]
        let request = UNNotificationRequest(
            identifier: NotificationPlanner.runRequestId(reminderId: reminder.id, runId: runId),
            content: content,
            trigger: nil
        )
        await add(request)
    }

    /// One banner per new conflict, under its own id: the text names the reminder and the time, never the meeting.
    func notifyConflicts(_ conflicts: [ScheduleConflict], reminders: [String: Reminder]) async {
        for conflict in conflicts {
            // Spec: a flexible reminder only gets the in-app mark; a banner is for the ones the owner pinned.
            guard let reminder = reminders[conflict.reminderId], reminder.fixed else { continue }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Conflict")
            let title = Self.truncated(SessionDigest.title(reminder.title))
            content.body = String(localized: "\(title) at \(Format.time(reminder.dueAt)) overlaps a meeting")
            content.sound = .default
            content.threadIdentifier = "tickler"
            content.userInfo = ["reminderId": reminder.id]
            let request = UNNotificationRequest(
                identifier: NotificationPlanner.conflictRequestId(for: reminder, start: conflict.interval.start),
                content: content,
                trigger: nil
            )
            await add(request)
        }
    }

    /// #104: a refused request is logged and kept for AppModel to show once. Returns false then, so catch-up leaves
    /// its reminders unrecorded and retries them (#78).
    @discardableResult
    private func add(_ request: UNNotificationRequest) async -> Bool {
        do {
            try await center.add(request)
            return true
        } catch {
            recordFailure("schedule a notification", error)
            return false
        }
    }

    func recordFailure(_ step: String, _ error: Error) {
        notificationLog.error("Could not \(step, privacy: .public): \(String(describing: error), privacy: .public)")
        lastFailure = error.localizedDescription
    }

    /// The last failure since the previous call.
    func takeFailure() -> String? {
        defer { lastFailure = nil }
        return lastFailure
    }

    private static func truncated(_ title: String, limit: Int = 80) -> String {
        title.count > limit ? String(title.prefix(limit - 1)) + "…" : title
    }

    func removeDelivered(reminderId: String) async {
        let ids = await center.deliveredNotifications().map(\.request.identifier)
            .filter { NotificationPlanner.reminderId(fromRequestId: $0) == reminderId }
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func content(for reminder: Reminder, category: NotificationCategory) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.subtitle = [Format.time(reminder.dueAt), reminder.project].compactMap(\.self).joined(separator: " · ")
        // NotificationPlanner.requestId hashes what this shows: a new field here goes into its content tag too (#89).
        let lead: String? = if let trigger = reminder.trigger {
            String(localized: "Still waiting: \(trigger)")
        } else {
            reminder.firedLead
        }
        content.body = [lead, Reminder.preview(reminder.notes)].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: "\n")
        content.sound = .default
        content.categoryIdentifier = category.rawValue
        content.threadIdentifier = "tickler"
        content.userInfo = ["reminderId": reminder.id]
        return content
    }

    static func categories() -> Set<UNNotificationCategory> {
        let resume = UNNotificationAction(
            identifier: Action.resume.rawValue,
            title: String(localized: "Resume Session"),
            options: [.foreground]
        )
        let snooze15 = UNNotificationAction(identifier: Action.snooze15.rawValue, title: String(localized: "Snooze 15 min"))
        let snooze60 = UNNotificationAction(identifier: Action.snooze60.rawValue, title: String(localized: "Snooze 1 hour"))
        let tomorrow = UNNotificationAction(identifier: Action.tomorrow.rawValue, title: String(localized: "Tomorrow 09:30"))
        let reschedule = UNTextInputNotificationAction(
            identifier: Action.reschedule.rawValue,
            title: String(localized: "Reschedule…"),
            textInputButtonTitle: String(localized: "Reschedule"),
            textInputPlaceholder: String(localized: "tomorrow 2pm, monday 10am, in 3h")
        )
        let ticket = UNNotificationAction(
            identifier: Action.openTicket.rawValue,
            title: String(localized: "Open Ticket"),
            options: [.foreground]
        )
        let slack = UNNotificationAction(
            identifier: Action.openSlack.rawValue,
            title: String(localized: "Open Slack Thread"),
            options: [.foreground]
        )
        let link = UNNotificationAction(identifier: Action.openLink.rawValue, title: String(localized: "Open Link"), options: [.foreground])
        let done = UNNotificationAction(identifier: Action.done.rawValue, title: String(localized: "Mark Done"))

        var categories = Set(NotificationCategory.allCases.filter { !$0.isAutoRun }.map { category in
            var actions = [resume, snooze15, snooze60, tomorrow, reschedule]
            if category.hasTicket {
                actions.append(ticket)
            }
            if category.hasSlack {
                actions.append(slack)
            }
            if category.hasLink {
                actions.append(link)
            }
            actions.append(done)
            // customDismissAction: clearing a banner counts as "seen", so catch-up does not show it again.
            return UNNotificationCategory(
                identifier: category.rawValue,
                actions: actions,
                intentIdentifiers: [],
                options: [.customDismissAction]
            )
        })
        categories.insert(UNNotificationCategory(
            identifier: NotificationCategory.summaryIdentifier,
            actions: [],
            intentIdentifiers: [],
            options: []
        ))
        return categories.union(runCategories())
    }

    /// A finished run opens its result or is marked done; a failed or skipped one is resumed or run again.
    private static func runCategories() -> Set<UNNotificationCategory> {
        let show = UNNotificationAction(
            identifier: Action.showResult.rawValue,
            title: String(localized: "Show result"),
            options: [.foreground]
        )
        let done = UNNotificationAction(
            identifier: Action.done.rawValue,
            title: String(localized: "run.action.done", defaultValue: "Done")
        )
        let resume = UNNotificationAction(identifier: Action.resume.rawValue, title: String(localized: "Resume"), options: [.foreground])
        let again = UNNotificationAction(identifier: Action.runAgain.rawValue, title: String(localized: "Run again"))
        return [
            UNNotificationCategory(
                identifier: NotificationCategory.autoRunResult.rawValue, actions: [show, done], intentIdentifiers: [], options: []
            ),
            UNNotificationCategory(
                identifier: NotificationCategory.autoRunFailed.rawValue, actions: [resume, again], intentIdentifiers: [], options: []
            ),
        ]
    }

    /// A banner left from before a done, delete or reschedule must not act on the reminder as it is now.
    fileprivate func handle(action: String, requestId: String, reminderId: String?, text: String?) {
        let model = AppModel.shared
        guard let reminderId, let reminder = try? model.store?.get(reminderId) else {
            model.showMainWindow()
            return
        }
        if NotificationPlanner.isRunRequestId(requestId) {
            handleRun(action: action, reminder: reminder)
            return
        }
        guard NotificationPlanner.isCurrent(requestId: requestId, reminder: reminder) else {
            model.reveal(reminderId)
            model.showToast(String(localized: "This notification is out of date: the reminder changed since."))
            return
        }
        perform(Action(rawValue: action), on: reminder, text: text)
    }

    private func perform(_ action: Action?, on reminder: Reminder, text: String?) {
        let model = AppModel.shared
        let reminderId = reminder.id
        let targets = LinkTargets(links: model.links(of: reminder))
        switch action {
        case .resume: model.resume(reminder)
        case .snooze15: model.snooze(reminderId, preset: .fifteenMinutes)
        case .snooze60: model.snooze(reminderId, preset: .oneHour)
        case .tomorrow: model.snooze(reminderId, preset: .tomorrowMorning)
        case .reschedule: reschedule(reminder, text: text ?? "")
        case .openTicket: targets.ticket.map(model.open)
        case .openSlack: targets.slack.map(model.open)
        case .openLink: targets.other.map(model.open)
        case .done: model.markDone(reminderId)
        case .showResult, .runAgain, nil: model.reveal(reminderId)
        }
    }

    /// A run banner stays valid while its reminder is open, whatever happened to its due date since.
    private func handleRun(action: String, reminder: Reminder) {
        let model = AppModel.shared
        let action = Action(rawValue: action)
        guard reminder.status == .open else {
            model.reveal(reminder.id)
            if action != .showResult {
                model.showToast(String(localized: "This notification is out of date: the reminder changed since."))
            }
            return
        }
        switch action {
        case .resume where reminder.canResume: model.resume(reminder)
        case .runAgain: model.autoRunner.start(reminder)
        case .done: model.markDone(reminder.id)
        default: model.reveal(reminder.id)
        }
    }

    /// Unparsable or past text opens the window on the date field with the text kept, rather than guessing.
    private func reschedule(_ reminder: Reminder, text: String) {
        let model = AppModel.shared
        if let date = DateParser.appLanguage.parse(text) {
            model.reschedule(reminder.id, to: date)
        } else {
            model.prefilledDateText = text
            model.focusDateField = true
            model.reveal(reminder.id)
            model.showError(String(localized: "Could not read the date “\(text)”."))
        }
    }
}

extension NotificationService {
    /// One banner per auto-close pass. Reopening from the Done list undoes it.
    func announceClosed(_ closed: [Reminder]) async {
        guard let first = closed.first else { return }
        let content = UNMutableNotificationContent()
        if closed.count == 1 {
            content.title = String(localized: "Closed: \(first.title)")
            content.userInfo = ["reminderId": first.id]
        } else {
            content.title = String(localized: "Closed \(closed.count) finished reminders")
            content.body = closed.prefix(4).map(\.title).joined(separator: "\n")
        }
        content.threadIdentifier = NotificationCategory.announcementPrefix
        await add(UNNotificationRequest(
            identifier: "\(NotificationCategory.announcementPrefix)@closed-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        ))
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let requestId = notification.request.identifier
        await MainActor.run { NotificationService.recordShown(requestId: requestId) }
        return [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let requestId = response.notification.request.identifier
        let reminderId = response.notification.request.content.userInfo["reminderId"] as? String
        let text = (response as? UNTextInputNotificationResponse)?.userText
        let updateVersion = response.notification.request.content.userInfo["update"] as? String
        let openLog = response.notification.request.content.userInfo["updateLog"] as? Bool == true
        let isUpdate = requestId.hasPrefix(NotificationCategory.updatePrefix)
        await MainActor.run {
            if isUpdate {
                if action == UNNotificationDefaultActionIdentifier {
                    AppModel.shared.updates.handleBanner(version: updateVersion, openLog: openLog)
                }
                return
            }
            NotificationService.recordShown(requestId: requestId)
            switch action {
            case UNNotificationDismissActionIdentifier:
                break
            case UNNotificationDefaultActionIdentifier:
                if let reminderId {
                    AppModel.shared.reveal(reminderId)
                } else {
                    AppModel.shared.showMainWindow()
                }
            default:
                AppModel.shared.notifications.handle(action: action, requestId: requestId, reminderId: reminderId, text: text)
            }
        }
    }

    /// Only a banner for the reminder's current time counts: an old one must not hide the next catch-up.
    @MainActor
    private static func recordShown(requestId: String) {
        let reminderId = NotificationPlanner.reminderId(fromRequestId: requestId)
        guard let store = AppModel.shared.store, let reminder = try? store.get(reminderId),
              NotificationPlanner.isCurrent(requestId: requestId, reminder: reminder) else { return }
        try? store.markNotified([reminder], at: Date())
    }
}
