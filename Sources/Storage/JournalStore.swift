import Darwin
import Foundation
import SQLite3

enum JournalStoreError: LocalizedError {
    case database(Int32)
    case unsupportedSchema
    case invalidRecording
    case recordingUnavailable
    case recordingCleanup
    case entryUnavailable

    var errorDescription: String? {
        switch self {
        case .database: "Hushmind couldn’t open or update the journal."
        case .unsupportedSchema: "This journal was created by a newer version of Hushmind."
        case .invalidRecording: "Hushmind couldn’t save this temporary recording."
        case .recordingUnavailable: "The recording is unavailable."
        case .recordingCleanup: "Hushmind couldn’t remove all of the requested recording files. It will retry when the journal reopens."
        case .entryUnavailable: "This journal entry is unavailable."
        }
    }
}

/// A capture begun on one mount cannot be replayed for another entry or vault.
struct MemoryCapture: Sendable {
    fileprivate let mount: UUID
    fileprivate let entry: UUID
    fileprivate let consentRevision: Int64
    fileprivate let barrier: Int64
}

/// A journal store lives for one mount of the protected vault. Calls may come from
/// different executors, but the connection and associated file operations share one lock.
final class JournalStore: @unchecked Sendable {
    let lock = NSLock()
    let db: OpaquePointer
    private let audioDirectory: URL
    private let stagingDirectory: URL
    private let files = FileManager.default
    private let mountID = UUID()

    init(root: URL) throws {
        guard let canonicalRoot = Self.realPath(root) else { throw JournalStoreError.invalidRecording }
        let root = URL(fileURLWithPath: canonicalRoot, isDirectory: true)
        audioDirectory = root.appendingPathComponent("Audio", isDirectory: true)
        stagingDirectory = root.appendingPathComponent("Staging", isDirectory: true)
        for directory in [audioDirectory, stagingDirectory] {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw JournalStoreError.invalidRecording
            }
        }

        var connection: OpaquePointer?
        let database = root.appendingPathComponent("Journal.sqlite3")
        let status = sqlite3_open_v2(database.path, &connection,
                                     SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW,
                                     nil)
        guard status == SQLITE_OK, let connection else {
            sqlite3_close(connection)
            throw JournalStoreError.database(status)
        }
        db = connection

