import Foundation
import Testing
@testable import TicklerCore

struct UpdateBasicsTests {
    @Test func parsesStrictSemver() {
        #expect(ReleaseVersion("v0.24.0")?.description == "0.24.0")
        #expect(ReleaseVersion("0.24") == nil)
        #expect(ReleaseVersion("0.24.0-beta") == nil)
        #expect(ReleaseVersion("<html>") == nil)
        #expect(ReleaseVersion("1.2.3 ") == nil)
    }

    @Test func comparesNumerically() throws {
        #expect(try #require(ReleaseVersion("0.10.0")) > #require(ReleaseVersion("0.9.9")))
    }

    @Test func versionFileIsWellFormed() {
        #expect(ReleaseVersion(Tickler.version) != nil)
    }

    @Test func newerCurrentIsNotAnUpdate() throws {
        let current = ReleaseVersion.current
        func check(_ text: String) throws -> UpdateCheck {
            try UpdateCheck(checkedAt: Date(timeIntervalSince1970: 0), latest: #require(ReleaseVersion(text)), channel: .manual)
        }
        // A strictly lower version that stays valid on x.y.0 and x.0.0 releases.
        let lower = current.patch > 0
            ? "\(current.major).\(current.minor).\(current.patch - 1)"
            : current.minor > 0 ? "\(current.major).\(current.minor - 1).0" : "\(max(current.major - 1, 0)).0.0"
        if current.description != "0.0.0" { #expect(try check(lower).updateAvailable == false) }
        #expect(try check(current.description).updateAvailable == false)
        #expect(try check("\(current.major).\(current.minor).\(current.patch + 1)").updateAvailable == true)
    }

    @Test func detectsChannel() {
        #expect(InstallChannel.detect { $0 == "/usr/local/Caskroom/tickler" } == .homebrew)
        #expect(InstallChannel.brewPrefix { $0 == "/usr/local/Caskroom/tickler" } == "/usr/local")
        #expect(InstallChannel.brewPrefix { $0 == "/opt/homebrew/Caskroom/tickler" } == "/opt/homebrew")
        #expect(InstallChannel.detect { _ in false } == .manual)
        #expect(InstallChannel.brewPrefix { _ in false } == nil)
    }

    @Test func filesRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tickler-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let environment = ["TICKLER_DB": folder.appendingPathComponent("tickler.sqlite").path]
        let check = try UpdateCheck(
            checkedAt: Date(timeIntervalSince1970: 1_700_000_000),
            latest: #require(ReleaseVersion("9.9.9")), channel: .homebrew
        )
        try UpdateFiles.writeCheck(check, environment: environment)
        #expect(UpdateFiles.readCheck(environment: environment) == check)

        let result = try UpgradeResult(
            from: #require(ReleaseVersion("0.1.0")), to: nil, ok: false, step: "update",
            finishedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try UpdateFiles.writeResult(result, environment: environment)
        #expect(UpdateFiles.readResult(environment: environment) == result)

        try Data("garbage".utf8).write(to: UpdateFiles.directory(environment: environment).appendingPathComponent("update-check.json"))
        #expect(UpdateFiles.readCheck(environment: environment) == nil)
        #expect(UpdateFiles.lockURL(environment: environment).lastPathComponent == "upgrade.lock")
    }
}
