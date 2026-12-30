import AppKit
import Foundation
import TicklerCore

@MainActor
extension AppModel {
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

    private static func looksLikeReminderId(_ id: String) -> Bool {
        id.count <= 32 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    /// `tickler://open/<id>` reveals a reminder, `tickler://view/<filter>` opens the window on a sidebar view.
    func open(_ url: URL) {
        guard url.scheme == Tickler.urlScheme else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch (url.host(), parts.first) {
        case let ("open", id?):
            // Any page or calendar invitation can carry this link: an id that cannot be one is refused, and never shown back.
            guard Self.looksLikeReminderId(id) else {
                showError(String(localized: "This link does not point to a reminder."))
                return
            }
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
            self.present(Toast(message: String(localized: "Reminder deleted"), isError: false, restores: id))
            return nil
        }
        if selection == id {
            selection = nil
        }
    }

    /// The Undo of the delete toast: the reminder comes back as it was, open or done, and is selected again.
    func undoDelete() {
        guard let id = toast?.restores else { return }
        // A second click must not restore twice.
        toast?.restores = nil
        perform {
            try $0.restore(id)
            self.selection = id
            return String(localized: "Reminder restored")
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
        openInBrowser(link.url)
    }

    func openInBrowser(_ raw: String) {
        guard let url = LinkExtractor.webURL(raw) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Plumbing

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