        try check(sqlite3_busy_timeout(db, 3_000))
        try registerMoodSQLFunctions()
        try registerMemorySQLFunctions()
        let journalMode = try rows("PRAGMA journal_mode = WAL", []) { string($0, 0) }.first
        guard journalMode == "wal" else { throw JournalStoreError.database(SQLITE_CANTOPEN) }
        try execute("""
            PRAGMA foreign_keys = ON;
            PRAGMA temp_store = MEMORY;
            PRAGMA synchronous = FULL;
            PRAGMA fullfsync = ON;
            PRAGMA checkpoint_fullfsync = ON;
            """)
        #if MEMORY_INTEGRITY_TEST
        try installMemoryFaults()
        #endif
        try migrate()
        try migrateMemory()
        try execute("CREATE TABLE IF NOT EXISTS weekly_state (id INTEGER PRIMARY KEY CHECK(id=1), payload TEXT NOT NULL)")
        try execute("UPDATE memory_jobs SET token = NULL WHERE token IS NOT NULL")
        try execute("UPDATE entries SET status = 'pending', lease = NULL WHERE status = 'processing'")
        try? drainFileRemovals()
        try removeUnreferencedAudio()
    }

    deinit { sqlite3_close(db) }

    static let entryColumns = """
        e.id,e.created,e.text,e.original,e.kind,e.status,e.audio IS NOT NULL,e.creation_zone,
        e.reading,COALESCE((SELECT excluded FROM entry_reviews WHERE entry_id=e.id),0),e.completed_count,
        (SELECT organization FROM entry_reviews WHERE entry_id=e.id AND excluded=0)
        """

    func list(query: String, offset: Int, limit: Int) throws -> [JournalEntry] {
        guard limit > 0 else { return [] }
        return try lock.withLock {
            let lookup = Self.searchExpression(query)
            let source: String
            var bindings: [Value] = []
            if let lookup {
                source = """
                    FROM entry_search JOIN entries AS e ON e.rowid = entry_search.rowid
                    WHERE entry_search MATCH ?
                    """
                bindings.append(.text(lookup))
            } else {
                guard query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
                source = "FROM entries AS e"
            }
            bindings.append(contentsOf: [.integer(Int64(limit)), .integer(Int64(max(0, offset)))])
            func page(recentOnly: Bool) throws -> [JournalEntry] {
                // Common prefixes can match the whole journal. Restrict FTS to
                // the newest indexed dates, including ties and out-of-order saves.
                let recent = recentOnly ? """
                    WITH recent AS MATERIALIZED (
                        SELECT rowid FROM entries ORDER BY created DESC, rowid DESC LIMIT 512
                    )
                    """ : ""
                let scope = recentOnly ? """
                    AND entry_search.rowid >= (SELECT min(rowid) FROM recent)
                    AND e.rowid IN (SELECT rowid FROM recent)
                    """ : ""
                return try rows("""
                    \(recent)
                    SELECT \(Self.entryColumns)
                    \(source)
                    \(scope)
                    ORDER BY e.created DESC, e.rowid DESC
                    LIMIT ? OFFSET ?
                    """, bindings, readEntry)
            }
            if lookup != nil, limit <= 512, max(0, offset) <= 512 - limit {
                let newest = try page(recentOnly: true)
                if newest.count == limit { return newest }
            }
            // Sparse hits and later pages retain the original unrestricted path.
            return try page(recentOnly: false)
        }
    }

    func readEntry(_ row: OpaquePointer) throws -> JournalEntry {
        guard let id = UUID(uuidString: string(row, 0)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
        return JournalEntry(id: id, created: Date(timeIntervalSince1970: sqlite3_column_double(row, 1)),
                            text: string(row, 2), original: string(row, 3), kind: string(row, 4),
                            status: string(row, 5), hasAudio: sqlite3_column_int(row, 6) != 0,
                            creationZoneID: sqlite3_column_type(row, 7) == SQLITE_NULL ? nil : string(row, 7),
                            organized: sqlite3_column_type(row, 8) == SQLITE_NULL ? nil : string(row, 8),
                            excluded: sqlite3_column_int(row, 9) != 0, completedCount: Int(sqlite3_column_int(row, 10)),
                            priorOrganization: sqlite3_column_type(row, 11) == SQLITE_NULL ? nil : string(row, 11))
    }

    func entry(id: UUID) throws -> JournalEntry? {
        try lock.withLock {
            try rows("""
                SELECT \(Self.entryColumns) FROM entries e WHERE e.id = ?
                """, [.uuid(id)], readEntry).first
        }
    }

    /// Call before starting audio input or dispatching a delayed text save.
    func memoryCapture(id: UUID) throws -> MemoryCapture {
        try lock.withLock {
            guard let snapshot = try rows("""
                SELECT CASE WHEN enabled AND NOT paused THEN consent_revision ELSE 0 END,barrier
                FROM memory_policy
                """, [], { MemoryCapture(mount: mountID, entry: id,
                                          consentRevision: sqlite3_column_int64($0, 0),
                                          barrier: sqlite3_column_int64($0, 1)) }).first else {
                throw JournalStoreError.database(SQLITE_CORRUPT)
            }
            return snapshot
        }
    }

    private func captureValues(_ capture: MemoryCapture?, id: UUID) -> [Value] {
        guard let capture, capture.entry == id, capture.mount == mountID else {
            return [.integer(0), .integer(0)]
        }
        return [.integer(capture.consentRevision), .integer(capture.barrier)]
    }

    func saveText(id: UUID, text: String) throws {
        try saveText(id: id, text: text, capture: memoryCapture(id: id))
    }

    func saveText(id: UUID, text: String, capture: MemoryCapture?) throws {
        try lock.withLock {
            try run("""
                INSERT INTO entries (id, created, text, original, kind, status, creation_zone, memory_epoch, memory_barrier, analysis_live, progress_consent)
                VALUES (?, ?, ?, ?, 'text', 'none', ?,
                    (SELECT CASE WHEN enabled AND NOT paused AND consent_revision=? THEN epoch ELSE 0 END FROM memory_policy),?,1,(SELECT consent_revision FROM memory_policy))
                ON CONFLICT(id) DO NOTHING
                """, [.uuid(id), .date(Date()), .text(text), .text(text), .text(TimeZone.current.identifier)]
                     + captureValues(capture, id: id))
            if sqlite3_changes(db) == 0 {
                try requireKind(id, "text")
            }
        }
    }

    func saveAudio(id: UUID, staged: URL, transcribe: Bool, recordedAt: Date = Date(),
                   zone: TimeZone = .current, capture: MemoryCapture? = nil) throws {
        try lock.withLock {
            if let kind = try entryKind(id) {
                guard kind == "voice" else { throw JournalStoreError.entryUnavailable }
                return
            }

            let stage = staged.standardizedFileURL
            let stageName = stage.lastPathComponent
            guard staged.isFileURL, stageName.hasSuffix(".wav"),
                  Self.realPath(stage.deletingLastPathComponent()) == stagingDirectory.path,
                  let values = try? stage.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true else {
                throw JournalStoreError.invalidRecording
            }

            let name = UUID().uuidString + ".wav"
            let audio = audioDirectory.appendingPathComponent(name)
            // A second name on the same volume keeps the staged file available
            // until the entry and its pending job have committed.
            do {
                try Self.syncRecording(stage)
                try files.linkItem(at: stage, to: audio)
                try Self.syncDirectory(audioDirectory)
                try transaction {
                    try run("""
                        INSERT INTO entries (id, created, text, original, kind, status, audio, creation_zone, memory_epoch, memory_barrier, analysis_live, progress_consent)
                        VALUES (?, ?, '', '', 'voice', ?, ?, ?,
                                (SELECT CASE WHEN enabled AND NOT paused AND consent_revision=? THEN epoch ELSE 0 END FROM memory_policy),?,?,(SELECT consent_revision FROM memory_policy))
                        """, [.uuid(id), .date(recordedAt), .text(transcribe ? "pending" : "none"),
                              .text(name), .text(zone.identifier)] + captureValues(capture, id: id) + [.integer(capture?.entry == id && capture?.mount == mountID ? 1 : 0)])
                    try run("INSERT OR IGNORE INTO file_removals (directory, name) VALUES ('staging', ?)",
                            [.text(stageName)])
                }
            } catch {
                // Reopening reconciles the extra name against the committed
                // database, including after ambiguous I/O or power failures.
                if let existing = try? rows("SELECT 1 FROM entries WHERE id = ?", [.uuid(id)], {
                    sqlite3_column_int($0, 0)
                }), existing.isEmpty {
                    try? removeFile(audio, from: audioDirectory)
                }
                throw error
            }
            try? drainFileRemovals(stagedName: stageName)
        }
    }

    func update(id: UUID, text: String) throws {
        try update(id: id, text: text, capture: memoryCapture(id: id))
    }

    func update(id: UUID, text: String, capture: MemoryCapture?) throws {
        try lock.withLock {
            // A manual edit adds new words. Never upgrade the eligibility of
            // old wording, and revoke on pause, stale draft or unknown origin.
            let revision = captureValues(capture, id: id)[0]
            try run("""
                UPDATE entries SET text=?,edited=1,reading=NULL,
                    memory_epoch=CASE WHEN text<>? AND NOT EXISTS(
                        SELECT 1 FROM memory_policy WHERE enabled AND NOT paused AND consent_revision=?)
                        THEN 0 ELSE memory_epoch END,
                    memory_history_grant=CASE WHEN text<>? AND NOT EXISTS(
                        SELECT 1 FROM memory_policy WHERE enabled AND NOT paused AND consent_revision=?)
                        THEN (SELECT history_grant FROM memory_policy) ELSE memory_history_grant END
                WHERE id=?
                """, [.text(text), .text(text), revision, .text(text), revision, .uuid(id)])
            guard sqlite3_changes(db) == 1 else { throw JournalStoreError.entryUnavailable }
        }
    }

    func claim() throws -> SpeechJob? {
        try lock.withLock {
            try transaction {
                let candidate = try rows("""
                    SELECT id, audio
                    FROM entries
                    WHERE status = 'pending' AND audio IS NOT NULL
                    AND NOT EXISTS (SELECT 1 FROM entries WHERE status = 'processing')
                    ORDER BY created, rowid
                    LIMIT 1
                    """, []) { stmt in
                    guard let id = UUID(uuidString: string(stmt, 0)) else {
                        throw JournalStoreError.database(SQLITE_CORRUPT)
                    }
                    return (id, string(stmt, 1))
                }.first
                guard let (id, name) = candidate else { return nil }
                let token = UUID()
                try run("UPDATE entries SET status = 'processing', lease = ? WHERE id = ?",
                        [.uuid(token), .uuid(id)])
                return SpeechJob(id: id, audio: audioDirectory.appendingPathComponent(name), token: token)
            }
        }
    }

    func complete(_ job: SpeechJob, text: String) throws {
        try lock.withLock {
            try run("""
                UPDATE entries
                SET original = ?, text = CASE WHEN edited = 0 THEN ? ELSE text END,
                    status = 'done', lease = NULL
                WHERE id = ? AND status = 'processing' AND lease = ?
                """, [.text(text), .text(text), .uuid(job.id), .uuid(job.token)])
        }
    }

    func fail(_ job: SpeechJob) throws {
        try endLease(job, status: "failed")
    }

    func release(_ job: SpeechJob) throws {
        try endLease(job, status: "pending")
    }

    func retry(id: UUID) throws {
        try lock.withLock {
            try run("""
                UPDATE entries SET status = 'pending'
                WHERE id = ? AND status IN ('failed', 'none') AND audio IS NOT NULL
                """, [.uuid(id)])
            if sqlite3_changes(db) == 0 {
                // Repeated retry requests are safe, including after completion.
                let available = try rows("SELECT audio IS NOT NULL OR status = 'done' FROM entries WHERE id = ?",
                                         [.uuid(id)]) { sqlite3_column_int($0, 0) != 0 }.first
                guard available == true else { throw JournalStoreError.recordingUnavailable }
            }
        }
    }

    func recordingURL(id: UUID) throws -> URL {
        try lock.withLock {
            let names = try rows("SELECT audio FROM entries WHERE id = ? AND audio IS NOT NULL", [.uuid(id)]) { string($0, 0) }
            guard let name = names.first else { throw JournalStoreError.recordingUnavailable }
            return audioDirectory.appendingPathComponent(name)
        }
    }

    @discardableResult
    func pruneAudio(olderThan: Date, includeAudioOnly: Bool = false) throws -> Bool {
        try lock.withLock {
            var changed = false
            let predicate = includeAudioOnly ? "status IN ('done','none') AND created <= ?" : "status = 'done' AND created <= ?"
            try transaction {
                try enqueueAudio(where: predicate, bindings: [.date(olderThan)])
                try run("UPDATE entries SET audio = NULL WHERE \(predicate) AND audio IS NOT NULL", [.date(olderThan)])
                changed = sqlite3_changes(db) > 0
            }
            try drainFileRemovals()
            return changed
        }
    }

    func clearAudio() throws {
        try lock.withLock {
            try transaction {
                try enqueueAudio(where: "1", bindings: [])
                try execute("""
                    UPDATE entries
                    SET audio = NULL, lease = NULL,
                        status = CASE WHEN status = 'done' THEN status ELSE 'none' END
                    WHERE audio IS NOT NULL
                    """)
            }
            try drainFileRemovals()
        }
    }

    func delete(id: UUID) throws {
        try lock.withLock {
            try transaction {
                try enqueueAudio(where: "id = ?", bindings: [.uuid(id)])
                try run("DELETE FROM entries WHERE id = ?", [.uuid(id)])
            }
            try drainFileRemovals()
        }
    }

    private func migrate() throws {
        let version = try rows("PRAGMA user_version", []) { sqlite3_column_int($0, 0) }.first ?? 0
        switch version {
        case 4, 5, 6, 7, 8, 9, 10:
            return
        case 3:
            try migrateMoods()
            return
        case 2:
            try migrateStandaloneTasks()
            try migrateMoods()
            return
        case 1:
            break
        case 0:
            try transaction {
                try execute("""
                    CREATE TABLE entries (
                        rowid INTEGER PRIMARY KEY,
                        id TEXT UNIQUE NOT NULL,
                        created REAL NOT NULL,
                        text TEXT NOT NULL,
                        original TEXT NOT NULL,
                        edited INTEGER NOT NULL DEFAULT 0 CHECK (edited IN (0, 1)),
                        kind TEXT NOT NULL CHECK (kind IN ('text', 'voice')),
                        status TEXT NOT NULL CHECK (status IN ('none', 'pending', 'processing', 'failed', 'done')),
                        audio TEXT,
                        lease TEXT,
                        CHECK ((status = 'processing') = (lease IS NOT NULL)),
                        CHECK (status NOT IN ('pending', 'processing', 'failed') OR audio IS NOT NULL)
                    );
                    CREATE INDEX entries_timeline ON entries (created DESC, rowid DESC);
                    CREATE INDEX entries_pending ON entries (created, rowid) WHERE status = 'pending';
                    CREATE UNIQUE INDEX entries_processing ON entries (status) WHERE status = 'processing';
                    CREATE INDEX entries_audio ON entries (audio) WHERE audio IS NOT NULL;
                    CREATE INDEX entries_retention ON entries (created) WHERE status = 'done' AND audio IS NOT NULL;

                    CREATE TABLE file_removals (
                        directory TEXT NOT NULL CHECK (directory IN ('audio', 'staging')),
                        name TEXT NOT NULL,
                        PRIMARY KEY (directory, name)
                    ) WITHOUT ROWID;

                    CREATE VIRTUAL TABLE entry_search USING fts5(
                        text, original, content = 'entries', content_rowid = 'rowid',
                        tokenize = 'unicode61 remove_diacritics 2', prefix = '2 3'
                    );
                    CREATE TRIGGER entries_search_insert AFTER INSERT ON entries BEGIN
                        INSERT INTO entry_search (rowid, text, original)
                        VALUES (new.rowid, new.text, new.original);
                    END;
                    CREATE TRIGGER entries_search_delete AFTER DELETE ON entries BEGIN
                        INSERT INTO entry_search (entry_search, rowid, text, original)
                        VALUES ('delete', old.rowid, old.text, old.original);
                    END;
                    CREATE TRIGGER entries_search_update AFTER UPDATE OF text, original ON entries
                    WHEN old.text <> new.text OR old.original <> new.original BEGIN
                        INSERT INTO entry_search (entry_search, rowid, text, original)
                        VALUES ('delete', old.rowid, old.text, old.original);
                        INSERT INTO entry_search (rowid, text, original)
                        VALUES (new.rowid, new.text, new.original);
                    END;
                    PRAGMA user_version = 1;
                    """)
            }
        default:
            throw JournalStoreError.unsupportedSchema
        }
        try transaction {
            // Age-based retention also covers audio-only entries. Restrict the scan to
            // recordings so opening a large written journal does not walk its timeline.
            try execute("""
                ALTER TABLE entries ADD COLUMN creation_zone TEXT;
                DROP INDEX entries_retention;
                CREATE INDEX entries_retention ON entries(created)
                WHERE audio IS NOT NULL;
                """)
            try migrateReview()
            try migrateReminders()
            try execute("PRAGMA user_version = 2")
        }
        try migrateStandaloneTasks()
        try migrateMoods()
    }

    private func entryKind(_ id: UUID) throws -> String? {
        try rows("SELECT kind FROM entries WHERE id = ?", [.uuid(id)]) { string($0, 0) }.first
    }

    private func endLease(_ job: SpeechJob, status: String) throws {
        try lock.withLock {
            try run("""
                UPDATE entries SET status = ?, lease = NULL
                WHERE id = ? AND status = 'processing' AND lease = ?
                """, [.text(status), .uuid(job.id), .uuid(job.token)])
        }
    }

    private func requireKind(_ id: UUID, _ kind: String) throws {
        guard try entryKind(id) == kind else { throw JournalStoreError.entryUnavailable }
    }

    private func enqueueAudio(where predicate: String, bindings: [Value]) throws {
        try run("""
            INSERT OR IGNORE INTO file_removals (directory, name)
            SELECT 'audio', audio FROM entries WHERE audio IS NOT NULL AND (\(predicate))
            """, bindings)
    }

    private func drainFileRemovals(stagedName: String? = nil) throws {
        // A failure retains the request so it can be retried after relaunch.
        let filter = stagedName == nil ? "" : " WHERE directory = 'staging' AND name = ?"
        let bindings = stagedName.map { [Value.text($0)] } ?? []
        let removals = try rows("SELECT directory, name FROM file_removals" + filter, bindings) {
            (string($0, 0), string($0, 1))
        }
        guard !removals.isEmpty else { return }
        var deleted: [(String, String)] = []
        for (location, group) in Dictionary(grouping: removals, by: { $0.0 }) {
            let directory = location == "audio" ? audioDirectory : stagingDirectory
            let unlinked = group.filter { _, name in
                guard name.hasSuffix(".wav"), !name.contains("/") else { return false }
                return Self.unlinkFile(directory.appendingPathComponent(name))
            }
            guard !unlinked.isEmpty, (try? Self.syncDirectory(directory)) != nil else { continue }
            deleted.append(contentsOf: unlinked)
        }
        if !deleted.isEmpty {
            try transaction {
                for (location, name) in deleted {
                    try run("DELETE FROM file_removals WHERE directory = ? AND name = ?",
                            [.text(location), .text(name)])
                }
            }
        }
        guard deleted.count == removals.count else { throw JournalStoreError.recordingCleanup }
    }

    private func removeUnreferencedAudio() throws {
        let active = Set(try rows("SELECT audio FROM entries WHERE audio IS NOT NULL", []) { string($0, 0) })
        let listed = try files.contentsOfDirectory(at: audioDirectory, includingPropertiesForKeys: nil)
        for file in listed where file.pathExtension == "wav" {
            let name = file.lastPathComponent
            guard !active.contains(name), UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil else {
                continue
            }
            _ = Self.unlinkFile(file)
        }
    }

    private func removeFile(_ file: URL, from directory: URL) throws {
        guard Self.unlinkFile(file) else { throw JournalStoreError.recordingCleanup }
        try Self.syncDirectory(directory)
    }

    private static func unlinkFile(_ file: URL) -> Bool {
        file.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return unlink(path) == 0 || errno == ENOENT
        }
    }

    private static func realPath(_ url: URL) -> String? {
        guard url.isFileURL else { return nil }
        return url.withUnsafeFileSystemRepresentation { path in
            guard let path, let canonical = realpath(path, nil) else { return nil }
            defer { free(canonical) }
            return String(cString: canonical)
        }
    }

    private static func syncRecording(_ url: URL) throws {
        let fd = url.withUnsafeFileSystemRepresentation { open($0!, O_RDONLY | O_CLOEXEC | O_NOFOLLOW) }
        guard fd >= 0 else { throw JournalStoreError.invalidRecording }
        defer { close(fd) }
        guard fcntl(fd, F_FULLFSYNC) == 0 else { throw JournalStoreError.invalidRecording }
    }

    private static func syncDirectory(_ url: URL) throws {
        let fd = url.withUnsafeFileSystemRepresentation { open($0!, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW) }
        guard fd >= 0 else { throw JournalStoreError.recordingCleanup }
        defer { close(fd) }
        guard fsync(fd) == 0 else { throw JournalStoreError.recordingCleanup }
    }

    static func searchExpression(_ input: String) -> String? {
        let words = input.split { character in
            !character.isLetter && !character.isNumber
        }
        guard !words.isEmpty else { return nil }
        return words.enumerated().map { index, word in
            let suffix = index == words.count - 1 ? "*" : ""
            return "\"\(word)\"\(suffix)"
        }.joined(separator: " AND ")
    }

    enum Value {
        case null
        case text(String)
        case real(Double)
        case integer(Int64)

        static func uuid(_ value: UUID) -> Self { .text(value.uuidString) }
        static func date(_ value: Date) -> Self { .real(value.timeIntervalSince1970) }
    }

    func transaction<T>(readOnly: Bool = false, notify: Bool = true, _ operation: () throws -> T) throws -> T {
        try execute(readOnly ? "BEGIN DEFERRED" : "BEGIN IMMEDIATE")
        do {
            let result = try operation()
            try execute("COMMIT")
            #if HUSHMIND_LAB
            if notify && !readOnly { NotificationCenter.default.post(name: .journalCommitted, object: self) }
            #endif
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func execute(_ sql: String) throws {
        try check(sqlite3_exec(db, sql, nil, nil, nil))
    }

    func run(_ sql: String, _ bindings: [Value]) throws {
        try withStatement(sql, bindings) { statement in
            let status = sqlite3_step(statement)
            guard status == SQLITE_DONE else { throw JournalStoreError.database(status) }
        }
        #if HUSHMIND_LAB
        // Edits and entry exclusions can commit in a single statement.
        if sqlite3_get_autocommit(db) != 0 && sqlite3_changes(db) > 0 {
            NotificationCenter.default.post(name: .journalCommitted, object: self)
        }
        #endif
    }

    func rows<T>(_ sql: String, _ bindings: [Value],
                         _ read: (OpaquePointer) throws -> T) throws -> [T] {
        var results: [T] = []
        try visitRows(sql, bindings) { results.append(try read($0)) }
        return results
    }

    func visitRows(_ sql: String, _ bindings: [Value], _ visit: (OpaquePointer) throws -> Void) throws {
        try withStatement(sql, bindings) { statement in
            var status = sqlite3_step(statement)
            while status == SQLITE_ROW {
                try visit(statement)
                status = sqlite3_step(statement)
            }
            guard status == SQLITE_DONE else { throw JournalStoreError.database(status) }
        }
    }

    private func withStatement<T>(_ sql: String, _ bindings: [Value],
                                  _ operation: (OpaquePointer) throws -> T) throws -> T {
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(db, sql, -1, &statement, nil))
        guard let statement else { throw JournalStoreError.database(SQLITE_MISUSE) }
        defer { sqlite3_finalize(statement) }
        for (offset, binding) in bindings.enumerated() {
            let index = Int32(offset + 1)
            let status: Int32
            switch binding {
            case .null:
                status = sqlite3_bind_null(statement, index)
            case let .text(value):
                let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                status = value.withCString {
                    sqlite3_bind_text64(statement, index, $0, UInt64(value.utf8.count), copy, UInt8(SQLITE_UTF8))
                }
            case let .integer(value):
                status = sqlite3_bind_int64(statement, index, value)
            case let .real(value):
                status = sqlite3_bind_double(statement, index, value)
            }
            try check(status)
        }
        return try operation(statement)
    }

    func string(_ statement: OpaquePointer, _ column: Int32) -> String {
        guard let value = sqlite3_column_text(statement, column) else { return "" }
        let count = Int(sqlite3_column_bytes(statement, column))
        return String(decoding: UnsafeBufferPointer(start: value, count: count), as: UTF8.self)
    }

    private func check(_ status: Int32) throws {
        guard status == SQLITE_OK else { throw JournalStoreError.database(status) }
    }
}
