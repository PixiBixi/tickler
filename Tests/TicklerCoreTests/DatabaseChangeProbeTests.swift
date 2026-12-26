import Foundation
import Testing
@testable import TicklerCore

struct DatabaseChangeProbeTests {
    @Test func movesOnlyWhenSomethingIsCommitted() throws {
        let path = Fixture.temporaryDatabasePath()
        let store = try ReminderStore(database: TicklerDatabase(path: path), onChange: {})
        let probe = try DatabaseChangeProbe(path: path)
        let start = try probe.version()
        _ = try store.list(ReminderFilter(due: .all))
        #expect(try probe.version() == start)

        try store.add(ReminderDraft(title: "Check the rollout", dueAt: Fixture.now.addingTimeInterval(3600)))
        let afterAdd = try probe.version()
        #expect(afterAdd != start)
        #expect(try probe.version() == afterAdd)
    }

    @Test func seesAnotherConnectionOfTheSameFile() throws {
        let path = Fixture.temporaryDatabasePath()
        _ = try TicklerDatabase(path: path)
        let probe = try DatabaseChangeProbe(path: path)
        let start = try probe.version()
        // A second pool stands for the CLI writing while the app runs.
        let other = try ReminderStore(database: TicklerDatabase(path: path), onChange: {})
        try other.add(ReminderDraft(title: "Written elsewhere", dueAt: Fixture.now.addingTimeInterval(3600)))
        #expect(try probe.version() != start)
    }

    @Test func aMissingFileThrows() {
        #expect(throws: (any Error).self) { try DatabaseChangeProbe(path: Fixture.temporaryDatabasePath()) }
    }
}
