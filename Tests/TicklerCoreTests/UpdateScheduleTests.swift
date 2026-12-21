import Foundation
import Testing
@testable import TicklerCore

struct UpdateScheduleTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func neverCheckedIsDue() {
        #expect(UpdateSchedule.isDue(lastChecked: nil, now: now))
    }

    @Test func justCheckedIsNotDue() {
        #expect(!UpdateSchedule.isDue(lastChecked: now, now: now))
    }

    @Test func within5MinutesOfADayIsDue() {
        #expect(UpdateSchedule.isDue(lastChecked: now.addingTimeInterval(-(23 * 3600 + 56 * 60)), now: now))
        #expect(!UpdateSchedule.isDue(lastChecked: now.addingTimeInterval(-(23 * 3600 + 50 * 60)), now: now))
    }

    @Test func aDayOldIsDue() {
        #expect(UpdateSchedule.isDue(lastChecked: now.addingTimeInterval(-24 * 3600), now: now))
    }
}

struct AutoInstallDecisionTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let available = ReleaseVersion("99.0.0")!

    private func result(ok: Bool, target: String?, age: TimeInterval) -> UpgradeResult {
        UpgradeResult(
            from: .current, to: ok ? available : nil, ok: ok, step: ok ? nil : "upgrade",
            finishedAt: now.addingTimeInterval(-age), target: target.flatMap(ReleaseVersion.init)
        )
    }

    @Test func noResultInstalls() {
        #expect(UpdateSchedule.shouldAutoInstall(available: available, lastResult: nil, now: now))
    }

    @Test func okResultInstalls() {
        #expect(UpdateSchedule.shouldAutoInstall(available: available, lastResult: result(ok: true, target: "99.0.0", age: 60), now: now))
    }

    @Test func recentFailureOnSameTargetSkips() {
        #expect(!UpdateSchedule.shouldAutoInstall(
            available: available,
            lastResult: result(ok: false, target: "99.0.0", age: 3600),
            now: now
        ))
    }

    @Test func recentFailureOnOtherTargetInstalls() {
        #expect(UpdateSchedule.shouldAutoInstall(
            available: available,
            lastResult: result(ok: false, target: "98.0.0", age: 3600),
            now: now
        ))
    }

    @Test func failureWithoutTargetInstalls() {
        #expect(UpdateSchedule.shouldAutoInstall(available: available, lastResult: result(ok: false, target: nil, age: 3600), now: now))
    }

    @Test func oldFailureInstalls() {
        #expect(UpdateSchedule.shouldAutoInstall(
            available: available,
            lastResult: result(ok: false, target: "99.0.0", age: 25 * 3600),
            now: now
        ))
    }
}

struct InstallChannelBundleTests {
    private let caskroom: (String) -> Bool = { $0 == "/opt/homebrew/Caskroom/tickler" }

    @Test func applicationsWithCaskroomIsHomebrew() {
        #expect(InstallChannel.detect(bundlePath: "/Applications/Tickler.app", fileExists: caskroom) == .homebrew)
    }

    @Test func userApplicationsIsManual() {
        #expect(InstallChannel.detect(bundlePath: "/Users/me/Applications/Tickler.app", fileExists: caskroom) == .manual)
    }

    @Test func noCaskroomIsManual() {
        #expect(InstallChannel.detect(bundlePath: "/Applications/Tickler.app", fileExists: { _ in false }) == .manual)
    }
}
