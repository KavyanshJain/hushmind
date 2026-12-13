import CryptoKit
import Foundation
import SQLite3

enum MemoryStoreError: LocalizedError {
    case changed, restricted, invalid

    var errorDescription: String? {
        switch self {
        case .changed: "The memory or its evidence changed. Reopen it and check the current wording."
        case .restricted: "Check your memory permissions, exclusions and blocked topics."
        case .invalid: "Check the wording and dates, then try again."
        }
    }
}

extension JournalStore: PersonalMemoryStore {
    func memorySettings() throws -> MemorySettings {
        try lock.withLock { try transaction(readOnly: true) { try readMemorySettings() } }
    }

    private func readMemorySettings() throws -> MemorySettings {
        let terms = try rows("SELECT term FROM memory_blocks ORDER BY key", []) { string($0, 0) }
        guard let result = try rows("SELECT enabled,paused,history,epoch FROM memory_policy", [], {
            MemorySettings(enabled: sqlite3_column_int($0, 0) != 0, paused: sqlite3_column_int($0, 1) != 0,
                           allowHistory: sqlite3_column_int($0, 2) != 0, blockedTerms: terms,
                           epoch: Int(sqlite3_column_int64($0, 3)))
        }).first else { throw JournalStoreError.database(SQLITE_CORRUPT) }
        return result
    }

    /// Management is explicit, including when no automatic analysis is allowed.
    func memories(query: String, offset: Int, limit: Int) throws -> [PersonalMemory] {
        try lock.withLock {
            try transaction(readOnly: true) {
                try readMemories(query: query, offset: offset, limit: limit)
            }
        }
    }

    /// Analysis must use this gate. Unknown dates stay unknown, and the caller
    /// chooses the historical instant. Endpoints are exclusive at valid_until.
    func memoryContext(query: String, limit: Int, at instant: Date = Date()) throws -> [PersonalMemory] {
        try lock.withLock {
            try transaction(readOnly: true) {
                let settings = try readMemorySettings()
                guard settings.enabled, !settings.paused else { return [] }
                return try readMemories(query: query, offset: 0, limit: limit, instant: instant)
            }
        }
    }

    private func readMemories(query: String, offset: Int, limit: Int, instant: Date? = nil) throws -> [PersonalMemory] {
        var source = "memory_visible m"
        var filter = "1"
        var bindings: [Value] = []
        if let lookup = Self.searchExpression(query) {
            source += " JOIN memory_search ON memory_search.rowid=m.rowid"
            filter = "memory_search MATCH ?"
            bindings.append(.text(lookup))
        } else if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
        if let instant {
            filter += " AND m.confirmed=1 AND (m.valid_from IS NULL OR m.valid_from<=?) AND (m.valid_until IS NULL OR m.valid_until>?)"
            bindings += [.date(instant), .date(instant)]
        }
        bindings += [.integer(Int64(max(0, min(100, limit)))), .integer(Int64(max(0, offset)))]
        let priority = instant == nil ? "" : "m.corrected DESC,"
        return try rows("""
            SELECT m.id,m.version,m.text,m.confirmed,m.corrected,m.created,m.valid_from,m.valid_until,m.event
            FROM \(source) WHERE \(filter)
            ORDER BY \(priority)m.created DESC,m.id DESC LIMIT ? OFFSET ?
            """, bindings, readMemory)
    }

