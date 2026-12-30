import Foundation
import GRDB

/// The SQLite file shared by the CLI and the app. Either one may create it.
public final class TicklerDatabase: Sendable {
    public let pool: DatabasePool

    public init(path: String) throws {
        let directory = URL(fileURLWithPath: path).deletingLastPathComponent()
        // Notes, prompts and session folders: private to the user. A directory that already exists keeps its mode.
        if !FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
        }
        var configuration = Configuration()
        // The CLI and the app write concurrently: wait for the lock instead of failing.
        configuration.busyMode = .timeout(5)
        configuration.foreignKeysEnabled = true
        pool = try DatabasePool(path: path, configuration: configuration)
        try Self.migrator.migrate(pool)
        Self.restrictToOwner(path)
    }

    /// 0600 on the database and its WAL files, which SQLite otherwise creates with the umask (0644).
    private static func restrictToOwner(_ path: String) {
        for file in [path, path + "-wal", path + "-shm"] where FileManager.default.fileExists(atPath: file) {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
        }
    }

    /// Opens an existing file for reading only: no directory, no migration, nothing written. Throws when the file is missing.
    public init(readOnlyPath path: String) throws {
        guard FileManager.default.fileExists(atPath: path) else { throw CocoaError(.fileNoSuchFile) }
        var configuration = Configuration()
        configuration.readonly = true
        configuration.busyMode = .timeout(1)
        pool = try DatabasePool(path: path, configuration: configuration)
    }

    /// `TICKLER_DB` overrides the default location, for tests and experiments.
    public static func defaultPath(environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
        if let override = environment["TICKLER_DB"], !override.isEmpty {
            return override
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Tickler/tickler.sqlite").path
    }

    static var migrator: DatabaseMigrator {
        migrator(now: Date(), calendar: .current)
    }

    /// `now` and `calendar` only matter to the data migration of `v6-schedule`.
    static func migrator(now: Date, calendar: Calendar) -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        registerBaseMigrations(&migrator)
        migrator.registerMigration("v6-schedule") { db in
            try db.create(table: "setting") { table in
                table.primaryKey("key", .text)
                table.column("value", .text).notNull()
            }
            try Self.migrateSchedule(db, now: now, calendar: calendar)
        }
        // Additive, true by default: an older CLI still writes this table, and an existing row cannot tell (#99).
        migrator.registerMigration("v7-explicit-link") { db in
            try db.alter(table: "link") { table in
                table.add(column: "explicit", .boolean).notNull().defaults(to: true)
            }
        }
        // #118: additive, a released CLI that does not know it still opens the file.
        migrator.registerMigration("v8-schedule-log-index") { db in
            try db.create(index: "scheduleConflict_on_end", on: "scheduleConflict", columns: ["end", "reminderId"])
            try db.create(index: "run_on_reminderId_startedAt", on: "run", columns: ["reminderId", "startedAt"])
        }
        // Additive: an older CLI ignores the new columns, and a skipped occurrence stays a `done` row for it.
        migrator.registerMigration("v9-series") { db in
            try Self.migrateSeries(db)
        }
        // Additive and nullable: NULL follows the app's default, so an older CLI's inserts keep working.
        migrator.registerMigration("v10-availability") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "availability", .text)
            }
        }
        // Additive and nullable: NULL means no extra flag, so an older CLI's inserts keep working.
        migrator.registerMigration("v11-claude-args") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "claudeArgs", .text)
            }
            try db.alter(table: "series") { table in
                table.add(column: "claudeArgs", .text)
            }
        }
        // Additive: the done list is read on every app reload. Same order as its sort, so equal dates keep the row order.
        migrator.registerMigration("v12-done-index") { db in
            try db.execute(sql: "CREATE INDEX reminder_on_status_doneAt ON reminder(status, doneAt DESC, createdAt)")
        }
        // Additive and nullable: NULL means never auto-closed, so an older CLI's inserts keep working.
        migrator.registerMigration("v13-auto-closed") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "autoClosedAt", .datetime)
                table.add(column: "autoCloseArmedAt", .datetime)
            }
        }
        // Additive: a new table only the app uses.
        migrator.registerMigration("v14-dismissed-suggestions") { db in
            try db.create(table: "dismissedSuggestion") { table in
                table.primaryKey("url", .text)
                table.column("dismissedAt", .datetime).notNull()
            }
        }
        return migrator
    }

    private static func registerBaseMigrations(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v1") { db in
            try db.create(table: "reminder") { table in
                table.primaryKey("id", .text)
                table.column("title", .text).notNull()
                table.column("notes", .text).notNull().defaults(to: "")
                table.column("dueAt", .datetime).notNull().indexed()
                table.column("originalDueAt", .datetime).notNull()
                table.column("rescheduleCount", .integer).notNull().defaults(to: 0)
                table.column("status", .text).notNull().indexed()
                table.column("sessionId", .text)
                table.column("cwd", .text)
                table.column("source", .text).notNull()
                table.column("externalRef", .text).unique()
                table.column("notifiedAt", .datetime)
                table.column("doneAt", .datetime)
                table.column("createdAt", .datetime).notNull()
                table.column("updatedAt", .datetime).notNull()
            }
            try db.create(table: "link") { table in
                table.column("reminderId", .text).notNull().references("reminder", onDelete: .cascade)
                table.column("position", .integer).notNull()
                table.column("url", .text).notNull()
                table.column("kind", .text).notNull()
                table.column("label", .text).notNull()
                table.primaryKey(["reminderId", "position"])
            }
            try db.create(table: "calendarEvent") { table in
                table.primaryKey("reminderId", .text).references("reminder", onDelete: .cascade)
                table.column("eventIdentifier", .text).notNull()
                table.column("calendarId", .text).notNull()
                table.column("syncedHash", .text).notNull()
            }
        }
        registerRunMigrations(&migrator)
    }

    private static func registerRunMigrations(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v2-resume-prompt") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "resumePrompt", .text)
            }
        }
        migrator.registerMigration("v3-trigger") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "trigger", .text)
                table.add(column: "firedAt", .datetime)
                table.add(column: "firedReason", .text)
            }
        }
        migrator.registerMigration("v4-auto-run") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "autoRun", .text)
            }
            try db.create(table: "run") { table in
                table.primaryKey("id", .text)
                table.column("reminderId", .text).notNull().indexed().references("reminder", onDelete: .cascade)
                table.column("forDueAt", .datetime).notNull()
                table.column("sessionId", .text)
                table.column("mode", .text).notNull()
                table.column("startedAt", .datetime).notNull()
                table.column("endedAt", .datetime)
                table.column("state", .text).notNull()
                table.column("verdict", .text)
                table.column("headline", .text)
                table.column("figures", .text).notNull().defaults(to: "[]")
                table.column("nextStep", .text)
                table.column("output", .text)
                table.column("error", .text)
                table.column("denials", .integer)
                table.column("costUsd", .double)
                table.column("durationMs", .integer)
            }
        }
        migrator.registerMigration("v5-fresh") { db in
            try db.alter(table: "reminder") { table in
                table.add(column: "fresh", .boolean).notNull().defaults(to: false)
            }
        }
    }

    private static func migrateSeries(_ db: Database) throws {
        try db.create(table: "series") { table in
            table.primaryKey("id", .text)
            table.column("rule", .text).notNull()
            table.column("anchorAt", .datetime).notNull()
            table.column("until", .datetime)
            table.column("status", .text).notNull()
            table.column("title", .text).notNull()
            table.column("notes", .text).notNull()
            table.column("links", .text).notNull()
            table.column("sessionId", .text)
            table.column("cwd", .text)
            table.column("resumePrompt", .text)
            table.column("autoRun", .text)
            table.column("fresh", .boolean).notNull()
            table.column("durationMinutes", .integer).notNull()
            table.column("fixed", .boolean).notNull()
            table.column("generatedThrough", .datetime)
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
        try db.alter(table: "reminder") { table in
            table.add(column: "seriesId", .text).references("series", onDelete: .setNull)
            table.add(column: "occurrenceAt", .datetime)
            table.add(column: "detached", .boolean).notNull().defaults(to: false)
            table.add(column: "skipped", .boolean).notNull().defaults(to: false)
        }
        try db.create(index: "reminder_on_seriesId", on: "reminder", columns: ["seriesId", "status"])
    }

    /// Scheduling columns, busy copy, move log and conflict log, then the first classification of open rows.
    private static func migrateSchedule(_ db: Database, now: Date, calendar: Calendar) throws {
        try db.alter(table: "reminder") { table in
            table.add(column: "durationMinutes", .integer).notNull().defaults(to: 15)
            table.add(column: "fixed", .boolean).notNull().defaults(to: false)
            table.add(column: "notBefore", .datetime)
            table.add(column: "deadline", .datetime)
        }
        try db.create(table: "busyInterval") { table in
            table.column("start", .datetime).notNull()
            table.column("end", .datetime).notNull()
            table.primaryKey(["start", "end"])
        }
        try db.create(table: "scheduleMove") { table in
            table.autoIncrementedPrimaryKey("id")
            table.column("reminderId", .text).notNull().indexed().references("reminder", onDelete: .cascade)
            table.column("from", .datetime).notNull()
            table.column("to", .datetime).notNull()
            table.column("reason", .text).notNull()
            table.column("at", .datetime).notNull().indexed()
            table.column("seen", .boolean).notNull().defaults(to: false)
        }
        try db.create(table: "scheduleConflict") { table in
            table.column("reminderId", .text).notNull().references("reminder", onDelete: .cascade)
            table.column("start", .datetime).notNull()
            table.column("end", .datetime).notNull()
            table.column("at", .datetime).notNull()
            table.primaryKey(["reminderId", "start", "end"])
        }
        try db.execute(sql: "UPDATE reminder SET fixed = 1 WHERE status = 'open' AND (autoRun IS NOT NULL OR firedAt IS NOT NULL)")
        // No stored schedule exists yet: the standard start of day stands in.
        let start = WorkSchedule.standard.start.minutes
        let rows = try Row.fetchAll(
            db, sql: "SELECT id, dueAt FROM reminder WHERE status = 'open' AND fixed = 0 AND dueAt > ?", arguments: [now]
        )
        for row in rows {
            let due: Date = row["dueAt"]
            let notBefore = calendar.date(byAdding: .minute, value: start, to: calendar.startOfDay(for: due)) ?? due
            try db.execute(sql: "UPDATE reminder SET notBefore = ? WHERE id = ?", arguments: [notBefore, row["id"] as String])
        }
    }
}
