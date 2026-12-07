import Foundation
import os
import Testing
@testable import TicklerCore

struct BoundedTasksTests {
    /// #103: a check with many waiting MRs must not start every glab call at once.
    @Test func keepsAtMostTheLimitInFlight() async {
        let counts = OSAllocatedUnfairLock(initialState: (current: 0, peak: 0))
        let results = await BoundedTasks.map(Array(0 ..< 12), limit: 3) { item in
            counts.withLock { state in
                state.current += 1
                state.peak = max(state.peak, state.current)
            }
            try? await Task.sleep(nanoseconds: 20_000_000)
            counts.withLock { $0.current -= 1 }
            return item * 2
        }
        #expect(results == (0 ..< 12).map { $0 * 2 })
        #expect(counts.withLock(\.peak) <= 3)
        #expect(counts.withLock(\.peak) >= 2)
    }

    @Test func emptyInputReturnsNothing() async {
        let results = await BoundedTasks.map([Int](), limit: 4) { $0 }
        #expect(results.isEmpty)
    }
}
