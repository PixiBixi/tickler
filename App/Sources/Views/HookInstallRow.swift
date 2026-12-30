import SwiftUI
import TicklerCore

/// The Claude Code SessionStart hook, the same entry `tickler hook install` writes.
struct HookInstallRow: View {
    let title: LocalizedStringKey
    var onChange: () -> Void = {}
    @State private var state = ClaudeHook.State.notInstalled
    @State private var error: String?
    @State private var command: String?
    @State private var loaded = false

    private var settings: URL { Self.settingsFile }

    private nonisolated static var settingsFile: URL {
        ClaudeHook.settingsFile(environment: ProcessInfo.processInfo.environment)
    }

    /// The app has no shell PATH: look where the cask and `make install` put the CLI.
    private nonisolated static func lookupCommand() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ClaudeHook.ticklerPath(environment: ["PATH": "/opt/homebrew/bin:/usr/local/bin:\(home)/.local/bin"])
            .map(ClaudeHook.command(ticklerPath:))
    }

    /// The state the row shows, for the Settings overview.
    nonisolated static func currentState() -> ClaudeHook.State {
        ClaudeHook.state(settings: settingsFile, command: lookupCommand() ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text(verbatim: settings.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                Label(statusText, systemImage: state == .upToDate ? "checkmark.seal.fill" : "circle.dashed")
                    .foregroundStyle(state == .upToDate ? .green : (state == .notInstalled ? .secondary : .orange))
                if state != .upToDate {
                    Button(state == .notInstalled ? "Install Hook" : "Update Hook", action: install)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(command == nil)
                }
            }
            if loaded, command == nil {
                Text("Install the tickler command first.").font(.system(size: 11.5)).foregroundStyle(.orange)
            }
            if let error {
                Text(verbatim: error).font(.system(size: 11.5)).foregroundStyle(.orange)
            }
        }
        .onAppear(perform: refresh)
    }

    private var statusText: LocalizedStringKey {
        switch state {
        case .notInstalled: "Not installed"
        case .outdated: "Installed, with another path"
        case .upToDate: "Installed"
        }
    }

    private func refresh() {
        command = Self.lookupCommand()
        loaded = true
        state = ClaudeHook.state(settings: settings, command: command ?? "")
    }

    private func install() {
        guard let command else { return }
        do {
            try ClaudeHook.install(settings: settings, command: command)
            error = nil
        } catch {
            self.error = String(describing: error)
        }
        refresh()
        onChange()
    }
}
