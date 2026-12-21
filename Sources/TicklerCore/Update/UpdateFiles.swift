import Foundation

public struct UpdateCheck: Codable, Equatable, Sendable {
    public var checkedAt: Date
    public var latest: ReleaseVersion
    public var channel: InstallChannel

    public init(checkedAt: Date, latest: ReleaseVersion, channel: InstallChannel) {
        self.checkedAt = checkedAt
        self.latest = latest
        self.channel = channel
    }

    public var updateAvailable: Bool { latest > .current }
}

public struct UpgradeResult: Codable, Equatable, Sendable {
    public var from: ReleaseVersion
    public var to: ReleaseVersion?
    public var ok: Bool
    /// The failed step: "update", "quit", "upgrade" or "skill".
    public var step: String?
    public var finishedAt: Date
    /// The version the run aimed at, also on failure. Absent in files written by older versions.
    public var target: ReleaseVersion?

    public init(from: ReleaseVersion, to: ReleaseVersion?, ok: Bool, step: String?, finishedAt: Date, target: ReleaseVersion? = nil) {
        self.from = from
        self.to = to
        self.ok = ok
        self.step = step
        self.finishedAt = finishedAt
        self.target = target
    }
}

/// State files kept next to the database, so `TICKLER_DB` isolates them.
public enum UpdateFiles {
    public static func directory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        URL(fileURLWithPath: TicklerDatabase.defaultPath(environment: environment)).deletingLastPathComponent()
    }

    public static func lockURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        directory(environment: environment).appendingPathComponent("upgrade.lock")
    }

    public static func readCheck(environment: [String: String] = ProcessInfo.processInfo.environment) -> UpdateCheck? {
        read(UpdateCheck.self, name: "update-check.json", environment: environment)
    }

    public static func writeCheck(_ check: UpdateCheck, environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        try write(check, name: "update-check.json", environment: environment)
    }

    public static func readResult(environment: [String: String] = ProcessInfo.processInfo.environment) -> UpgradeResult? {
        read(UpgradeResult.self, name: "upgrade-result.json", environment: environment)
    }

    public static func writeResult(_ result: UpgradeResult, environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        try write(result, name: "upgrade-result.json", environment: environment)
    }

    private static func read<T: Decodable>(_ type: T.Type, name: String, environment: [String: String]) -> T? {
        guard let data = try? Data(contentsOf: directory(environment: environment).appendingPathComponent(name)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    private static func write(_ value: some Encodable, name: String, environment: [String: String]) throws {
        let folder = directory(environment: environment)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: folder.appendingPathComponent(name), options: .atomic)
    }
}
