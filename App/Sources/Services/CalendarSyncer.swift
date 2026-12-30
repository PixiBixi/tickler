import EventKit
import Foundation
import TicklerCore

/// The calendar sync's EventKit and SQLite work, off the main actor on its own event store (#25).
/// Its callers run from `AppModel.requestReconcile`, which already allows one run at a time.
actor CalendarSyncer {
    typealias Status = CalendarService.Status

    /// Never the main actor's store: EventKit objects cannot cross actors. Created on first use.
    private var eventStore: EKEventStore?

    func reconcile(store: ReminderStore, calendarId: String?, style: CalendarEventStyle, hasAccess: Bool) -> Status {
        do {
            guard let calendarId else {
                try removeAll(store: store, hasAccess: hasAccess)
                return .disabled
            }
            guard hasAccess else { return .needsAccess }
            let events = currentStore()
            guard let calendar = events.calendar(withIdentifier: calendarId) else { throw CalendarSyncError.calendarGone }
            let reminders = try store.syncCandidates()
            let links = try store.links(for: reminders.map(\.id))
            let mappings = try store.calendarMappings()
            let actions = CalendarPlanner.plan(
                reminders: reminders, links: links, mappings: mappings, calendarId: calendarId,
                defaultAvailability: style.defaultAvailability, titlePrefix: style.titlePrefix, now: Date()
            )
            let context = SyncContext(
                links: links, style: style, mappedCalendarIds: Set(mappings.map(\.calendarId))
            )
            let failures = try apply(actions, calendar: calendar, calendarId: calendarId, context: context, store: store)
            if let first = failures.first {
                return .failed(String(localized: "\(failures.count) calendar events could not be written: \(first)"))
            }
            return .synced(Date())
        } catch {
            eventStore?.reset()
            return .failed(error.localizedDescription)
        }
    }

    /// #25: one commit for the whole run. A failed commit wrote nothing: the run is replayed with one commit per event,
    /// so one event that cannot be written does not block the others. Mappings are saved only once events are committed.
    private func apply(
        _ actions: [CalendarAction], calendar: EKCalendar, calendarId: String, context: SyncContext, store: ReminderStore
    ) throws -> [String] {
        guard !actions.isEmpty else { return [] }
        let events = currentStore()
        var pass = SyncPass(eventStore: events, calendar: calendar, context: context, commitEach: false)
        pass.run(actions)
        do {
            try events.commit()
        } catch {
            events.reset()
            // The reset invalidates every fetched object, the calendar included.
            guard let refetched = events.calendar(withIdentifier: calendarId) else { throw CalendarSyncError.calendarGone }
            pass = SyncPass(eventStore: events, calendar: refetched, context: context, commitEach: true)
            pass.run(actions)
        }
        try store.updateMappings(saving: pass.mappings, deleting: pass.unmapped)
        return pass.failures
    }

    /// Start and end only: no event text and no `EKEvent` leaves the actor.
    /// Skips all-day, free, declined and Tickler's own events. Nil too when the mappings cannot be read: without them
    /// the mirrored events would count as meetings and the planner would move reminders away from themselves.
    func busyIntervals(
        calendarIds: [String], from start: Date, to end: Date, store: ReminderStore, mirrorCalendarId: String?
    ) -> [DateInterval]? {
        let events = currentStore()
        let chosen = calendarIds.compactMap { events.calendar(withIdentifier: $0) }
        guard !chosen.isEmpty, let mappings = try? store.calendarMappings() else { return nil }
        let mapped = Set(mappings.map(\.reminderId))
        let predicate = events.predicateForEvents(withStart: start, end: end, calendars: chosen)
        return events.events(matching: predicate).compactMap { event in
            guard Self.blocksTime(event), !Self.isOwn(event, mirrorCalendarId: mirrorCalendarId, mapped: mapped) else { return nil }
            return event.endDate > event.startDate ? DateInterval(start: event.startDate, end: event.endDate) : nil
        }
    }

    private static func blocksTime(_ event: EKEvent) -> Bool {
        if event.isAllDay || event.availability == .free || event.status == .canceled {
            return false
        }
        return event.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined
    }

    /// The marker is text anyone can put in an invitation: an event is Tickler's only in the mirror calendar or when
    /// its reminder is mapped. Do NOT trust the marker alone, a foreign meeting would vanish from the busy times.
    private static func isOwn(_ event: EKEvent, mirrorCalendarId: String?, mapped: Set<String>) -> Bool {
        guard let id = CalendarMarker.reminderId(url: event.url, notes: event.notes) else { return false }
        return mapped.contains(id) || (mirrorCalendarId != nil && event.calendar?.calendarIdentifier == mirrorCalendarId)
    }

    /// #81: mappings are dropped only once their events are removed. Without access they are kept, and so on a failed
    /// removal (it throws first): the next run with access, after every reload, removes the events. Do NOT drop them early.
    private func removeAll(store: ReminderStore, hasAccess: Bool) throws {
        guard hasAccess else { return }
        let mappings = try store.calendarMappings()
        guard !mappings.isEmpty else { return }
        let events = currentStore()
        for mapping in mappings {
            if let event = events.event(withIdentifier: mapping.eventIdentifier) {
                try events.remove(event, span: .thisEvent, commit: false)
            }
        }
        try events.commit()
        try store.updateMappings(saving: [], deleting: mappings.map(\.reminderId))
    }

    private func currentStore() -> EKEventStore {
        if let eventStore {
            return eventStore
        }
        let created = EKEventStore()
        eventStore = created
        return created
    }
}