    private func readMemory(_ row: OpaquePointer) throws -> PersonalMemory {
        guard let id = UUID(uuidString: string(row, 0)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
        let sources = try rows("""
            SELECT a.id,a.memory_revision,a.text,a.created,a.kind FROM memory_evidence x
            JOIN memory_allowed a ON a.id=x.entry_id AND a.memory_revision=x.revision AND a.kind=x.kind
            WHERE x.memory_id=? ORDER BY a.created,a.id
            """, [.uuid(id)], readMemorySource)
        func date(_ index: Int32) -> Date? {
            sqlite3_column_type(row, index) == SQLITE_NULL ? nil : Date(timeIntervalSince1970: sqlite3_column_double(row, index))
        }
        return PersonalMemory(id: id, version: Int(sqlite3_column_int64(row, 1)), text: string(row, 2),
                              confirmed: sqlite3_column_int(row, 3) != 0, corrected: sqlite3_column_int(row, 4) != 0,
                              created: Date(timeIntervalSince1970: sqlite3_column_double(row, 5)),
                              validFrom: date(6), validUntil: date(7),
                              event: sqlite3_column_type(row, 8) == SQLITE_NULL ? nil : string(row, 8),
                              sources: sources)
    }

    func memorySources(query: String, offset: Int, limit: Int) throws -> [MemorySource] {
        try lock.withLock {
            var source = "memory_allowed a"
            var bindings: [Value] = []
            if let lookup = Self.searchExpression(query) {
                // Never match the original text of a corrected transcription.
                source += " JOIN entry_search ON entry_search.rowid=a.rowid WHERE entry_search MATCH ?"
                bindings.append(.text("text : (\(lookup))"))
            } else if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
            bindings += [.integer(Int64(max(0, min(100, limit)))), .integer(Int64(max(0, offset)))]
            return try rows("""
                SELECT a.id,a.memory_revision,a.text,a.created,a.kind FROM \(source)
                ORDER BY a.created DESC,a.rowid DESC LIMIT ? OFFSET ?
                """, bindings, readMemorySource)
        }
    }

    func readMemorySource(_ row: OpaquePointer) throws -> MemorySource {
        guard let id = UUID(uuidString: string(row, 0)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
        return MemorySource(id: id, revision: Int(sqlite3_column_int64(row, 1)), text: string(row, 2),
                            created: Date(timeIntervalSince1970: sqlite3_column_double(row, 3)), kind: string(row, 4))
    }

    func applyMemory(_ action: MemoryAction) throws {
        try lock.withLock {
            try transaction {
                switch action {
                case let .create(text, sources, event, start, end, epoch):
                    guard try readMemorySettings().epoch == epoch else { throw MemoryStoreError.changed }
                    try insertMemory(text, sources: sources, event: event, start: start, end: end, epoch: epoch)
                case let .revise(snapshot, text, edit, period):
                    let current = try currentMemory(snapshot)
                    let wording = try checkedWording(text)
                    let changed = !current.text.utf8.elementsEqual(wording.utf8)
                    if edit == .confirm && (changed || period != nil) { throw MemoryStoreError.changed }
                    if let period {
                        try validateInterval(period.start, period.end)
                        let event = try period.event.map(checkedWording)
                        try run("UPDATE memory_records SET event=?,valid_from=?,valid_until=? WHERE id=?",
                                [event.map(Value.text) ?? .null, period.start.map(Value.date) ?? .null,
                                 period.end.map(Value.date) ?? .null, .uuid(current.id)])
                    }
                    if changed || edit == .correct {
                        try suppress(current, reason: edit.rawValue)
                    }
                    try run("""
                        UPDATE memory_records SET text=?,version=version+1,confirmed=1,
                            corrected=max(corrected,?),modified=? WHERE id=?
                        """, [.text(wording), .integer(edit == .correct ? 1 : 0), .date(Date()), .uuid(current.id)])
                    try recordDecision(current.id, edit.rawValue)
                case let .remove(snapshot, reason):
                    let current = try currentMemory(snapshot)
                    try suppress(current, reason: reason.rawValue)
                    try run("DELETE FROM memory_records WHERE id=?", [.uuid(current.id)])
                case let .exclude(id):
                    try run("""
                        INSERT INTO entry_reviews(entry_id,excluded) VALUES(?,1)
                        ON CONFLICT(entry_id) DO UPDATE SET excluded=1
                        """, [.uuid(id)])
                case let .block(term):
                    let key = memoryKey(term)
                    guard !key.isEmpty else { throw MemoryStoreError.invalid }
                    try run("INSERT OR IGNORE INTO memory_blocks VALUES(?,?)",
                            [.text(key), .text(term.trimmingCharacters(in: .whitespacesAndNewlines))])
                    try execute("DELETE FROM memory_jobs")
                case let .unblock(term):
                    try run("DELETE FROM memory_blocks WHERE key=?", [.text(memoryKey(term))])
                case let .permissions(enabled, paused, history, epoch):
                    guard try readMemorySettings().epoch == epoch else { throw MemoryStoreError.changed }
                    func flag(_ value: Bool?) -> Value { value.map { .integer($0 ? 1 : 0) } ?? .null }
                    try execute("DELETE FROM memory_jobs")
                    try run("""
                        UPDATE memory_policy SET enabled=coalesce(?,enabled),
                            paused=coalesce(?,paused),history=coalesce(?,history)
                        """, [flag(enabled), flag(paused), flag(history)])
                case .reset:
                    try execute("DELETE FROM memory_jobs; DELETE FROM memory_records;")
                    try run("UPDATE memory_policy SET epoch=epoch+1,history=0,reset_at=?", [.date(Date())])
                }
            }
        }
    }

    private func currentMemory(_ snapshot: PersonalMemory) throws -> PersonalMemory {
        guard let record = try rows("""
            SELECT id,version,text,confirmed,corrected,created,valid_from,valid_until,event
            FROM memory_visible WHERE id=? AND version=?
            """, [.uuid(snapshot.id), .integer(Int64(snapshot.version))], readMemory).first else {
            throw MemoryStoreError.changed
        }
        return record
    }

    private func checkedWording(_ raw: String) throws -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw MemoryStoreError.invalid }
        guard try rows("SELECT 1 FROM memory_blocks WHERE instr(memory_key(?),key)>0 LIMIT 1",
                       [.text(text)], { _ in true }).isEmpty else { throw MemoryStoreError.restricted }
        return text
    }

