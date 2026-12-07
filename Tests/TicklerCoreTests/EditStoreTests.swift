import Foundation
import Testing
@testable import TicklerCore

struct EditStoreTests {
    private struct Refused: Error {}

    private func autoRun(_ store: ReminderStore) throws -> Reminder {
        var draft = Fixture.draft("check", at: "2026-10-06 09:30", cwd: "/tmp/project")
        draft.resumePrompt = "Check the rollout"
        draft.autoRun = .read
        return try store.add(draft)
    }

    @Test func aRefusalLeavesTheReminderUntouched() throws {
        let store = try Fixture.store()
        let plain = try store.add(Fixture.draft("old", at: "2026-10-02 10:00"))
        #expect(throws: StoreError.autoRunNeedsPrompt) {
            try store.edit(plain.id, ReminderChanges(title: "new", autoRun: .some(.read)))
        }
        #expect(try store.require(plain.id) == plain)
    }

    @Test func clearingThePromptAndTheAutoRunTogetherPasses() throws {
        let store = try Fixture.store()
        let reminder = try autoRun(store)
        let edited = try store.edit(reminder.id, ReminderChanges(resumePrompt: "", autoRun: .some(nil)))
        #expect(edited.resumePrompt == nil)
        #expect(edited.autoRun == nil)
    }

    @Test func unpinningAndStoppingTheAutoRunTogetherPasses() throws {
        let store = try Fixture.store()
        let reminder = try autoRun(store)
        let edited = try store.edit(reminder.id, ReminderChanges(autoRun: .some(nil), fixed: false))
        #expect(edited.fixed == false)
        #expect(edited.autoRun == nil)
        #expect(throws: StoreError.invalid("fixed by auto-run")) {
            try store.edit(autoRun(store).id, ReminderChanges(fixed: false))
        }
    }

    @Test func everyChangeLandsInOneWrite() throws {
        let counter = Counter()
        let store = try ReminderStore(
            database: TicklerDatabase(path: Fixture.temporaryDatabasePath()),
            calendar: Fixture.calendar,
            now: { Fixture.now },
            onChange: { counter.increment() }
        )
        let added = try store.add(Fixture.draft("a", at: "2026-10-02 10:00"))
        let changes = ReminderChanges(
            title: "b", notes: "see https://github.com/o/r/pull/1", dueAt: Fixture.date("2026-10-03 10:00"),
            trigger: .some(.merged), fresh: true, fixed: true, durationMinutes: 30, deadline: .some(Fixture.date("2026-10-04 18:00"))
        )
        let edited = try store.edit(added.id, changes)
        #expect(counter.value == 2)
        #expect(edited.title == "b" && edited.trigger == "merged" && edited.fresh && edited.fixed)
        #expect(edited.durationMinutes == 30 && edited.rescheduleCount == 1)
        #expect(try store.links(for: added.id).map(\.label) == ["r #1"])
    }

    @Test func nothingChangedWritesNothing() throws {
        let counter = Counter()
        let store = try ReminderStore(
            database: TicklerDatabase(path: Fixture.temporaryDatabasePath()),
            calendar: Fixture.calendar,
            now: { Fixture.now },
            onChange: { counter.increment() }
        )
        let added = try store.add(Fixture.draft("a", at: "2026-10-02 10:00"))
        _ = try store.edit(added.id, ReminderChanges(title: "a", dueAt: added.dueAt))
        #expect(counter.value == 1)
        #expect(try store.require(added.id) == added)
    }

    @Test func theValidatorSeesTheTargetAndItsRefusalRollsBack() throws {
        let store = try Fixture.store()
        let added = try store.add(Fixture.draft("a", at: "2026-10-02 10:00", notes: "https://github.com/o/r/pull/1"))
        var seen: [String] = []
        #expect(throws: Refused.self) {
            try store.edit(added.id, ReminderChanges(title: "b", notes: "none")) { target, links in
                seen = [target.title] + links.map(\.url)
                throw Refused()
            }
        }
        #expect(seen == ["b"])
        #expect(try store.require(added.id) == added)
        #expect(try store.links(for: added.id).count == 1)
    }
}
