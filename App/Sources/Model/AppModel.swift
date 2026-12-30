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
    /// The reminder a delete toast can bring back: the only pending undo, gone when the toast goes.
    var restores: String?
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
    let suggestions = SuggestionStore()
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
    private(set) var projectColorIndex: [String: Int] = [:]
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
    var selection: String? {
        didSet {
            if selection != oldValue {
                refreshSessions()
            }
        }
    }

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

    func registerMainWindowOpener(_ openWindow: OpenWindowAction) {
        openMainWindow = {
            openWindow(id: WindowID.main)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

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
    /// Nil when it could not open: every reload then reads the lists, as before.
    @ObservationIgnored private var changeProbe: DatabaseChangeProbe?
    @ObservationIgnored private var loadedVersion: Int?
    @ObservationIgnored var toppingUp = false
    @ObservationIgnored var topUpAgain = false
    @ObservationIgnored private var lastTick = Date()
    @ObservationIgnored private var lastReconcile = Date.distantPast
    private static let routineReconcileSeconds: TimeInterval = 600
    private var toastTask: Task<Void, Never>?
    let calendar = Calendar.current

    private init() {
        do {
            // The app does not post change notifications for its own writes: it reconciles directly.
            let path = TicklerDatabase.defaultPath()
            store = try ReminderStore(database: TicklerDatabase(path: path), onChange: {})
            changeProbe = try? DatabaseChangeProbe(path: path)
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
        // About 10 percent on each repeating timer lets macOS group the wakeups.
        ticker?.tolerance = 6
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                AppModel.shared.reload()
                AppModel.shared.busyInvalidation.invalidate()
                AppModel.shared.requestReconcile(catchUp: true)
                AppModel.shared.triggerWatcher.check()
                AppModel.shared.triggerWatcher.closeFinished()
                AppModel.shared.suggestions.refresh()
                AppModel.shared.updates.wake()
            }
        }
        calendarSync.observeChanges { AppModel.shared.calendarStoreChanged() }
        for name in [NSNotification.Name.NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in AppModel.shared.requestReconcile() }
            }
        }
        // Sessions are only scanned while the main window shows its detail card: catch up when it comes back.
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AppModel.shared.refreshSessions() }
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
        suggestions.start()
        updates.start()
        island.start()
    }

    // MARK: Loading

    /// Assigns only what changed: each observed property redraws its readers (menu bar, popover, list, detail).
    /// Returns whether a list changed. When nothing was committed since the last load (`data_version`), the lists are
    /// not read again and only the clock moves. Stays synchronous: callers read `open` right after it.
    @discardableResult
    func reload() -> Bool {
        guard let store else { return false }
        // Read before the lists: a commit landing in between is then seen by the next reload.
        let version = try? changeProbe?.version()
        let newNow = Date()
        let minuteMoved = !calendar.isDate(now, equalTo: newNow, toGranularity: .minute)
        if let version, version == loadedVersion {
            if minuteMoved {
                now = newNow
                topUpSeries(store)
                loadScheduleMarks(store: store)
                island.update()
            }
            return false
        }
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
            assignIfChanged(\.projectColorIndex, Self.projectColorIndex(of: newOpen))
            changed = assignIfChanged(\.done, newDone) || changed
            if assignIfChanged(\.links, newLinks) {
                changed = true
                liveStatus.forget(except: Set(newLinks.values.joined().map(\.url)))
            }
            changed = assignIfChanged(\.lastRuns, newLastRuns) || changed
            changed = assignIfChanged(\.finishedRuns, newFinished) || changed
            let newSeries = try store.series(for: Set((newOpen + newDone).compactMap(\.seriesId)))
            changed = assignIfChanged(\.series, newSeries) || changed
            // #112: the clock moves with the data or by the minute, as relative times show minutes.
            if changed || minuteMoved {
                now = newNow
            }
            loadedVersion = version
            loadScheduleMarks(store: store)
            refreshSessions()
            island.update()
            return changed
        } catch {
            showError(String(describing: error))
            return false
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
    /// Reconciles when a list changed, when a reminder came due (its notification freed one of the 64 pending slots)
    /// and at least every 10 minutes (the calendar window slides): a Mac that never sleeps has no start or wake to do it.
    private func tick() {
        let previous = lastTick
        lastTick = Date()
        let changed = reload()
        refreshSessions()
        let cameDue = open.contains { $0.dueAt > previous && $0.dueAt <= lastTick }
        if changed || cameDue || lastTick.timeIntervalSince(lastReconcile) >= Self.routineReconcileSeconds {
            requestReconcile()
        }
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
        lastReconcile = Date()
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
        // Read once: the plan and the catch-up below must agree on which reminders notify.
        let runsAllowed = preferences.allowBackgroundRuns
        let alreadyDelivered = await notifications.reconcile(reminders: snapshot, links: links, backgroundRunsAllowed: runsAllowed)
        var notified = alreadyDelivered
        if catchUp {
            notified += await notifications.catchUp(
                reminders: snapshot.filter { !alreadyDelivered.contains($0.id) }, links: links, backgroundRunsAllowed: runsAllowed
            )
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
                store: store, calendarId: preferences.calendarId,
                style: CalendarEventStyle(
                    defaultAvailability: preferences.calendarAvailability, titlePrefix: preferences.calendarTitlePrefix
                )
            )
        }
        autoRunner.reconcile()
    }

    private var sessionScanGeneration = 0
    private var pendingExternal: (before: Set<String>, waitingBefore: Set<String>)?

    /// Off the main actor: it walks the process table.
    func refreshSessions() {
        Task { await refreshSessionsNow() }
    }

    /// Only the detail card of the main window reads `runningSessions`: scan the selected reminder's session, plus the
    /// one a resume waits for, not every open reminder's.
    private func refreshSessionsNow(waitingFor: String? = nil) async {
        var ids = Set([waitingFor].compactMap(\.self))
        let windowShown = NSApp.windows.contains { $0.identifier?.rawValue.contains(WindowID.main) == true && $0.isVisible }
        if windowShown, let selected = open.first(where: { $0.id == selection })?.sessionId {
            ids.insert(selected)
        }
        // #112: a scan that is no longer the latest must not overwrite a newer result.
        sessionScanGeneration += 1
        let generation = sessionScanGeneration
        // Our own background runs are not terminals: a run that ended during the scan still counts as ours.
        let ownBefore = autoRunner.runningSessions
        let scanned = ids
        let found: Set<String> = scanned.isEmpty ? [] : await Task.detached { SessionScanner().runningSessions(scanned) }.value
        guard generation == sessionScanGeneration else { return }
        let running = found.subtracting(ownBefore).subtracting(autoRunner.runningSessions)
        if running != runningSessions {
            runningSessions = running
        }
    }

    /// A reopened session starts behind a login shell: `claude` reaches the process table seconds after the spawn.
    func refreshSessions(until sessionId: String) {
        Task {
            for _ in 0 ..< 15 {
                await refreshSessionsNow(waitingFor: sessionId)
                if runningSessions.contains(sessionId) {
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: Toasts

    func showToast(_ message: String) {
        present(Toast(message: message, isError: false))
    }

    func showError(_ message: String) {
        present(Toast(message: message, isError: true))
    }

    func present(_ toast: Toast) {
        withAnimation(.easeOut(duration: 0.2)) { self.toast = toast }
        AccessibilityNotification.Announcement(toast.message).post()
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(toast.isError || toast.restores != nil ? 6 : 3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { self.toast = nil }
        }
    }
}
