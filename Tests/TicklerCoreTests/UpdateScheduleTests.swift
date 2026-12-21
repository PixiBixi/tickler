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
