import Foundation

/// The Claude Code status line segment: how many reminders of the session's repository are due today or overdue.
public enum Statusline {
    /// The folder Claude Code reports: `cwd`, else the workspace's current or project directory.
    public static func folder(fromJSON text: String) -> String? {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return nil }
        let workspace = object["workspace"] as? [String: Any]
        return [object["cwd"], workspace?["current_dir"], workspace?["project_dir"]]
            .compactMap { $0 as? String }.first { !$0.isEmpty }
    }

    // "⏰ 2 (1 overdue)", "⏰ 1", or nil when nothing is due. Counts only: no title is ever printed.
    // swiftlint:disable:next function_parameter_count
    public static func segment(
        reminders: [Reminder],
        sessionFolder: String,
        now: Date,
        calendar: Calendar,
        gitRoot: @escaping (String) -> String?,
        folderExists: @escaping (String) -> Bool
    ) -> String? {
        let matcher = RepositoryMatcher(sessionFolder: sessionFolder, gitRoot: gitRoot, folderExists: folderExists)
        let mine = reminders.filter {
            $0.status == .open && ($0.trigger == nil || SessionDigest.isFired($0, now: now))
                && SessionDigest.canProduceOutput($0, now: now, calendar: calendar) && matcher.attached($0)
        }
        let groups = SessionDigest.Groups(mine, now: now, calendar: calendar)
        let due = groups.fired.count + groups.overdue.count + groups.today.count
        guard due > 0 else { return nil }
        return "⏰ \(due)" + (groups.overdue.isEmpty ? "" : " (\(groups.overdue.count) overdue)")
    }
}
