import Foundation
import os
import TicklerCore

private let scheduleLog = Logger(subsystem: "io.github.pixibixi.tickler", category: "schedule")

@MainActor
extension AppModel {
    // MARK: Scheduling

    private static let busyRefreshSeconds: TimeInterval = 15 * 60

    /// Launch, wake, `EKEventStoreChanged` and a new calendar selection ask for a fresh busy copy on the next run.
    func markBusyDirty() {
        busyInvalidation.invalidate()
        requestReconcile()
    }

    /// `EKEventStoreChanged` fires for every calendar edit, our own event writes included. With no busy calendar chosen
    /// the planner reads none of it, and the mirror only follows the reminders: nothing to redo.
    func calendarStoreChanged() {
        guard lastBusyIds?.isEmpty != true else { return }
        markBusyDirty()
    }

    /// Replans before the notification step; `open` is reloaded when moves were written so notifications use new dates.
    /// #104: a failing step is logged and shown once, or planning stops with no trace while the CLI shows stale placements.
    func runScheduler(store: ReminderStore) async {
        let schedule: WorkSchedule
        do {
            schedule = try store.schedule()
        } catch {
            return reportScheduler(logged("read the work schedule", error))
        }
        var failure: String?
        let read = busyInvalidation.begin()
        let dirty = busyInvalidation.isDirty || lastBusyIds != schedule.busyCalendarIds
        let wroteBusy: Bool
        do {
            wroteBusy = try await refreshBusy(store: store, schedule: schedule, dirty: dirty)
        } catch {
            failure = logged("save the busy times", error)
            wroteBusy = false
        }
        // Still dirty only when access exists but the write failed; without access there is nothing to retry.
        busyInvalidation.finish(read, stillDirty: dirty && !wroteBusy && calendarSync.hasAccess && !isDemo)
        lastBusyIds = schedule.busyCalendarIds
        let cause = pendingScheduleCause ?? (dirty ? .calendar : .routine)
        pendingScheduleCause = nil
        let created = pendingNewReminderId
        pendingNewReminderId = nil
        let calendar = calendar
        // Off the main actor: a replan that cannot reuse the last stamp walks every open reminder.
        let run = Task.detached {
            Result {
                try ScheduleRunner.run(
                    store: store, now: Date(), calendar: calendar, cause: cause, touched: created, touchedIsNew: created != nil,
                    freshBusy: wroteBusy
                )
            }
        }
        switch await run.value {
        case let .success(outcome):
            reportScheduler(failure)
            if !outcome.moves.isEmpty {
                reload()
            }
            await notifyNewConflicts(outcome.conflicts, store: store)
        case let .failure(error):
            reportScheduler(failure ?? logged("replan", error))
        }
    }

    private func logged(_ step: String, _ error: Error) -> String {
        scheduleLog.error("Could not \(step, privacy: .public): \(String(describing: error), privacy: .public)")
        return String(describing: error)
    }

    private func reportScheduler(_ failure: String?) {
        if let message = schedulerFailures.pass(failure) {
            showError(String(localized: "Planning stopped: \(message)"))
        }
    }

    /// No chosen calendar is a real empty copy, written whatever the access. Chosen calendars that cannot be read write
    /// nothing, so the CLI sees the copy age instead of "no meetings".
    private func refreshBusy(store: ReminderStore, schedule: WorkSchedule, dirty: Bool) async throws -> Bool {
        let ids = schedule.busyCalendarIds
        guard !isDemo, ids.isEmpty || calendarSync.hasAccess else { return false }
        let now = Date()
        let age = (try? store.busySnapshotAt()).flatMap(\.self).map { now.timeIntervalSince($0) }
        guard dirty || age.map({ $0 > Self.busyRefreshSeconds }) != false else { return false }
        var intervals: [DateInterval] = []
        if !ids.isEmpty {
            let horizon = WorkingTime(schedule: schedule, calendar: calendar).addingWorkingDays(30, to: now)
            let end = horizon ?? now.addingTimeInterval(60 * 86400)
            let read = await calendarSync.busyIntervals(
                calendarIds: ids, from: calendar.startOfDay(for: now), to: end, store: store, mirrorCalendarId: preferences.calendarId
            )
            guard let read else { return false }
            intervals = read
        }
        // Unchanged intervals only restamp the age, and the replan then reuses the last stamp.
        try store.replaceBusy(intervals, at: now)
        return true
    }

    private func notifyNewConflicts(_ conflicts: [ScheduleConflict], store: ReminderStore) async {
        guard !conflicts.isEmpty, let fresh = try? store.recordConflicts(conflicts, at: Date()), !fresh.isEmpty else { return }
        let byId = Dictionary(open.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        await notifications.notifyConflicts(fresh, reminders: byId)
    }
}
