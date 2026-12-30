import Foundation
import TicklerCore

/// Open MRs, PRs and issues no reminder follows yet, kept in memory; only the ignored URLs are stored.
@MainActor
@Observable
final class SuggestionStore {
    static let interval: TimeInterval = 1800
    /// The first fetch after launch: the login shell tools may not answer right away.
    static let firstFetch: Duration = .seconds(60)

    private var items: [SuggestionSource: [SuggestionItem]] = [:]
    private var dismissed: Set<String> = []
    private var timer: Timer?
    private var refreshing = false
    /// Its own runner: a failing list must not pause the shell fallback of the status cards.
    private let runner = AppToolRunner(environment: JiraToken.environment(for:))

    var plan: SuggestionPlan {
        let model = AppModel.shared
        let preferences = model.preferences
        guard preferences.showSuggestions else { return SuggestionPlan() }
        let fetched = items.filter { preferences.enabledTools.contains($0.key.tool) }.values.flatMap(\.self)
        return SuggestionPlanner.plan(
            items: fetched, openLinks: model.open.flatMap { model.links(of: $0) }, dismissed: dismissed, now: model.now
        )
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.suggestions.refresh() }
        }
        timer?.tolerance = Self.interval / 10
        Task {
            try? await Task.sleep(for: Self.firstFetch)
            refresh()
        }
    }

    /// One pass at a time. A list that fails keeps what it answered last.
    func refresh() {
        let model = AppModel.shared
        guard !refreshing, !model.isDemo, model.preferences.showSuggestions, let store = model.store else { return }
        do {
            dismissed = try store.dismissedSuggestions()
        } catch {
            model.showError(String(describing: error))
            return
        }
        let installed = model.preferences.enabledTools.filter { ToolCheck.locate($0) != nil }
        let sources = SuggestionFetcher.sources(tools: installed, gitlabHosts: GitLabHosts.current(), jiraHost: JiraServer.rootHost())
        items = items.filter { sources.contains($0.key) }
        guard !sources.isEmpty else { return }
        refreshing = true
        let fetcher = SuggestionFetcher(runner: runner)
        Task {
            // BoundedTasks, not a TaskGroup: see `LiveStatusStore.fetchNow`.
            let results = await BoundedTasks.map(sources, limit: LiveStatusStore.fetchesInFlight) { source in
                try? await (source, fetcher.fetch(source))
            }
            for case let (source, fetched)? in results {
                items[source] = fetched
            }
            refreshing = false
        }
    }

    /// Drops what was fetched when the user turns suggestions off, and fetches again when they come back.
    func enabledChanged() {
        if AppModel.shared.preferences.showSuggestions {
            refresh()
        } else {
            items = [:]
        }
    }

    func ignore(_ suggestions: [Suggestion]) {
        let model = AppModel.shared
        let urls = suggestions.map(\.item.url)
        do {
            try model.store?.dismissSuggestions(urls)
            dismissed.formUnion(urls)
        } catch {
            model.showError(String(describing: error))
        }
    }
}
