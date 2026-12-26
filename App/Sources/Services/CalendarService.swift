import AppKit
import EventKit
import Foundation
import TicklerCore

/// Mirrors reminders into one calendar, one way. The store stays the source of truth.
@MainActor
@Observable
final class CalendarService {
    enum Status: Equatable, Sendable {
        case disabled
        case needsAccess
        case synced(Date)
        case failed(String)
    }

    private let eventStore = EKEventStore()
    private let syncer = CalendarSyncer()
    private(set) var status: Status = .disabled
    private(set) var calendars: [EKCalendar] = []
    /// Every event calendar, read-only ones included: the planner only reads their busy times.
    private(set) var busyCandidates: [EKCalendar] = []

    /// Stored rather than computed: EventKit's status is not observable, and Settings must switch once access is granted.
    private(set) var hasAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess

    func prepare(calendarId: String?) async {
        guard calendarId != nil else {
            status = .disabled
            return
        }
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            _ = await requestAccess()
        }
        loadCalendars()
    }

    /// Asked once by macOS; refused or write-only access can only be changed in System Settings.
    func requestOrOpenSettings() async {
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            _ = await requestAccess()
        } else if !hasAccess, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
        loadCalendars()
    }

    var isRefused: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        return status != .notDetermined && status != .fullAccess
    }

    func requestAccess() async -> Bool {
        // Completion form: the async one sends the main-actor store across isolation, an error before Swift 6.3.
        // @Sendable: EventKit calls back on its XPC queue, a main-actor closure would trap there. Do NOT remove.
        let granted = await withCheckedContinuation { continuation in
            eventStore.requestFullAccessToEvents { @Sendable granted, _ in continuation.resume(returning: granted) }
        }
        AppModel.shared.bringToFront()
        loadCalendars()
        return granted
    }

    /// #106: read at each sync, not only at launch and activation. Access revoked while the app stays in the background
    /// otherwise reads as a deleted calendar, and the busy read is retried every minute.
    func refreshAccess() {
        if (EKEventStore.authorizationStatus(for: .event) == .fullAccess) != hasAccess {
            loadCalendars()
        }
    }

    func loadCalendars() {
        hasAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        guard hasAccess else {
            calendars = []
            busyCandidates = []
            return
        }
        busyCandidates = eventStore.calendars(for: .event)
            .sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
        calendars = busyCandidates.filter(\.allowsContentModifications)
    }

    /// Called on `EKEventStoreChanged`, which also fires for our own event writes: the caller must converge.
    @ObservationIgnored private var storeObserver: NSObjectProtocol?

    func observeChanges(_ onChange: @escaping @MainActor () -> Void) {
        storeObserver.map { NotificationCenter.default.removeObserver($0) }
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: eventStore, queue: .main
        ) { _ in
            Task { @MainActor in onChange() }
        }
    }

    /// Nil when there is no access or none of the chosen calendars resolves: unknown, not "no meetings".
    /// The EventKit query runs on `CalendarSyncer`, off the main actor.
    func busyIntervals(
        calendarIds: [String], from start: Date, to end: Date, store: ReminderStore, mirrorCalendarId: String?
    ) async -> [DateInterval]? {
        refreshAccess()
        guard hasAccess else { return nil }
        return await syncer.busyIntervals(
            calendarIds: calendarIds, from: start, to: end, store: store, mirrorCalendarId: mirrorCalendarId
        )
    }

    /// #25: the EventKit and SQLite work runs on `CalendarSyncer`, only the status comes back to the main actor.
    func reconcile(store: ReminderStore, calendarId: String?, defaultAvailability: Reminder.Availability) async {
        refreshAccess()
        status = await syncer.reconcile(
            store: store, calendarId: calendarId, defaultAvailability: defaultAvailability, hasAccess: hasAccess
        )
    }
}
