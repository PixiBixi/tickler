import Foundation

/// The GitLab hosts glab holds a login for. A merge request link on any other host is never queried: glab would send it
/// a token (GITLAB_TOKEN overrides the per-host logins) and Tickler would act on whatever JSON it answered.
public enum GitLabHosts {
    public static let defaultHost = "gitlab.com"

    public static func current(environment: [String: String] = ProcessInfo.processInfo.environment) -> Set<String> {
        var hosts: Set<String> = [defaultHost]
        if let host = environment["GITLAB_HOST"].flatMap(hostName) {
            hosts.insert(host)
        }
        if let text = try? String(contentsOf: configFile(environment: environment), encoding: .utf8) {
            hosts.formUnion(parse(text))
        }
        return hosts
    }

    /// glab reads these before any per-host login, whatever `--hostname` says, for every host it trusts.
    static let tokenVariables = ["GITLAB_TOKEN", "GITLAB_ACCESS_TOKEN", "OAUTH_TOKEN"]
    /// glab's default host variables, in its order.
    static let hostVariables = ["GITLAB_HOST", "GITLAB_URI", "GL_HOST"]

    /// The one host an environment token is meant for: glab's default host from the environment, else gitlab.com.
    /// Nil when that variable is set but unreadable, so the token reaches no host.
    public static func tokenHost(environment: [String: String]) -> String? {
        guard let raw = hostVariables.lazy.compactMap({ environment[$0] }).first(where: { !$0.isEmpty }) else { return defaultHost }
        return hostName(raw)
    }

    /// `environment` without the token variables when `glab` targets another host than `tokenHost`: glab then falls
    /// back to its own login for that host instead of sending it a token meant for another one.
    public static func environment(_ environment: [String: String], tool: String, arguments: [String]) -> [String: String] {
        guard tool == "glab", let host = targetHost(arguments), host != tokenHost(environment: environment) else { return environment }
        return environment.filter { !tokenVariables.contains($0.key) }
    }

    /// The `--hostname` value of a glab command line, empty when it is not a host name so that it matches no host.
    static func targetHost(_ arguments: [String]) -> String? {
        for (index, argument) in arguments.enumerated() {
            if argument == "--hostname", index + 1 < arguments.count {
                return hostName(arguments[index + 1]) ?? ""
            }
            if argument.hasPrefix("--hostname=") {
                return hostName(String(argument.dropFirst("--hostname=".count))) ?? ""
            }
        }
        return nil
    }

    /// glab's own lookup order: GLAB_CONFIG_DIR, then XDG_CONFIG_HOME, then ~/.config.
    static func configFile(environment: [String: String]) -> URL {
        if let directory = environment["GLAB_CONFIG_DIR"], !directory.isEmpty {
            return URL(fileURLWithPath: directory).appendingPathComponent("config.yml")
        }
        let base = environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: environment["HOME"] ?? NSHomeDirectory()).appendingPathComponent(".config")
        return base.appendingPathComponent("glab-cli/config.yml")
    }

    /// The keys directly under the top-level `hosts:` map of glab's config.yml.
    static func parse(_ yaml: String) -> Set<String> {
        var hosts: Set<String> = []
        var inHosts = false
        var childIndent: Int?
        for line in yaml.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let indent = line.prefix { $0 == " " }.count
            if indent == 0 {
                inHosts = trimmed == "hosts:"
                childIndent = nil
                continue
            }
            guard inHosts, trimmed.hasSuffix(":"), indent <= (childIndent ?? indent) else { continue }
            childIndent = indent
            let key = trimmed.dropLast().trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            if let host = hostName(key) {
                hosts.insert(host)
            }
        }
        return hosts
    }

    /// A bare host name, from either `gitlab.example.com` or `https://gitlab.example.com/`.
    static func hostName(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let url = URL(string: value), let host = url.host() {
            value = host
        }
        return value.wholeMatch(of: /[a-z0-9.-]+/) != nil ? value : nil
    }
}
