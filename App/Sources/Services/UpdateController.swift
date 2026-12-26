import AppKit
import TicklerCore

/// Looks for a newer release once a day and starts `tickler upgrade --relaunch` on a Homebrew install.
@MainActor
@Observable
final class UpdateController {
    static let pollInterval: TimeInterval = 3600

    private(set) var available: UpdateCheck?
    private(set) var installing = false
    private(set) var lastChecked: Date?
    private(set) var checking = false
    /// Computed once: a dev build outside /Applications is never on the Homebrew channel.
    let channel = InstallChannel.detect(bundlePath: Bundle.main.bundlePath)

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var process: Process?

    private var environment: [String: String] {
        ProcessInfo.processInfo.environment
    }

    private var logURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Tickler/upgrade.log")
    }

    func start() {
        let model = AppModel.shared
        guard !model.isDemo else { return }
        refreshFromCache()
        Task { await showLastResult() }
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.updates.wake() }
        }
        timer?.tolerance = Self.pollInterval / 10
        if model.preferences.checkForUpdates {
            Task { await checkNow() }
        }
    }

    func wake() {
        let model = AppModel.shared
        guard !model.isDemo, model.preferences.checkForUpdates else { return }
        if UpdateSchedule.isDue(lastChecked: UpdateFiles.readCheck(environment: environment)?.checkedAt, now: Date()) {
            Task { await checkNow() }
        }
    }

    func checkNow() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        let checker = UpdateChecker(fetcher: URLSessionFetcher(), now: { Date() })
        guard let check = await checker.check(channel: channel) else { return }
        try? UpdateFiles.writeCheck(check, environment: environment)
        refreshFromCache()
        guard check.updateAvailable else { return }
        let version = check.latest.description
        if defaults.string(forKey: "notifiedUpdateVersion") != version,
           await AppModel.shared.notifications.announceUpdate(check.latest)
        {
            defaults.set(version, forKey: "notifiedUpdateVersion")
        }
        let lastResult = UpdateFiles.readResult(environment: environment)
        if AppModel.shared.preferences.installUpdatesAutomatically, channel == .homebrew,
           UpdateSchedule.shouldAutoInstall(available: check.latest, lastResult: lastResult, now: Date())
        {
            install()
        }
    }

    func install() {
        guard let check = available else { return }
        guard channel == .homebrew, let prefix = InstallChannel.brewPrefix() else {
            NSWorkspace.shared.open(UpdateChecker.releasePage(check.latest))
            return
        }
        guard !installing else { return }
        do {
            let log = try openLog()
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "\(prefix)/bin/tickler")
            process.arguments = ["upgrade", "--relaunch"]
            // No pipe: a pipe whose reader died would kill brew with SIGPIPE when the app quits.
            process.standardOutput = log
            process.standardError = log
            process.standardInput = FileHandle.nullDevice
            process.terminationHandler = { _ in
                Task { @MainActor in
                    AppModel.shared.updates.installing = false
                    AppModel.shared.updates.process = nil
                    // Still here: the upgrade failed before it quit the app, so no restart will show the result.
                    await AppModel.shared.updates.showLastResult()
                }
            }
            installing = true
            self.process = process
            try process.run()
        } catch {
            installing = false
            process = nil
            AppModel.shared.showError(String(localized: "Could not start the update."))
        }
    }

    /// The default action of an update banner.
    func handleBanner(version: String?, openLog: Bool) {
        if openLog {
            NSWorkspace.shared.open(logURL)
        } else if version != nil {
            install()
        }
    }

    private func refreshFromCache() {
        let cached = UpdateFiles.readCheck(environment: environment)
        lastChecked = cached?.checkedAt
        available = cached.flatMap { $0.updateAvailable ? $0 : nil }
    }

    private func openLog() throws -> FileHandle {
        let folder = logURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: logURL)
        try handle.seekToEnd()
        return handle
    }

    private func showLastResult() async {
        guard let result = UpdateFiles.readResult(environment: environment) else { return }
        let stamp = result.finishedAt.timeIntervalSince1970
        guard defaults.object(forKey: "lastShownUpgradeResult") as? Double != stamp else { return }
        defaults.set(stamp, forKey: "lastShownUpgradeResult")
        await AppModel.shared.notifications.announceUpgrade(result)
    }
}
