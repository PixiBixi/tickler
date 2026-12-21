import Foundation

public protocol HTTPFetching: Sendable {
    func get(_ url: URL) async throws -> Data
}

public struct URLSessionFetcher: HTTPFetching {
    public struct BadStatus: Error {
        public let code: Int
    }

    public init() {}

    public func get(_ url: URL) async throws -> Data {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        // The request timeout restarts with every byte received: this one bounds the whole download.
        configuration.timeoutIntervalForResource = 60
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.setValue("tickler", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
            throw BadStatus(code: http.statusCode)
        }
        return data
    }
}

/// Reads the latest released version. It never writes the cache: callers do.
public struct UpdateChecker: Sendable {
    // swiftlint:disable force_unwrapping
    public static let caskURL = URL(string: "https://raw.githubusercontent.com/PixiBixi/homebrew-tap/HEAD/Casks/tickler.rb")!
    public static let releasesURL = URL(string: "https://api.github.com/repos/PixiBixi/tickler/releases/latest")!
    // swiftlint:enable force_unwrapping

    private let fetcher: HTTPFetching
    private let now: @Sendable () -> Date

    public init(fetcher: HTTPFetching, now: @escaping @Sendable () -> Date) {
        self.fetcher = fetcher
        self.now = now
    }

    public func check(channel: InstallChannel) async -> UpdateCheck? {
        do {
            let latest: ReleaseVersion?
            switch channel {
            case .homebrew:
                let data = try await fetcher.get(Self.caskURL)
                latest = Self.parseCask(String(decoding: data, as: UTF8.self))
            case .manual:
                latest = try await Self.parseRelease(fetcher.get(Self.releasesURL))
            }
            return latest.map { UpdateCheck(checkedAt: now(), latest: $0, channel: channel) }
        } catch {
            return nil
        }
    }

    public static func releasePage(_ version: ReleaseVersion) -> URL {
        // swiftlint:disable:next force_unwrapping
        URL(string: "https://github.com/PixiBixi/tickler/releases/tag/v\(version)")!
    }

    static func parseCask(_ text: String) -> ReleaseVersion? {
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.drop { $0 == " " || $0 == "\t" }
            guard trimmed.hasPrefix("version \"") else { continue }
            let rest = trimmed.dropFirst("version \"".count)
            guard let end = rest.firstIndex(of: "\"") else { continue }
            return ReleaseVersion(String(rest[..<end]))
        }
        return nil
    }

    static func parseRelease(_ data: Data) -> ReleaseVersion? {
        struct Release: Decodable {
            let tag: String
            enum CodingKeys: String, CodingKey { case tag = "tag_name" }
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data) else { return nil }
        return ReleaseVersion(release.tag)
    }
}