    private func validateInterval(_ start: Date?, _ end: Date?) throws {
        guard [start, end].compactMap({ $0 }).allSatisfy({ $0.timeIntervalSince1970.isFinite }) else {
            throw MemoryStoreError.invalid
        }
        if let start, let end, end <= start { throw MemoryStoreError.invalid }
    }

    private func insertMemory(_ raw: String, sources: [MemorySource], event: String? = nil,
                      start: Date? = nil, end: Date? = nil, epoch: Int, automatic: Bool = false) throws {
        let wording = try checkedWording(raw)
        let event = try event.map(checkedWording)
        try validateInterval(start, end)
        guard Set(sources.map(\.id)).count == sources.count, sources.count <= 32 else { throw MemoryStoreError.invalid }
        for source in sources {
            guard let fresh = try rows("SELECT id,memory_revision,text,created,kind FROM memory_allowed WHERE id=?",
                                       [.uuid(source.id)], readMemorySource).first,
                  fresh == source, fresh.text.utf8.elementsEqual(source.text.utf8) else { throw MemoryStoreError.changed }
            if !automatic {
                try run("DELETE FROM memory_jobs WHERE entry_id=?", [.uuid(source.id)])
                try run("""
                    DELETE FROM memory_records WHERE confirmed=0 AND id IN
                        (SELECT memory_id FROM memory_evidence WHERE entry_id=?)
                    """, [.uuid(source.id)])
            }
        }
        let id = UUID(), now = Date()
        let method = automatic ? "quote" : (sources.isEmpty ? "manual" : "selection")
        try run("""
            INSERT INTO memory_records(id,epoch,text,event,valid_from,valid_until,created,modified,method,algorithm,confirmed)
            VALUES(?,?,?,?,?,?,?,?,?,1,?)
            """, [.uuid(id), .integer(Int64(epoch)), .text(wording), event.map(Value.text) ?? .null,
                  start.map(Value.date) ?? .null, end.map(Value.date) ?? .null, .date(now), .date(now),
                  .text(method), .integer(automatic ? 0 : 1)])
        for source in sources {
            try run("INSERT INTO memory_evidence VALUES(?,?,?,?)",
                    [.uuid(id), .uuid(source.id), .integer(Int64(source.revision)), .text(source.kind)])
        }
        try recordDecision(id, "create")
    }

    private func recordDecision(_ id: UUID, _ action: String) throws {
        try run("INSERT INTO memory_versions SELECT id,version,?,modified FROM memory_records WHERE id=?",
                [.text(action), .uuid(id)])
    }

    func rebuildMemoryIndex() throws {
        try lock.withLock {
            try transaction {
                try execute("INSERT INTO memory_search(memory_search) VALUES('rebuild')")
            }
        }
    }

    private func memoryDigest(_ text: String) throws -> String {
        guard let salt = try rows("SELECT salt FROM memory_policy", [], { string($0, 0) }).first else {
            throw JournalStoreError.database(SQLITE_CORRUPT)
        }
        return Data(SHA256.hash(data: Data((salt + memoryKey(text)).utf8))).base64EncodedString()
    }

