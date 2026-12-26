import SwiftUI
import TicklerCore

@main
struct TicklerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent()
                .environment(model)
        } label: {
            MenuBarLabel()
                .environment(model)
        }
        .menuBarExtraStyle(.window)

        Window("Tickler", id: WindowID.main) {
            MainWindow()
                .environment(model)
                .frame(minWidth: 1100, minHeight: 560)
        }
        // The traffic lights sit on the sidebar, as in the design: no title bar, no toolbar.
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Reminder") { model.showQuickAdd = true }
                    .keyboardShortcut("n")
            }
            CommandMenu("Reminder") {
                // A sheet hides the selected reminder: the shortcuts must not act on it from behind.
                let covered = model.showQuickAdd || model.showOnboarding
                Button("Resume Session") { model.resumeSelected() }
                    .keyboardShortcut("r")
                    .disabled(covered || model.selectedReminder?.canResume != true)
                Button("Mark Done") { model.markSelectedDone() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(covered || model.selectedReminder == nil)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

enum WindowID {
    static let main = "main"
}
