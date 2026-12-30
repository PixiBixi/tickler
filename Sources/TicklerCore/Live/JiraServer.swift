import Foundation

/// The host of the server jira-cli is configured for. `jira issue view KEY` always asks that server, so a link to
/// another tracker with the same project key would show its ticket instead.
public enum JiraServer {
    /// jira-cli's own lookup: JIRA_SERVER (viper's environment override), then the `server` key of its config file.
    /// Nil when neither can be read: Tickler then asks jira about every Jira link, as before the host was checked.
    public static func current(environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        server(environment: environment).flatMap(GitLabHosts.hostName)
    }

    /// The host to build issue links on; nil when the server has a port or a path that `https://host/browse` would drop.
    public static func rootHost(environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        guard let server = server(environment: environment) else { return nil }
        if let url = URL(string: server), url.host() != nil, url.port != nil || !["", "/"].contains(url.path()) {
            return nil
        }
        return GitLabHosts.hostName(server)
    }

    private static func server(environment: [String: String]) -> String? {
        if let server = environment["JIRA_SERVER"], !server.isEmpty {
            return server
        }
        guard let text = try? String(contentsOf: configFile(environment: environment), encoding: .utf8) else { return nil }
        return value(text)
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
        value(yaml).flatMap(GitLabHosts.hostName)
    }

    private static func value(_ yaml: String) -> String? {
        yaml.split(whereSeparator: \.isNewline).first { $0.hasPrefix("server:") }
            .map { $0.dropFirst("server:".count).trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")) }
    }
}
