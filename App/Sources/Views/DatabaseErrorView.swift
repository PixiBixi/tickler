import AppKit
import SwiftUI
import TicklerCore

/// #91: without a store nothing loads or notifies; an empty list would read as "nothing planned".
struct DatabaseErrorView: View {
    let error: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Tickler could not open its database", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.red)
            Text("No reminder is shown and no notification is scheduled. Fix or move the file, then quit and reopen Tickler.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: error)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(6)
                .fixedSize(horizontal: false, vertical: true)
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: TicklerDatabase.defaultPath())])
            }
            .buttonStyle(.link)
            .font(.system(size: 12))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
