import Foundation

public enum TriggerOutcome: Equatable, Sendable {
    case waiting
    case fired(reason: String)
}

/// Pure: whether the live state of a reminder's links satisfies its trigger. `statuses` is keyed by link URL; missing means unknown.
public enum TriggerEvaluator {
    /// `reach` is what the fetch asks about; nil counts every link a tool could answer.
    public static func evaluate(
        _ trigger: Trigger,
        links: [ReminderLink],
        statuses: [String: LiveStatus],
        reach: LiveReach? = nil
    ) -> TriggerOutcome {
        // A link no tool can be asked about never gets a status: counting it would wait until the deadline.
        let reasons = links
            .filter { link in
                guard trigger.supports(link.kind), let target = LiveTarget(link: link) else { return false }
                return reach?.canAsk(target) ?? true
            }
            .map { link in statuses[link.url].flatMap { reason(trigger, $0, link: link) } }
        guard !reasons.isEmpty else { return .waiting }
        // A failure anywhere is news; every other trigger waits for all of its links.
        if trigger == .pipelineFailed {
            let failures = reasons.compactMap(\.self)
            return failures.isEmpty ? .waiting : .fired(reason: failures.joined(separator: ", "))
        }
        guard reasons.allSatisfy({ $0 != nil }) else { return .waiting }
        return .fired(reason: reasons.compactMap(\.self).joined(separator: ", "))
    }

    /// Why this status satisfies the trigger, nil when it does not.
    /// The reason is the resume message sent to Claude: numbers and keys come from the validated link, never from
    /// the response (#110).
    static func reason(_ trigger: Trigger, _ status: LiveStatus, link: ReminderLink) -> String? {
        switch (status, LiveTarget(link: link)) {
        case let (.mergeRequest(mr), .gitlabMR(_, _, iid)?): mergeRequestReason(trigger, mr, name: "MR !\(iid)")
        case let (.pullRequest(pr), .githubPR(_, _, number)?): pullRequestReason(trigger, pr, name: "PR #\(number)")
        case let (.ticket(ticket), .jira(_, key)?): ticketReason(trigger, ticket, key: key)
        default: nil
        }
    }

    private static func mergeRequestReason(_ trigger: Trigger, _ mr: MergeRequestStatus, name: String) -> String? {
        if mr.state == "merged" {
            return "\(name) merged"
        }
        // GitLab locks an MR while it merges: no verdict yet, the next poll sees it merged.
        if mr.state == "locked" {
            return nil
        }
        // Closed: the awaited event can no longer happen, so say it now rather than at the deadline.
        if mr.state != "opened" {
            return "\(name) closed without merge"
        }
        switch trigger {
        case .pipelineGreen: return mr.pipeline == .success ? "\(name) pipeline passed" : nil
        case .pipelineFailed: return mr.pipeline == .failed ? "\(name) pipeline failed" : nil
        case .approved: return isApproved(mr) ? "\(name) approved" : nil
        case .merged, .jiraDone, .jiraStatus: return nil
        }
    }

    /// Approval rules (code owners, a required group) decide, not the raw count: two approvals from outside the
    /// required group leave `approvals_left` at 1. At least one approval either way, so a project without rules still waits.
    private static func isApproved(_ mr: MergeRequestStatus) -> Bool {
        let rulesMet = mr.approvalsLeft.map { $0 == 0 } ?? (mr.approvalsGiven >= mr.approvalsRequired)
        return rulesMet && mr.approvalsGiven >= 1
    }

    private static func pullRequestReason(_ trigger: Trigger, _ pr: PullRequestStatus, name: String) -> String? {
        if pr.state == "MERGED" {
            return "\(name) merged"
        }
        if pr.state != "OPEN" {
            return "\(name) closed without merge"
        }
        switch trigger {
        case .pipelineGreen:
            return pr.checks.passed > 0 && pr.checks.failed == 0 && pr.checks.pending == 0 ? "\(name) pipeline passed" : nil
        case .pipelineFailed: return pr.checks.failed > 0 ? "\(name) pipeline failed" : nil
        case .approved: return pr.reviewDecision == "APPROVED" ? "\(name) approved" : nil
        case .merged, .jiraDone, .jiraStatus: return nil
        }
    }

    private static func ticketReason(_ trigger: Trigger, _ ticket: TicketStatus, key: String) -> String? {
        switch trigger {
        case .jiraDone: ticket.category == .done ? "\(key) is done" : nil
        case let .jiraStatus(name):
            ticket.status.caseInsensitiveCompare(name) == .orderedSame ? "\(key) is \(name)" : nil
        case .merged, .pipelineGreen, .pipelineFailed, .approved: nil
        }
    }
}