    private func suppress(_ item: PersonalMemory, reason: String) throws {
        let digest = try memoryDigest(item.text)
        // Dismissal applies to this particular evidence. Other decisions also
        // prevent exact replay from another entry. Never store the old wording.
        let scopes = reason == "dismiss" && !item.sources.isEmpty ? item.sources.map(\.id.uuidString) : [""]
        for scope in scopes {
            try run("INSERT OR REPLACE INTO memory_suppressions VALUES(?,?,?)",
                    [.text(digest), .text(scope), .text(reason)])
        }
        if ["correct", "forget", "reject"].contains(reason) {
            for source in item.sources {
                try run("INSERT OR IGNORE INTO memory_source_veto VALUES(?)", [.uuid(source.id)])
            }
        }
        if ["forget", "reject", "delete", "correct"].contains(reason) {
            // No semantic equivalence detector. Older paraphrases must require
            // manual selection, even if retrospective processing is later enabled.
            try run("UPDATE memory_policy SET auto_cutoff=max(coalesce(auto_cutoff,?),?)", [.date(Date()), .date(Date())])
            try run("DELETE FROM memory_records WHERE confirmed=0 AND id<>?", [.uuid(item.id)])
            try execute("DELETE FROM memory_jobs")
        }
    }
}

/// An opt-in, explicitly queued extractive experiment. There is no automatic
/// scheduler. A job can propose exactly one current passage, never replacement
/// text, instructions, or content from an arbitrary caller or another memory.
struct MemoryWork: Sendable {
    let source: MemorySource
    fileprivate let epoch: Int
    fileprivate let token: UUID
}

extension JournalStore {
    private func quoteInput(_ id: UUID) throws -> MemorySource? {
        guard let source = try rows("""
            SELECT a.id,a.memory_revision,a.text,a.created,a.kind FROM memory_allowed a
            WHERE a.id=? AND (SELECT enabled AND NOT paused AND (auto_cutoff IS NULL OR a.created>auto_cutoff)
                              FROM memory_policy)
            AND NOT EXISTS(SELECT 1 FROM memory_source_veto WHERE entry_id=a.id)
            AND NOT EXISTS(SELECT 1 FROM memory_evidence WHERE entry_id=a.id)
            """, [.uuid(id)], readMemorySource).first, !memoryKey(source.text).isEmpty else { return nil }
        let denied = try rows("SELECT 1 FROM memory_suppressions WHERE digest=? AND scope IN ('',?)",
                              [.text(try memoryDigest(source.text)), .uuid(id)]) { _ in true }
        return denied.isEmpty ? source : nil
    }

    @discardableResult
    func queueMemoryJob(sourceID: UUID) throws -> Bool {
        try lock.withLock {
            try transaction {
                guard let source = try quoteInput(sourceID) else { return false }
                try run("""
                    INSERT OR IGNORE INTO memory_jobs(entry_id,epoch,revision)
                    SELECT ?,epoch,? FROM memory_policy
                    """, [.uuid(source.id), .integer(Int64(source.revision))])
                return sqlite3_changes(db) == 1
            }
        }
    }

    func beginMemoryJob() throws -> MemoryWork? {
        try lock.withLock {
            try transaction {
                guard let id = try rows("""
                    SELECT entry_id FROM memory_jobs WHERE token IS NULL ORDER BY rowid LIMIT 1
                    """, [], { UUID(uuidString: string($0, 0)) }).first ?? nil else { return nil }
                let epoch = try readMemorySettings().epoch
                let token = UUID()
                if let source = try quoteInput(id) {
                    try run("""
                        UPDATE memory_jobs SET token=? WHERE entry_id=? AND epoch=? AND revision=? AND token IS NULL
                        """, [.uuid(token), .uuid(id), .integer(Int64(epoch)), .integer(Int64(source.revision))])
                    if sqlite3_changes(db) == 1 { return MemoryWork(source: source, epoch: epoch, token: token) }
                }
                try run("DELETE FROM memory_jobs WHERE entry_id=?", [.uuid(id)])
                return nil
            }
        }
    }

    @discardableResult
    func completeMemoryJob(_ work: MemoryWork) throws -> Bool {
        try lock.withLock {
            try transaction {
                try run("""
                    DELETE FROM memory_jobs WHERE entry_id=? AND token=? AND revision=?
                        AND epoch=? AND epoch=(SELECT epoch FROM memory_policy)
                    """, [.uuid(work.source.id), .uuid(work.token), .integer(Int64(work.source.revision)),
                          .integer(Int64(work.epoch))])
                guard sqlite3_changes(db) == 1, let source = try quoteInput(work.source.id),
                      source == work.source, source.text.utf8.elementsEqual(work.source.text.utf8) else { return false }
                try insertMemory(source.text, sources: [source], epoch: work.epoch, automatic: true)
                return true
            }
        }
    }
}
