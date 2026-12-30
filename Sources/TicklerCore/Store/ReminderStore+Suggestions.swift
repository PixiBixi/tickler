import Foundation
import GRDB

/// The suggestions the user ignored, for good. Only the app reads them, so no change is posted.
public extension ReminderStore {
    func dismissedSuggestions() throws -> Set<String> {
        try database.pool.read { db in try String.fetchSet(db, sql: "SELECT url FROM dismissedSuggestion") }
    }

    func dismissSuggestions(_ urls: [String]) throws {
        let stamp = now()
        try database.pool.write { db in
            for url in urls {
                try db.execute(
                    sql: "INSERT OR IGNORE INTO dismissedSuggestion (url, dismissedAt) VALUES (?, ?)", arguments: [url, stamp]
                )
            }
        }
    }
}
