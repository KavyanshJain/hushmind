import Foundation
import SQLite3

struct JournalTask: Identifiable, Equatable, Sendable {
    let id: UUID
    let entryID: UUID?
    let source: String
    let title: String
    let due: Date
    let isDone: Bool
}

struct JournalReminderTime: Equatable, Sendable {
    let hour: Int
    let minute: Int

    init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    var components: DateComponents { DateComponents(hour: hour, minute: minute) }
}

struct ReminderState: Sendable {
    let tasks: [JournalTask]
    let journalTime: JournalReminderTime?
}

extension JournalStore {
    /// Called within the version 2 migration transaction.
    func migrateReminders() throws {
        try execute("""
            CREATE TABLE journal_tasks (
                id TEXT PRIMARY KEY NOT NULL,
                entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                source TEXT NOT NULL CHECK (length(source) > 0),
                title TEXT NOT NULL CHECK (length(title) > 0),
                due REAL NOT NULL,
                done INTEGER NOT NULL DEFAULT 0 CHECK (done IN (0, 1)),
                UNIQUE (entry_id, source)
            ) WITHOUT ROWID;
            CREATE INDEX journal_tasks_due ON journal_tasks (done, due, id);
            CREATE TABLE journal_reminder (
                singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                hour INTEGER NOT NULL CHECK (hour BETWEEN 0 AND 23),
                minute INTEGER NOT NULL CHECK (minute BETWEEN 0 AND 59)
            );
            """)
    }

    func migrateStandaloneTasks() throws {
        try transaction {
            try execute("""
                ALTER TABLE journal_tasks RENAME TO previous_tasks;
                CREATE TABLE journal_tasks (
                    id TEXT PRIMARY KEY NOT NULL,
                    entry_id TEXT REFERENCES entries(id) ON DELETE CASCADE,
                    source TEXT NOT NULL,
                    title TEXT NOT NULL CHECK (length(title) > 0),
                    due REAL NOT NULL,
                    done INTEGER NOT NULL DEFAULT 0 CHECK (done IN (0, 1)),
                    CHECK ((entry_id IS NULL AND source = '') OR (entry_id IS NOT NULL AND length(source) > 0)),
                    UNIQUE (entry_id, source)
                ) WITHOUT ROWID;
                INSERT INTO journal_tasks(id,entry_id,source,title,due,done)
                    SELECT id,entry_id,source,title,due,done FROM previous_tasks;
                DROP TABLE previous_tasks;
                CREATE INDEX journal_tasks_due ON journal_tasks (done, due, id);
                PRAGMA user_version = 3;
                """)
        }
    }

    func reminderState() throws -> ReminderState {
        try lock.withLock {
            let tasks = try rows("""
                SELECT id, entry_id, source, title, due, done
                FROM journal_tasks ORDER BY done, due, id
                """, [], readTask)
            let time = try rows("SELECT hour, minute FROM journal_reminder WHERE singleton = 1", []) { statement in
                guard let time = JournalReminderTime(hour: Int(sqlite3_column_int(statement, 0)),
                                                     minute: Int(sqlite3_column_int(statement, 1))) else {
                    throw JournalStoreError.database(SQLITE_CORRUPT)
                }
                return time
            }.first
            return ReminderState(tasks: tasks, journalTime: time)
        }
    }

    func reminderTask(_ id: UUID) throws -> JournalTask? {
        try lock.withLock {
            try rows("SELECT id, entry_id, source, title, due, done FROM journal_tasks WHERE id = ?",
                     [.uuid(id)], readTask).first
        }
    }

    func insertReminder(entryID: UUID?, source: String, title: String, due: Date) throws -> Bool {
        try lock.withLock {
            guard let entryID else {
                try run("INSERT INTO journal_tasks(id,source,title,due) VALUES (?, '', ?, ?)",
                        [.uuid(UUID()), .text(title), .date(due)])
                return true
            }
            guard try rows("""
                SELECT 1 FROM entries
                WHERE id = ? AND NOT EXISTS (
                    SELECT 1 FROM entry_reviews WHERE entry_id = entries.id AND excluded = 1
                )
                """, [.uuid(entryID)], {
                sqlite3_column_int($0, 0)
            }).first == 1 else { throw JournalStoreError.entryUnavailable }
            try run("""
                INSERT INTO journal_tasks (id, entry_id, source, title, due) VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (entry_id, source) DO NOTHING
                """, [.uuid(UUID()), .uuid(entryID), .text(source), .text(title), .date(due)])
            return sqlite3_changes(db) == 1
        }
    }

    func finishReminder(id: UUID) throws -> Bool {
        try lock.withLock {
            try run("UPDATE journal_tasks SET done = 1 WHERE id = ? AND done = 0", [.uuid(id)])
            return sqlite3_changes(db) == 1
        }
    }

    func moveReminder(id: UUID, to due: Date, title: String? = nil) throws -> Bool {
        try lock.withLock {
            try run("""
                UPDATE journal_tasks SET due = ?, title = COALESCE(NULLIF(?, ''), title)
                WHERE id = ? AND done = 0
                """, [.date(due), .text(title ?? ""), .uuid(id)])
            return sqlite3_changes(db) == 1
        }
    }

    func saveJournalReminder(_ time: JournalReminderTime?) throws {
        try lock.withLock {
            if let time {
                try run("""
                    INSERT INTO journal_reminder (singleton, hour, minute) VALUES (1, ?, ?)
                    ON CONFLICT (singleton) DO UPDATE SET hour = excluded.hour, minute = excluded.minute
                    """, [.integer(Int64(time.hour)), .integer(Int64(time.minute))])
            } else {
                try execute("DELETE FROM journal_reminder WHERE singleton = 1")
            }
        }
    }

    private func readTask(_ statement: OpaquePointer) throws -> JournalTask {
        let entryID = UUID(uuidString: string(statement, 1))
        guard let id = UUID(uuidString: string(statement, 0)),
              entryID != nil || sqlite3_column_type(statement, 1) == SQLITE_NULL else {
            throw JournalStoreError.database(SQLITE_CORRUPT)
        }
        return JournalTask(id: id, entryID: entryID, source: string(statement, 2),
                           title: string(statement, 3),
                           due: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
                           isDone: sqlite3_column_int(statement, 5) != 0)
    }
}