private enum CalendarSyncError: LocalizedError {
    case calendarGone

    var errorDescription: String? {
        String(localized: "The chosen calendar no longer exists. Pick another one in Settings.")
    }
}

/// The Settings choices baked into every event: a change to one rewrites the events.
struct CalendarEventStyle: Sendable {
    let defaultAvailability: Reminder.Availability
    let titlePrefix: String
}

/// What every written event needs besides its reminder.
private struct SyncContext {
    let links: [String: [ReminderLink]]
    let style: CalendarEventStyle
    /// The calendars the stored mappings were written to, the previous mirror calendars among them.
    let mappedCalendarIds: Set<String>
}

/// One pass over the planned actions. Each marker index is one query, built on first use and reused by every action (#25).
private final class SyncPass {
    private let eventStore: EKEventStore
    private let calendar: EKCalendar
    private let context: SyncContext
    private let commitEach: Bool
    private lazy var inCalendar = index(calendars: [calendar])
    /// For a stale delete: only where Tickler wrote. A marker found in any other calendar may be a foreign event.
    private lazy var whereWeWrote = index(calendars: writtenCalendars())
    /// Each saved event with its mapping, whose identifier and calendar are filled in after the commit.
    private var written: [(event: EKEvent, mapping: CalendarMapping)] = []
    private(set) var unmapped: [String] = []
    private(set) var failures: [String] = []

    init(eventStore: EKEventStore, calendar: EKCalendar, context: SyncContext, commitEach: Bool) {
        self.eventStore = eventStore
        self.calendar = calendar
        self.context = context
        self.commitEach = commitEach
    }

    /// Read after the commit: the event identifier is only reliable once committed. A missing one is found again by its marker.
    var mappings: [CalendarMapping] {
        written.compactMap { event, mapping in
            guard let identifier = event.eventIdentifier, let calendar = event.calendar else { return nil }
            var mapping = mapping
            mapping.eventIdentifier = identifier
            mapping.calendarId = calendar.calendarIdentifier
            return mapping
        }
    }

    func run(_ actions: [CalendarAction]) {
        for action in actions {
            do {
                try apply(action)
            } catch {
                failures.append(error.localizedDescription)
            }
        }
    }

    private func apply(_ action: CalendarAction) throws {
        switch action {
        case let .create(reminder, hash):
            // A previous run may have saved the event and failed before recording it: reuse it rather than duplicate it.
            try write(inCalendar[reminder.id] ?? EKEvent(eventStore: eventStore), reminder: reminder, hash: hash)
        case let .update(reminder, eventIdentifier, hash):
            // An event deleted by hand comes back only because the reminder itself changed.
            let event = eventStore.event(withIdentifier: eventIdentifier) ?? inCalendar[reminder.id] ?? EKEvent(eventStore: eventStore)
            try write(event, reminder: reminder, hash: hash)
        case let .delete(eventIdentifier, reminderId):
            // #25: the mapping goes even when the removal fails (read-only calendar), or every run would scan for it again.
            unmapped.append(reminderId)
            if let event = eventStore.event(withIdentifier: eventIdentifier) ?? whereWeWrote[reminderId] {
                try eventStore.remove(event, span: .thisEvent, commit: commitEach)
            }
        }
    }

    private func write(_ event: EKEvent, reminder: Reminder, hash: String) throws {
        if event.calendar == nil {
            event.calendar = calendar
        }
        fill(event, reminder: reminder, links: context.links[reminder.id] ?? [])
        try eventStore.save(event, span: .thisEvent, commit: commitEach)
        written.append((event, CalendarMapping(reminderId: reminder.id, eventIdentifier: "", calendarId: "", syncedHash: hash)))
    }

    private func writtenCalendars() -> [EKCalendar] {
        let others = context.mappedCalendarIds.subtracting([calendar.calendarIdentifier])
        return [calendar] + others.compactMap { eventStore.calendar(withIdentifier: $0) }
    }

    /// The events carrying a marker in the search window of `calendars`.
    private func index(calendars: [EKCalendar]) -> [String: EKEvent] {
        let window = CalendarPlanner.searchWindow(now: Date())
        let predicate = eventStore.predicateForEvents(withStart: window.start, end: window.end, calendars: calendars)
        return CalendarMarker.index(eventStore.events(matching: predicate)) { ($0.url, $0.notes) }
    }

    private func fill(_ event: EKEvent, reminder: Reminder, links: [ReminderLink]) {
        event.title = CalendarPlanner.eventTitle(reminder, prefix: context.style.titlePrefix)
        event.startDate = reminder.dueAt
        event.endDate = reminder.dueAt.addingTimeInterval(Double(reminder.durationMinutes) * 60)
        event.availability = (reminder.availability ?? context.style.defaultAvailability) == .busy ? .busy : .free
        event.alarms = nil
        event.url = URL(string: CalendarMarker.link(for: reminder.id))
        event.notes = CalendarMarker.notes(for: reminder, links: links)
    }
}
