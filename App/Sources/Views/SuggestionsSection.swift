import SwiftUI
import TicklerCore

/// The top of the reminder list: open work no reminder follows. Its rows are not selectable.
struct SuggestionsSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage("suggestionsExpanded") private var expanded = true
    /// Not stored: each launch starts short, so the reminders stay in sight.
    @State private var showsAll = false
    let plan: SuggestionPlan

    private static let shortCount = 5

    var body: some View {
        Section {
            if expanded {
                ForEach(showsAll ? plan.suggestions : Array(plan.suggestions.prefix(Self.shortCount))) { suggestion in
                    SuggestionRow(suggestion: suggestion).selectionDisabled()
                }
                if plan.suggestions.count > Self.shortCount {
                    moreRow.selectionDisabled()
                }
                ForEach(plan.stale) { summary in
                    StaleRow(summary: summary).selectionDisabled()
                }
            }
        } header: {
            header
        }
    }

    private var moreRow: some View {
        Button { showsAll.toggle() } label: {
            Text(showsAll ? String(localized: "Show Less") : String(localized: "Show \(plan.suggestions.count - Self.shortCount) more"))
                .font(.system(size: 11, weight: .medium))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 4) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold))
                    Text("Suggestions")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
            Spacer()
            if !plan.suggestions.isEmpty {
                Button("Ignore All") { model.suggestions.ignore(plan.suggestions) }
                    .buttonStyle(.borderless)
                Text("\(plan.suggestions.count)").monospacedDigit()
            }
        }
        .foregroundStyle(.secondary)
    }
}

private struct SuggestionRow: View {
    @Environment(AppModel.self) private var model
    let suggestion: Suggestion

    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            // A sibling of Add and Ignore, not their parent: their clicks never open the browser.
            Button { model.openInBrowser(suggestion.item.url) } label: { content }
                .buttonStyle(.plain)
                .help("Open in browser")
                .accessibilityHint(Text("Open in browser"))
            Button("Add") { model.add(suggestion) }
            Button("Ignore") { model.suggestions.ignore([suggestion]) }
        }
        .controlSize(.small)
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(hovering ? Color.primary.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, -6)
        .onHover { hovering = $0 }
    }

    private var content: some View {
        let item = suggestion.item
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            LinkBadge(kind: kind)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.title).font(.system(size: 13)).lineLimit(2)
                HStack(spacing: 6) {
                    Text(verbatim: item.target.reference).fontWeight(.medium)
                    Text(kindName)
                    Text(Format.relative(item.updatedAt, now: model.now))
                    if suggestion.stalled {
                        stalledBadge
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 6)
        }
        .contentShape(Rectangle())
    }

    private var stalledBadge: some View {
        Text("Stalled")
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Theme.verdictWatch)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Theme.verdictWatch.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
    }

    private var kind: LinkKind {
        switch suggestion.item.target {
        case .gitlabMR: .gitlabMR
        case .jira: .jira
        case .githubPR: .githubPR
        }
    }

    private var kindName: LocalizedStringKey {
        switch suggestion.item.kind {
        case .review: "To review"
        case .authored: "Yours"
        case .assigned: "Assigned"
        }
    }
}

/// Opens the web list of the items too old to suggest.
private struct StaleRow: View {
    @Environment(AppModel.self) private var model
    let summary: StaleSummary

    var body: some View {
        if let url = summary.url {
            Button { model.openInBrowser(url.absoluteString) } label: {
                HStack(spacing: 4) {
                    text
                    Image(systemName: "arrow.up.right")
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .font(.system(size: 11))
        } else {
            text.font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }

    private var text: Text {
        switch summary.tool {
        case .glab: Text("\(summary.count) open MRs with no activity for more than 14 days")
        case .gh: Text("\(summary.count) open PRs with no activity for more than 14 days")
        case .jira: Text("\(summary.count) Jira issues in progress with no activity for more than 14 days")
        }
    }
}
