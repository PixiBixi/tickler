import Foundation
import os

private let log = Logger(subsystem: "io.github.pixibixi.tickler", category: "claude-args")

public enum ClaudeArgsError: Error, Equatable, CustomStringConvertible {
    case notAllowed(String)
    case badValue(String)
    case twice(String)

    public var description: String {
        switch self {
        case let .notAllowed(entry): "\"\(entry)\" is not an allowed claude flag: use \(ClaudeArgs.usage)"
        case let .badValue(entry): "\"\(entry)\" has an invalid value: use \(ClaudeArgs.usage)"
        case let .twice(flag): "\(flag) is given twice"
        }
    }
}

/// The flags a reminder may add to the `claude` command Tickler starts for it: an allowlist, since reminders are
/// often written by Claude and auto-runs are unattended. No permission flag; `--add-dir` opens one more folder to the
/// run, never `/` nor the home folder itself.
public enum ClaudeArgs {
    public static let usage = "--chrome, --model=<name> or --add-dir=<absolute path, not / nor the home folder>"

    /// Canonical entries (`--chrome`, `--model=opus`, `--add-dir=/abs`) from what was typed: `--flag=value` or
    /// `--flag value`; empty entries are dropped, exact duplicates kept once.
    public static func canonical(_ entries: [String], home: String = NSHomeDirectory()) throws(ClaudeArgsError) -> [String] {
        var result: [String] = []
        for raw in entries where !raw.trimmingCharacters(in: .whitespaces).isEmpty {
            let entry = try canonicalEntry(raw, home: home)
            guard !result.contains(entry) else { continue }
            if entry.hasPrefix("--model="), result.contains(where: { $0.hasPrefix("--model=") }) {
                throw .twice("--model")
            }
            result.append(entry)
        }
        return result
    }

    static func canonicalEntry(_ raw: String, home: String) throws(ClaudeArgsError) -> String {
        guard !raw.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { throw .badValue(raw) }
        let entry = raw.trimmingCharacters(in: .whitespaces)
        let separator = entry.firstIndex(where: { $0 == "=" || $0 == " " })
        let name = separator.map { String(entry[..<$0]) } ?? entry
        let value = separator.map { String(entry[entry.index(after: $0)...]).trimmingCharacters(in: .whitespaces) }
        switch name {
        case "--chrome":
            guard value == nil else { throw .badValue(raw) }
            return name
        case "--model":
            guard let value, value.wholeMatch(of: /[A-Za-z0-9._\[\]-]+/) != nil, !value.hasPrefix("-") else { throw .badValue(raw) }
            return "\(name)=\(value)"
        case "--add-dir":
            guard let value, let path = absolute(value, home: home), !isTooWide(path, home: home) else { throw .badValue(raw) }
            return "\(name)=\(path)"
        default:
            throw .notAllowed(raw)
        }
    }

    /// `~` and `~/…` expand to `home`; anything else must already be absolute.
    private static func absolute(_ value: String, home: String) -> String? {
        var path = value
        if path == "~" || path.hasPrefix("~/") {
            path = home + path.dropFirst()
        }
        guard path.hasPrefix("/") else { return nil }
        return (path as NSString).standardizingPath
    }

    /// The whole disk or the whole home folder: more than a reminder may hand to an unattended run.
    private static func isTooWide(_ path: String, home: String) -> Bool {
        path == "/" || path == (home as NSString).standardizingPath
    }

    /// The command-line words of canonical entries: `--model=opus` becomes `--model`, `opus`.
    public static func argv(_ canonical: [String]) -> [String] {
        canonical.flatMap { entry -> [String] in
            guard let equals = entry.firstIndex(of: "=") else { return [entry] }
            return [String(entry[..<equals]), String(entry[entry.index(after: equals)...])]
        }
    }

    /// The stored JSON array, checked again entry by entry: a hand-edited database must not reach `claude`.
    public static func decode(_ stored: String?, home: String = NSHomeDirectory()) -> (valid: [String], dropped: [String]) {
        guard let stored, let entries = try? JSONDecoder().decode([String].self, from: Data(stored.utf8)) else {
            return ([], stored.map { [$0] } ?? [])
        }
        var valid: [String] = []
        var dropped: [String] = []
        for entry in entries {
            if let checked = try? canonical(valid + [entry], home: home), checked.count > valid.count, checked.last == entry {
                valid.append(entry)
            } else {
                dropped.append(entry)
            }
        }
        return (valid, dropped)
    }

    /// The column value: nil when there is nothing to add.
    public static func encode(_ canonical: [String]) -> String? {
        guard !canonical.isEmpty, let data = try? JSONEncoder().encode(canonical) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// The words to add to a launch, logging what a stored value had that the allowlist refuses.
    public static func launchArguments(_ stored: String?, reminderId: String) -> [String] {
        let decoded = decode(stored)
        if !decoded.dropped.isEmpty {
            log.error("Reminder \(reminderId, privacy: .public): dropped \(decoded.dropped.count) invalid claude flags")
        }
        return argv(decoded.valid)
    }
}
