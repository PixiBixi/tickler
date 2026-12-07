import Foundation

/// The host of the server jira-cli is configured for. `jira issue view KEY` always asks that server, so a link to
/// another tracker with the same project key would show its ticket instead.
public enum JiraServer {
    /// jira-cli's own lookup: JIRA_SERVER (viper's environment override), then the `server` key of its config file.
    /// Nil when neither can be read: Tickler then asks jira about every Jira link, as before the host was checked.
    public static func current(environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        if let server = environment["JIRA_SERVER"], !server.isEmpty {
            return GitLabHosts.hostName(server)
        }
        guard let text = try? String(contentsOf: configFile(environment: environment), encoding: .utf8) else { return nil }
        return parse(text)
    }

    /// JIRA_CONFIG_FILE, else `.jira/.config.yml` under XDG_CONFIG_HOME or ~/.config.
    static func configFile(environment: [String: String]) -> URL {
        if let file = environment["JIRA_CONFIG_FILE"], !file.isEmpty {
            return URL(fileURLWithPath: file)
        }
        let base = environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: environment["HOME"] ?? NSHomeDirectory()).appendingPathComponent(".config")
        return base.appendingPathComponent(".jira/.config.yml")
    }

    /// The host of the top-level `server:` key.
    static func parse(_ yaml: String) -> String? {
        for line in yaml.split(whereSeparator: \.isNewline) where line.hasPrefix("server:") {
            let value = line.dropFirst("server:".count).trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            return GitLabHosts.hostName(value)
        }
        return nil
    }
}
