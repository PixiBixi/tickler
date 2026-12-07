import Foundation

/// Which links a status fetch will ask about: a tool the user enabled and, for GitLab, a host glab is logged in to.
/// The trigger evaluator and the fetch must share it, or a link that never answers holds the others (#30).
public struct LiveReach: Equatable, Sendable {
    public let enabledTools: Set<ExternalTool>
    public let gitlabHosts: Set<String>

    public init(enabledTools: Set<ExternalTool>, gitlabHosts: Set<String>) {
        self.enabledTools = enabledTools
        self.gitlabHosts = gitlabHosts
    }

    public func canAsk(_ target: LiveTarget) -> Bool {
        guard enabledTools.contains(target.tool) else { return false }
        if case let .gitlabMR(host, _, _) = target {
            return gitlabHosts.contains(host)
        }
        return true
    }

    /// The tools some of `links` need that the user turned off, in a stable order.
    public func disabledTools(_ links: [ReminderLink]) -> [ExternalTool] {
        let needed = Set(links.compactMap { LiveTarget(link: $0)?.tool })
        return ExternalTool.allCases.filter { needed.contains($0) && !enabledTools.contains($0) }
    }
}
