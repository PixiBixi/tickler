import SwiftUI
import TicklerCore

/// What an event-driven reminder waits for, or why it fired. The live cards below show each link's state.
struct TriggerRow: View {
    @Environment(AppModel.self) private var model
    let reminder: Reminder

    var body: some View {
        if reminder.status == .open, let trigger = reminder.trigger {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Label("Waiting for: \(trigger)", systemImage: "hourglass")
                    Spacer()
                    Button("Stop Waiting") { model.setTrigger(reminder.id, nil) }
                        .buttonStyle(.link)
                        .help("Keep the reminder at its date, without the event")
                }
                // #30: a link of a disabled tool is never fetched, so say why the reminder may wait until its date.
                let disabled = disabledTools
                if !disabled.isEmpty {
                    Label(
                        "\(disabled) is off in Settings › Live Status: its links are not checked",
                        systemImage: "exclamationmark.triangle"
                    )
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        } else if reminder.status == .open, let reason = reminder.firedReason {
            Label(reason, systemImage: "bolt.fill")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var disabledTools: String {
        let trigger = reminder.parsedTrigger
        let links = model.links(of: reminder).filter { trigger?.supports($0.kind) == true }
        let reach = LiveReach(enabledTools: model.preferences.enabledTools, gitlabHosts: [])
        return reach.disabledTools(links).map(\.rawValue).joined(separator: ", ")
    }
}
