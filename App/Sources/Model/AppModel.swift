import AppKit
import SwiftUI
import TicklerCore

enum SidebarFilter: Hashable {
    case today
    case week
    case overdue
    case all
    case done
    case day(Date)
    case project(String)
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let isError: Bool
}

struct ReminderGroup: Identifiable {
    let bucket: DueBucket?
    let reminders: [Reminder]
    var id: String {
        bucket?.rawValue ?? "done"
    }
}

/// The app's single source of UI state. Reads come from the shared SQLite file; every write reconciles
/// notifications and the calendar right away.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    let preferences = Preferences()
    let notifications = NotificationService()
    let calendarSync = CalendarService()
    let liveStatus = LiveStatusStore()
    let triggerWatcher = TriggerWatcher()
    let updates = UpdateController()
    let autoRunner = AutoRunner()
    let island = IslandController()
    private(set) var store: ReminderStore?
    private(set) var loadError: String?

    private(set) var open: [Reminder] = []
    private(set) var done: [Reminder] = []
    private(set) var links: [String: [ReminderLink]] = [:]
    /// The newest run of each listed reminder, auto-run or not.
    private(set) var lastRuns: [String: AutoRun] = [:]
    /// The series of the listed reminders, by id.
    private(set) var series: [String: Series] = [:]
    /// The newest run of each listed reminder that is not in progress: rows read it instead of the database.
    private(set) var finishedRuns: [String: AutoRun] = [:]
    private(set) var runningSessions: Set<String> = []
    private(set) var now = Date()
    /// The latest unseen planner move of each reminder moved since yesterday; marks the list and the detail pane.
    var unseenMoves: [String: ScheduleMove] = [:]
    /// Reminders that overlap a meeting now (#82).
    var conflictedIds: Set<String> = []

    var filter: SidebarFilter = .today {
        didSet {
            if filter == .today {
                stripWeek = 0
            }
        }
    }

    /// Weeks the day strip is moved by, negative for the past. Going back to Today resets it.
    var stripWeek = 0
    var selection: String?
    var search = ""
    var showQuickAdd = false
    /// Debug demo recordings: no calendar writes, canned live status, scripted typing in the new reminder sheet.
    let isDemo = ProcessInfo.processInfo.environment["TICKLER_DEMO"] != nil
    var demoTyping: (title: String, when: String)?
    var showOnboarding = false
    var focusDateField = false
    var prefilledDateText: String?
    var toast: Toast?

    /// Set by the first view that appears: AppKit code cannot open a SwiftUI window by itself.
    /// A reveal asked for before that (a notification click on a cold launch) waits for it.
    var openMainWindow: (() -> Void)? {
        didSet {
            if pendingWindowOpen, let openMainWindow {
                pendingWindowOpen = false
                openMainWindow()
            }
        }
    }

    private var pendingWindowOpen = false

    /// A system permission prompt takes focus away; once answered, nothing gives it back, and the window ends up behind others.
    func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.identifier?.rawValue.contains(WindowID.main) == true && $0.isVisible }?.makeKeyAndOrderFront(nil)
    }

    /// The global shortcut: window forward, sheet open, whatever app was in front.
    func quickAddFromAnywhere() {
        showMainWindow()
        NSApp.activate(ignoringOtherApps: true)
        showQuickAdd = true
    }

    func showMainWindow() {
        if let openMainWindow {
            openMainWindow()
        } else {
            pendingWindowOpen = true
        }
    }

    private var observer: ChangeObserver?
    private var ticker: Timer?
    private var toastTask: Task<Void, Never>?
    let calendar = Calendar.current

    private init() {
        do {
            // The app does not post change notifications for its own writes: it reconciles directly.
            store = try ReminderStore(database: TicklerDatabase(path: TicklerDatabase.defaultPath()), onChange: {})
        } catch {
            loadError = String(describing: error)
        }
    }

    func start() {
        // No process survives the app: runs left `running` by a quit or a crash end as interrupted.
        _ = try? store?.interruptRunning(at: Date())
        reload()
        observer = ChangeObserver {
            Task { @MainActor in AppModel.shared.externalChange() }
        }
        ticker = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.tick() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                AppModel.shared.reload()
                AppModel.shared.busyInvalidation.invalidate()
                AppModel.shared.requestReconcile(catchUp: true)
                AppModel.shared.triggerWatcher.check()
                AppModel.shared.updates.wake()
            }
        }
        calendarSync.observeChanges { AppModel.shared.markBusyDirty() }
        for name in [NSNotification.Name.NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in AppModel.shared.requestReconcile() }
            }
        }
        // Permissions granted in System Settings take effect when the user comes back.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                await AppModel.shared.notifications.refreshSettings()
                AppModel.shared.calendarSync.loadCalendars()
            }
        }
        GlobalHotKey.shared.setEnabled(preferences.globalShortcut, shortcut: preferences.shortcut)
        notifications.setUp()
        Task {
            await calendarSync.prepare(calendarId: preferences.calendarId)
            requestReconcile(catchUp: true)
        }
        triggerWatcher.start()
        updates.start()
        island.start()
    }

    // MARK: Loading

    /// Assigns only what changed: each observed property redraws its readers (menu bar, popover, list, detail).
    func reload() {
        guard let store else { return }
        topUpSeries(store)
        do {
            let newOpen = try store.list(ReminderFilter(due: .all))
            let newDone = try store.list(ReminderFilter(due: .all, status: .done, limit: ReminderStore.shownDoneLimit))
            let ids = (newOpen + newDone).map(\.id)
            let newLinks = try store.links(for: ids)
            let newLastRuns = try store.lastRuns(for: ids)
            let newFinished = try store.lastFinishedRuns(for: ids)
            var changed = false
            changed = assignIfChanged(\.open, newOpen) || changed
            changed = assignIfChanged(\.done, newDone) || changed
            changed = assignIfChanged(\.links, newLinks) || changed
            changed = assignIfChanged(\.lastRuns, newLastRuns) || changed
            changed = assignIfChanged(\.finishedRuns, newFinished) || changed
            var newSeries: [String: Series] = [:]
            for id in Set((newOpen + newDone).compactMap(\.seriesId)) {
                newSeries[id] = try store.series(id)
            }
            changed = assignIfChanged(\.series, newSeries) || changed
            // #112: the clock moves with the data or by the minute, as relative times show minutes.
            let newNow = Date()
            if changed || !calendar.isDate(now, equalTo: newNow, toGranularity: .minute) {
                now = newNow
            }
            loadScheduleMarks(store: store)
            refreshSessions()
            island.update()
        } catch {
            showError(String(describing: error))
        }
    }

    /// #112: an equal write, or an inout access, still notifies observers: compare first, through a key path.
    @discardableResult
    func assignIfChanged<T: Equatable>(_ path: ReferenceWritableKeyPath<AppModel, T>, _ value: T) -> Bool {
        guard self[keyPath: path] != value else { return false }
        self[keyPath: path] = value
        return true
    }

    /// A write from outside the app (Claude, the CLI): new reminders are announced if the user wants it.
    /// #113: the first post opens a short window that absorbs the rest of a burst, so it ends in one reload and one banner.
    private func externalChange() {
        guard pendingExternal == nil else { return }
        pendingExternal = (Set((open + done).map(\.id)), Set(open.filter(\.isWaiting).map(\.id)))
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            flushExternalChange()
        }
    }

    private func flushExternalChange() {
        guard let (before, waitingBefore) = pendingExternal else { return }
        pendingExternal = nil
        reload()
        if preferences.announceNewReminders, !isDemo {
            let added = NotificationPlanner.newlyAdded(previousIds: before, reminders: open)
            Task { await notifications.announce(added) }
        }
        requestReconcile()
        if !Set(open.filter(\.isWaiting).map(\.id)).isSubset(of: waitingBefore) {
            triggerWatcher.check(newWaiting: true)
        }
    }

    /// Moves the clock for relative times and overdue colors, and rereads the store in case a change signal was missed.
    /// Reconciles too: only 64 notifications can be pending and the calendar window slides, so a Mac that never sleeps
    /// would otherwise leave later reminders unscheduled until the next start or wake.
    private func tick() {
        reload()
        requestReconcile()
    }

    // MARK: Reconciliation

    // Busy-copy state of the scheduler, see AppModel+Schedule.swift.
    var busyInvalidation = BusyInvalidation()
    var lastBusyIds: [String]?
    /// Why the next scheduler run happens, when the app knows better than "routine" (settings saved, reminder added).
    var pendingScheduleCause: ScheduleCause?
    /// The reminder the app just created: its placement skips the freeze and logs no move.
    var pendingNewReminderId: String?
    /// #104: a scheduler or notification failure that repeats at every pass shows once.
    @ObservationIgnored var schedulerFailures = FailureLatch()
    @ObservationIgnored private var notificationFailures = FailureLatch()

    private var reconciling = false
    private var reconcileAgain = false
    private var catchUpRequested = false

    /// One reconciliation at a time: overlapping runs read the same pending state and add the same notification twice.
    /// Catch-up runs only at start and on wake, as a CLI write is not a missed notification.
    func requestReconcile(catchUp: Bool = false) {
        catchUpRequested = catchUpRequested || catchUp
        guard !reconciling else {
            reconcileAgain = true
            return
        }
        reconciling = true
        Task {
            repeat {
                reconcileAgain = false
                let withCatchUp = catchUpRequested
                catchUpRequested = false
                await reconcileOnce(catchUp: withCatchUp)
            } while reconcileAgain || catchUpRequested
            reconciling = false
        }
    }

    private func reconcileOnce(catchUp: Bool) async {
        guard let store else { return }
        // #106: the busy read and the calendar sync below decide on the current authorization, not the launch one.
        calendarSync.refreshAccess()
        // The decisions below are made on this snapshot; `open` may be reloaded while they await.
        await runScheduler(store: store)
        let snapshot = open
        let alreadyDelivered = await notifications.reconcile(reminders: snapshot, links: links)
        var notified = alreadyDelivered
        if catchUp {
            notified += await notifications.catchUp(reminders: snapshot.filter { !alreadyDelivered.contains($0.id) }, links: links)
        }
        if !notified.isEmpty {
            let decided = Dictionary(snapshot.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            do {
                try store.markNotified(notified.compactMap { decided[$0] }, at: Date())
            } catch {
                notifications.recordFailure("mark reminders notified", error)
            }
            reload()
        }
        if let message = notificationFailures.pass(notifications.takeFailure()) {
            showError(String(localized: "Notifications could not be scheduled: \(message)"))
        }
        // Demo recordings never touch the user's real calendar. Skipped, not a nil calendar id: nil means sync off,
        // which removes every mirrored event (#97).
        if !isDemo {
            await calendarSync.reconcile(
                store: store, calendarId: preferences.calendarId, defaultAvailability: preferences.calendarAvailability
            )
        }
        autoRunner.reconcile()
    }

    private var sessionScanGeneration = 0
    private var pendingExternal: (before: Set<String>, waitingBefore: Set<String>)?

    /// Off the main actor: it walks the process table.
    private func refreshSessions() {
        Task { await refreshSessionsNow() }
    }

    private func refreshSessionsNow() async {
        let ids = Set(open.compactMap(\.sessionId))
        // #112: a scan that is no longer the latest must not overwrite a newer result.
        sessionScanGeneration += 1
        let generation = sessionScanGeneration
        // Our own background runs are not terminals: a run that ended during the scan still counts as ours.
        let ownBefore = autoRunner.runningSessions
        let found = await Task.detached {
            SessionResumer(driver: WezTermDriver(binary: URL(fileURLWithPath: "/usr/bin/false"))).runningSessions(ids)
        }.value
        guard generation == sessionScanGeneration else { return }
        let running = found.subtracting(ownBefore).subtracting(autoRunner.runningSessions)
        if running != runningSessions {
            runningSessions = running
        }
    }

    /// A reopened session starts behind a login shell: `claude` reaches the process table seconds after the spawn.
    private func refreshSessions(until sessionId: String) {
        Task {
            for _ in 0 ..< 15 {
                await refreshSessionsNow()
                if runningSessions.contains(sessionId) {
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: Actions

    func reveal(_ id: String) {
        guard let reminder = try? store?.get(id) else {
            showError(String(localized: "No reminder with id \(id)."))
            return
        }
        filter = reminder.status == .done ? .done : .all
        selection = id
        showMainWindow()
    }

    /// `tickler://open/<id>` reveals a reminder, `tickler://view/<filter>` opens the window on a sidebar view.
    func open(_ url: URL) {
        guard url.scheme == Tickler.urlScheme else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch (url.host(), parts.first) {
        case let ("open", id?):
            reveal(id)
        case let ("view", name?):
            let views: [String: SidebarFilter] = ["today": .today, "week": .week, "overdue": .overdue, "all": .all, "done": .done]
            if let view = views[name] {
                filter = view
                selection = nil
            }
            showMainWindow()
        default:
            break
        }
    }

    func markDone(_ id: String) {
        autoRunner.stop(reminderId: id)
        perform {
            let reminder = try $0.markDone(id)
            await self.notifications.removeDelivered(reminderId: id)
            return String(localized: "Done: \(reminder.title)")
        }
    }

    func markSelectedDone() {
        if let id = selection {
            markDone(id)
        }
    }

    func snooze(_ id: String, preset: SnoozePreset) {
        guard let date = preset.date(from: Date()) else { return }
        reschedule(id, to: date)
    }

    func reschedule(_ id: String, to date: Date) {
        perform {
            try $0.reschedule(id, to: date)
            await self.notifications.removeDelivered(reminderId: id)
            return String(localized: "Moved to \(Format.dueLabel(date, now: Date()))")
        }
    }

    func update(_ id: String, title: String? = nil, notes: String? = nil, resumePrompt: String? = nil) {
        perform {
            try $0.update(id, title: title, notes: notes, resumePrompt: resumePrompt)
            return nil
        }
    }

    func setTrigger(_ id: String, _ trigger: Trigger?) {
        perform {
            try $0.setTrigger(id, trigger)
            return trigger == nil ? String(localized: "No longer waiting") : nil
        }
    }

    func delete(_ id: String) {
        autoRunner.stop(reminderId: id)
        perform {
            try $0.delete(id)
            await self.notifications.removeDelivered(reminderId: id)
            return String(localized: "Reminder deleted")
        }
        if selection == id {
            selection = nil
        }
    }

    func resumeSelected() {
        if let reminder = selectedReminder {
            resume(reminder)
        }
    }

    /// A fresh reminder starts a new session in its folder; any other reopens its session.
    func resume(_ reminder: Reminder) {
        guard reminder.canResume else { return }
        let sessionId = reminder.continuedSessionId
        // Two writers on one transcript conflict, and the headless child has no terminal to focus.
        if let sessionId, autoRunner.runningSessions.contains(sessionId) {
            showError(String(localized: "A background run is already using this session"))
            return
        }
        let driver = preferences.terminal.driver(weztermPath: preferences.weztermPath)
        let cwd = reminder.cwd
        let originSessionId = reminder.sessionId
        let prompt = reminder.resumeMessage
        let flags = reminder.claudeLaunchArguments
        Task {
            let result = await Task.detached {
                Result {
                    let resumer = SessionResumer(driver: driver)
                    guard let sessionId else {
                        return try resumer.startFresh(cwd: cwd, prompt: prompt, originSessionId: originSessionId, claudeArguments: flags)
                    }
                    return try resumer.resume(sessionId: sessionId, fallbackCwd: cwd, prompt: prompt, claudeArguments: flags)
                }
            }.value
            report(result, prompt: prompt)
            if let sessionId {
                refreshSessions(until: sessionId)
            }
        }
    }

    func open(_ link: ReminderLink) {
        guard let url = LinkExtractor.webURL(link.url) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Toasts

    func showToast(_ message: String) {
        present(Toast(message: message, isError: false))
    }

    func showError(_ message: String) {
        present(Toast(message: message, isError: true))
    }

    private func present(_ toast: Toast) {
        withAnimation(.easeOut(duration: 0.2)) { self.toast = toast }
        AccessibilityNotification.Announcement(toast.message).post()
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(toast.isError ? 6 : 3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { self.toast = nil }
        }
    }
}

extension AppModel {
    /// Runs a store write, then reloads and reconciles. The closure returns the confirmation to show, if any.
    func perform(_ work: @escaping (ReminderStore) async throws -> String?) {
        guard let store else { return }
        Task {
            do {
                let message = try await work(store)
                reload()
                requestReconcile()
                if let message {
                    showToast(message)
                }
            } catch {
                showError(String(describing: error))
            }
        }
    }

    func report(_ result: Result<ResumeOutcome, any Error>, prompt: String?) {
        switch result {
        case .success(.focused(_, typedPrompt: true)):
            showToast(String(localized: "Prompt typed in the session, press Return to send it"))
        case .success(.openedInDesktop):
            // The desktop app link carries no prompt.
            handOver(
                prompt,
                copied: String(localized: "Session opened in Claude, prompt copied: paste it with ⌘V"),
                plain: String(localized: "Session opened in Claude")
            )
        case .success(.startedInDesktop):
            showToast(String(localized: "New session opened in Claude, press Return to send the prompt"))
        case .success(.focused):
            // The terminal cannot type into a running session (Ghostty).
            handOver(
                prompt,
                copied: String(localized: "Session brought to the front, prompt copied: paste it with ⌘V"),
                plain: String(localized: "Session brought to the front")
            )
        case .success:
            showToast(
                prompt == nil
                    ? String(localized: "Session reopened in the terminal")
                    : String(localized: "Session reopened, prompt sent to Claude")
            )
        case let .failure(error):
            showError(String(describing: error))
        }
    }

    /// Puts the prompt on the clipboard when the session could not receive it.
    func handOver(_ prompt: String?, copied: String, plain: String) {
        guard let prompt else { return showToast(plain) }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
        showToast(copied)
    }

    func setAutoRun(_ id: String, _ mode: AutoRunMode?) {
        perform {
            try $0.setAutoRun(id, mode)
            return nil
        }
    }
}
