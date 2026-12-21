import Foundation
import Testing
@testable import TicklerCore

private struct FetchFailure: Error {}

private final class FakeFetcher: HTTPFetching, @unchecked Sendable {
    private let lock = NSLock()
    private let responses: [URL: Result<Data, Error>]
    private var requested: [URL] = []

    init(_ responses: [URL: Result<Data, Error>]) { self.responses = responses }

    var requests: [URL] {
        lock.withLock { requested }
    }

    func get(_ url: URL) async throws -> Data {
        lock.withLock { requested.append(url) }
        guard let response = responses[url] else { throw FetchFailure() }
        return try response.get()
    }
}

struct UpdateCheckerTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func checker(_ fetcher: FakeFetcher) -> UpdateChecker {
        let date = now
        return UpdateChecker(fetcher: fetcher, now: { date })
    }

    @Test func homebrewReadsCask() async {
        let cask = "cask \"tickler\" do\n  version \"0.24.0\"\n  sha256 \"abc\"\nend\n"
        let fetcher = FakeFetcher([UpdateChecker.caskURL: .success(Data(cask.utf8))])
        let check = await checker(fetcher).check(channel: .homebrew)
        #expect(check?.latest == ReleaseVersion("0.24.0"))
        #expect(check?.channel == .homebrew)
        #expect(check?.checkedAt == now)
        #expect(!fetcher.requests.contains(UpdateChecker.releasesURL))
    }

    @Test func manualReadsRelease() async {
        let fetcher = FakeFetcher([UpdateChecker.releasesURL: .success(Data(#"{"tag_name":"v0.24.0"}"#.utf8))])
        let check = await checker(fetcher).check(channel: .manual)
        #expect(check?.latest == ReleaseVersion("0.24.0"))
        #expect(check?.channel == .manual)
    }

    @Test func checkIgnoresGarbage() async {
        let html = Data("<html>nope</html>".utf8)
        let noVersion = Data("cask \"tickler\" do\nend\n".utf8)
        let badTag = Data(#"{"tag_name":"latest"}"#.utf8)
        #expect(await checker(FakeFetcher([UpdateChecker.caskURL: .success(html)])).check(channel: .homebrew) == nil)
        #expect(await checker(FakeFetcher([UpdateChecker.caskURL: .success(noVersion)])).check(channel: .homebrew) == nil)
        #expect(await checker(FakeFetcher([UpdateChecker.releasesURL: .success(badTag)])).check(channel: .manual) == nil)
        #expect(await checker(FakeFetcher([UpdateChecker.releasesURL: .failure(FetchFailure())])).check(channel: .manual) == nil)
    }

    @Test func releasePageUsesTheTag() throws {
        let version = try #require(ReleaseVersion("1.2.3"))
        #expect(UpdateChecker.releasePage(version).absoluteString == "https://github.com/PixiBixi/tickler/releases/tag/v1.2.3")
    }
}
