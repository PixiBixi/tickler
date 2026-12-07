import AppKit
import TicklerCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_: Notification) {
        terminationSignal = Self.quitOnSIGTERM()
        MainActor.assumeIsolated {
            AppModel.shared.preferences.applyAppearance()
            AppModel.shared.start()
            // Opened by the user: show the window. Started at login: stay in the menu bar.
            if !Self.launchedAtLogin() {
                AppModel.shared.showMainWindow()
            }
            #if DEBUG
                DebugSnapshot.scheduleIfRequested()
                DemoDriver.startIfRequested()
            #endif
        }
    }

    /// #90: `pkill` (as in `make dev`) sends SIGTERM, which kills the app without `applicationShouldTerminate`
    /// and leaves its background runs going. Route it through a normal quit.
    private static func quitOnSIGTERM() -> DispatchSourceSignal {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            MainActor.assumeIsolated { NSApp.terminate(nil) }
        }
        source.resume()
        return source
    }

    private static func launchedAtLogin() -> Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// `tickler://open/<id>` from calendar events, `tickler://view/<filter>` from the session start hook.
    func application(_: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls where url.scheme == Tickler.urlScheme {
                AppModel.shared.open(url)
            }
        }
    }

    /// Opening the app again (Finder, Spotlight, `open`) shows the window: the menu bar icon can be hidden by the notch.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        MainActor.assumeIsolated {
            AppModel.shared.showMainWindow()
        }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
        false
    }

    /// #90: a background `claude -p` must not outlive the app. Quit waits for `stopAll`, which is bounded.
    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            let runner = AppModel.shared.autoRunner
            // A second quit (SIGTERM again) while stopping waits for the first reply.
            if runner.terminating {
                return .terminateLater
            }
            guard !runner.running.isEmpty else { return .terminateNow }
            Task { @MainActor in
                await runner.stopAll()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
    }
}
