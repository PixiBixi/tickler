import Foundation
import GRDB

/// Tells whether anything was committed to the database file since the last look, without reading a table.
/// It holds one connection of its own: SQLite's `data_version` only compares with what that same connection read before.
public struct DatabaseChangeProbe: Sendable {
    private let connection: DatabaseQueue

    /// The file must exist, so open the `TicklerDatabase` first.
    public init(path: String) throws {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.busyMode = .timeout(1)
        connection = try DatabaseQueue(path: path, configuration: configuration)
    }

    /// Moves at every commit of another connection, in this process (the store's pool) or another (the CLI).
    public func version() throws -> Int {
        try connection.read { db in try Int.fetchOne(db, sql: "PRAGMA data_version") ?? 0 }
    }
}
