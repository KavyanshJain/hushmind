import Foundation
import SQLite3

struct JournalTask: Identifiable, Equatable, Sendable {
    let id: UUID
    let entryID: UUID?
    let source: String
    let title: String
    let due: Date
    let isDone: Bool
    var alert = true
    var dueKind = "time"
    var automatic = false
    var zoneID: String? = nil

    var dueDescription: String {
        if dueKind == "none" { return "No deadline" }
        if dueKind == "time" { return due.formatted(date: .abbreviated, time: .shortened) }
        var format = Date.FormatStyle(date: .abbreviated, time: .omitted)
        format.timeZone = zoneID.flatMap(TimeZone.init(identifier:)) ?? .current
        return (dueKind == "before" ? "Before " : "By ") + due.formatted(format)
    }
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

    // Called inside the v5 transaction. Existing tasks intentionally retain NULL
    // timestamps. Removal of a journal entry also erases its linked task events.
    func migrateTaskHistory() throws {
        try execute("""
            ALTER TABLE journal_tasks ADD COLUMN created_at REAL;
            ALTER TABLE journal_tasks ADD COLUMN completed_at REAL;
            CREATE TABLE task_lifecycle (
                task_id TEXT NOT NULL,
                entry_id TEXT REFERENCES entries(id) ON DELETE CASCADE,
                action TEXT NOT NULL CHECK(action IN ('created','rescheduled','marked_done','cancelled')),
                recorded_at REAL NOT NULL,
                due REAL NOT NULL
            );
            CREATE INDEX task_events ON task_lifecycle(task_id, recorded_at);
            CREATE INDEX task_events_source ON task_lifecycle(entry_id) WHERE entry_id IS NOT NULL;
            CREATE TRIGGER task_created AFTER INSERT ON journal_tasks WHEN new.created_at IS NOT NULL BEGIN
                INSERT INTO task_lifecycle VALUES(new.id,new.entry_id,'created',new.created_at,new.due);
            END;
            CREATE TRIGGER task_rescheduled AFTER UPDATE OF due ON journal_tasks WHEN old.due<>new.due BEGIN
                INSERT INTO task_lifecycle VALUES(new.id,new.entry_id,'rescheduled',unixepoch('subsec'),new.due);
            END;
            CREATE TRIGGER task_marked AFTER UPDATE OF done ON journal_tasks WHEN old.done=0 AND new.done=1 BEGIN
                INSERT INTO task_lifecycle VALUES(new.id,new.entry_id,'marked_done',new.completed_at,new.due);
            END;
            CREATE TRIGGER task_cancelled BEFORE DELETE ON journal_tasks
            WHEN old.done=0 AND (old.entry_id IS NULL OR EXISTS(SELECT 1 FROM entries WHERE id=old.entry_id)) BEGIN
                INSERT INTO task_lifecycle VALUES(old.id,old.entry_id,'cancelled',unixepoch('subsec'),old.due);
            END;
            """)
    }

    private static let taskColumns = """
        id,entry_id,source,title,due,done,alert,due_kind,auto_key IS NOT NULL,
        (SELECT creation_zone FROM entries WHERE entries.id=journal_tasks.entry_id)
        """

    func reminderState() throws -> ReminderState {
        try lock.withLock {
            let tasks = try rows("""
                SELECT \(Self.taskColumns)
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
            try rows("SELECT \(Self.taskColumns) FROM journal_tasks WHERE id = ?",
                     [.uuid(id)], readTask).first
        }
    }

    func insertReminder(entryID: UUID?, source: String, title: String, due: Date) throws -> Bool {
        try lock.withLock {
            guard let entryID else {
                try run("INSERT INTO journal_tasks(id,source,title,due,created_at) VALUES (?, '', ?, ?, ?)",
                        [.uuid(UUID()), .text(title), .date(due), .date(Date())])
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
                INSERT INTO journal_tasks (id, entry_id, source, title, due, created_at) VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT (entry_id, source) DO NOTHING
                """, [.uuid(UUID()), .uuid(entryID), .text(source), .text(title), .date(due), .date(Date())])
            return sqlite3_changes(db) == 1
        }
    }

    func finishReminder(id: UUID) throws -> Bool {
        try lock.withLock {
            try run("UPDATE journal_tasks SET done = 1, completed_at = ? WHERE id = ? AND done = 0",
                    [.date(Date()), .uuid(id)])
            return sqlite3_changes(db) == 1
        }
    }

    func cancelReminder(id: UUID) throws -> Bool {
        try lock.withLock {
            try transaction {
                try run("""
                    INSERT OR IGNORE INTO declined_tasks
                    SELECT entry_id,auto_key FROM journal_tasks WHERE id=? AND done=0 AND auto_key IS NOT NULL
                    """, [.uuid(id)])
                if let title = try rows("SELECT title FROM journal_tasks WHERE id=? AND user_changed=1 AND auto_key IS NOT NULL AND done=0",
                                        [.uuid(id)], { string($0, 0) }).first {
                    let key = title.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
                    try run("INSERT OR IGNORE INTO declined_tasks SELECT entry_id,? FROM journal_tasks WHERE id=?",
                            [.text(key), .uuid(id)])
                }
                try run("DELETE FROM journal_tasks WHERE id = ? AND done = 0", [.uuid(id)])
                return sqlite3_changes(db) == 1
            }
        }
    }

    func renameTask(_ id: UUID, title: String) throws {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw ReviewError.invalid }
        try lock.withLock {
            try run("UPDATE journal_tasks SET title=?,user_changed=1 WHERE id=? AND done=0", [.text(title), .uuid(id)])
            guard sqlite3_changes(db) == 1 else { throw JournalStoreError.entryUnavailable }
        }
    }

    func moveReminder(id: UUID, to due: Date, title: String? = nil) throws -> Bool {
        try lock.withLock {
            try run("""
                UPDATE journal_tasks SET due = ?, user_changed=1, alert=1, due_kind='time', title = COALESCE(NULLIF(?, ''), title)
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
                           isDone: sqlite3_column_int(statement, 5) != 0,
                           alert: sqlite3_column_int(statement, 6) != 0, dueKind: string(statement, 7),
                           automatic: sqlite3_column_int(statement, 8) != 0, zoneID: string(statement, 9))
    }
}
