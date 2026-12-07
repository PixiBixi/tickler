import Foundation
import os

public enum BoundedTasks {
    /// Runs `body` on every item, at most `limit` at a time, and returns the results in input order (#103).
    /// Detached worker tasks, not a TaskGroup: a group crashed on macOS 26, see `LiveStatusStore.fetchNow`.
    public static func map<Item: Sendable, Value: Sendable>(
        _ items: [Item],
        limit: Int,
        _ body: @escaping @Sendable (Item) async -> Value
    ) async -> [Value] {
        let next = OSAllocatedUnfairLock(initialState: 0)
        let workers = (0 ..< min(max(limit, 1), items.count)).map { _ in
            Task.detached { () -> [(Int, Value)] in
                var done: [(Int, Value)] = []
                while let index = next.withLock({ position -> Int? in
                    guard position < items.count else { return nil }
                    position += 1
                    return position - 1
                }) {
                    await done.append((index, body(items[index])))
                }
                return done
            }
        }
        var results = [Value?](repeating: nil, count: items.count)
        for worker in workers {
            for (index, value) in await worker.value {
                results[index] = value
            }
        }
        return results.compactMap(\.self)
    }
}
