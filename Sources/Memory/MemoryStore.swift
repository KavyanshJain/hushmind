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
        guard let result = try rows("SELECT enabled,paused,history,epoch,legacy_links FROM memory_policy", [], {
            MemorySettings(enabled: sqlite3_column_int($0, 0) != 0, paused: sqlite3_column_int($0, 1) != 0,
                           allowHistory: sqlite3_column_int($0, 2) != 0, hasLegacyLinks: sqlite3_column_int($0, 4) != 0,
                           blockedTerms: terms,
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
            // A manual link conveys no permission to use a historical source in context.
            filter += """
                 AND NOT EXISTS(SELECT 1 FROM memory_manual_links g WHERE g.memory_id=m.id
                     AND NOT EXISTS(SELECT 1 FROM memory_allowed a WHERE a.id=g.entry_id))
                """
            bindings += [.date(instant), .date(instant)]
        }
        bindings += [.integer(Int64(max(0, min(100, limit)))), .integer(Int64(max(0, offset)))]
        let priority = instant == nil ? "" : "m.corrected DESC,"
        return try rows("""
            SELECT \(Self.memoryFields)
            FROM \(source) WHERE \(filter)
            ORDER BY \(priority)m.created DESC,m.id DESC LIMIT ? OFFSET ?
            """, bindings, readMemory)
    }

    private static var memoryFields: String {
        """
        m.id,m.version,m.text,m.confirmed,m.corrected,m.created,m.valid_from,m.valid_until,m.event,
        (SELECT v.action FROM memory_versions v WHERE v.memory_id=m.id
            AND v.action IN ('edit','correct') ORDER BY v.version DESC LIMIT 1)
        """
    }

    private func readMemory(_ row: OpaquePointer) throws -> PersonalMemory {
        guard let id = UUID(uuidString: string(row, 0)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
        let sources = try rows("""
            SELECT id,memory_revision,text,created,kind,consent_revision,manual_selection
            FROM memory_linked WHERE memory_id=? ORDER BY created,id
            """, [.uuid(id)], readMemorySource)
        func date(_ index: Int32) -> Date? {
            sqlite3_column_type(row, index) == SQLITE_NULL ? nil : Date(timeIntervalSince1970: sqlite3_column_double(row, index))
        }
        return PersonalMemory(id: id, version: Int(sqlite3_column_int64(row, 1)), text: string(row, 2),
                              confirmed: sqlite3_column_int(row, 3) != 0, corrected: sqlite3_column_int(row, 4) != 0,
                              lastEdit: MemoryEdit(rawValue: string(row, 9)),
                              created: Date(timeIntervalSince1970: sqlite3_column_double(row, 5)),
                              validFrom: date(6), validUntil: date(7),
                              event: sqlite3_column_type(row, 8) == SQLITE_NULL ? nil : string(row, 8),
                              sources: sources)
    }

    func memorySources(query: String, offset: Int, limit: Int) throws -> [MemorySource] {
        try pickSources(query: query, offset: offset, limit: limit, manual: false)
    }

    func manualHistorySources(query: String, offset: Int, limit: Int) throws -> [MemorySource] {
        try pickSources(query: query, offset: offset, limit: limit, manual: true)
    }

    private func pickSources(query: String, offset: Int, limit: Int, manual: Bool) throws -> [MemorySource] {
        try lock.withLock {
            var source = manual ? "memory_selectable a" : "memory_allowed a"
            var bindings: [Value] = []
            if let lookup = Self.searchExpression(query) {
                // Never match the original text of a corrected transcription.
                source += " JOIN entry_search ON entry_search.rowid=a.rowid WHERE entry_search MATCH ?"
                bindings.append(.text("text : (\(lookup))"))
            } else if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
            bindings += [.integer(Int64(max(0, min(100, limit)))), .integer(Int64(max(0, offset)))]
            return try rows("""
                SELECT a.id,a.memory_revision,a.text,a.created,a.kind,a.consent_revision,\(manual ? 1 : 0)
                FROM \(source)
                ORDER BY a.created DESC,a.rowid DESC LIMIT ? OFFSET ?
                """, bindings, readMemorySource)
        }
    }

    func readMemorySource(_ row: OpaquePointer) throws -> MemorySource {
        guard let id = UUID(uuidString: string(row, 0)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
        return MemorySource(id: id, revision: Int(sqlite3_column_int64(row, 1)), text: string(row, 2),
                            created: Date(timeIntervalSince1970: sqlite3_column_double(row, 3)), kind: string(row, 4),
                            manualSelection: sqlite3_column_int(row, 6) != 0, consentRevision: sqlite3_column_int64(row, 5))
    }

    /// Bounded candidates for an optional explicit user decision. No labels
    /// or relationships are inferred, and the action rechecks every revision.
    func unrelatedReviewCandidates() throws -> [MemorySource] {
        try lock.withLock {
            try transaction(readOnly: true) {
                let ids = try rows("""
                    SELECT entry_id FROM memory_jobs
                    UNION ALL
                    SELECT x.entry_id FROM memory_records m JOIN memory_evidence x ON x.memory_id=m.id
                        WHERE m.confirmed=0 AND m.method='quote' AND m.algorithm=1
                    LIMIT 32
                    """, []) { UUID(uuidString: string($0, 0)) }
                return try ids.compactMap { try $0.flatMap { try quoteInput($0, reviewing: true) } }
            }
        }
    }

    func applyMemory(_ action: MemoryAction) throws {
        try lock.withLock {
            try transaction {
                switch action {
                case let .create(text, sources, event, start, end, epoch):
                    guard try readMemorySettings().epoch == epoch else { throw MemoryStoreError.changed }
                    try insertMemory(text, sources: sources, event: event, start: start, end: end, epoch: epoch)
                case let .revise(snapshot, text, edit, period, preserving):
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
                        try suppress(current, reason: edit.rawValue, preserving: preserving)
                    }
                    try run("""
                        UPDATE memory_records SET text=?,version=version+1,confirmed=1,
                            corrected=max(corrected,?),modified=? WHERE id=?
                        """, [.text(wording), .integer(edit == .correct ? 1 : 0), .date(Date()), .uuid(current.id)])
                    try recordDecision(current.id, edit.rawValue)
                case let .remove(snapshot, reason, preserving):
                    let current = try currentMemory(snapshot)
                    try suppress(current, reason: reason.rawValue, preserving: preserving)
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
                    try revokeBlockedProgress()
                    // Do not cancel unrelated work. Remove affected claims even
                    // if the phrase is unblocked before a worker finishes.
                    try execute("""
                        DELETE FROM memory_jobs WHERE NOT EXISTS
                            (SELECT 1 FROM memory_allowed a WHERE a.id=memory_jobs.entry_id);
                        DELETE FROM memory_records WHERE confirmed=0 AND id IN (
                            SELECT x.memory_id FROM memory_evidence x JOIN memory_preserved p ON p.entry_id=x.entry_id
                            WHERE NOT EXISTS (SELECT 1 FROM memory_allowed a WHERE a.id=p.entry_id));
                        DELETE FROM memory_preserved WHERE NOT EXISTS
                            (SELECT 1 FROM memory_allowed a WHERE a.id=memory_preserved.entry_id);
                        """)
                case let .unblock(term):
                    try revokeBlockedProgress()
                    try run("DELETE FROM memory_blocks WHERE key=?", [.text(memoryKey(term))])
                case let .permissions(enabled, paused, history, epoch):
                    guard try readMemorySettings().epoch == epoch else { throw MemoryStoreError.changed }
                    func flag(_ value: Bool?) -> Value { value.map { .integer($0 ? 1 : 0) } ?? .null }
                    try cancelMemoryWork()
                    // Only an explicit off-to-on transition covers additional
                    // history. Reapplying a setting or resuming never does.
                    try run("""
                        UPDATE memory_policy SET enabled=coalesce(?,enabled), paused=coalesce(?,paused),
                            history_grant=history_grant + CASE WHEN history=0 AND ? THEN 1 ELSE 0 END,
                            history=coalesce(?,history),consent_revision=consent_revision+1
                        """, [flag(enabled), flag(paused), flag(history), flag(history)])
                case .reset:
                    try execute("DELETE FROM weekly_state")
                    try deleteAllMemories()
                    try run("UPDATE memory_policy SET epoch=epoch+1,history=0,legacy_links=0,consent_revision=consent_revision+1,reset_at=?", [.date(Date())])
                }
            }
        }
    }

    // Revoke matching queue items both when installing a block and just
    // before lifting it, covering text saved during the blocked interval.
    private func revokeBlockedProgress() throws {
        try execute("""
            UPDATE entries SET progress_consent=0
            WHERE id IN (SELECT entry_id FROM entry_analysis_jobs)
              AND EXISTS (SELECT 1 FROM memory_blocks WHERE instr(memory_key(entries.text),key)>0);
            """)
    }

    /// Only called inside the locked reset transaction. Single-record deletes
    /// still use the secure-delete trigger, including source invalidations.
    private func deleteAllMemories() throws {
        func segment(_ name: String, _ sql: String) throws {
            #if LAB_RESET_PROFILE
            let start = DispatchTime.now().uptimeNanoseconds
            #endif
            try execute(sql)
            #if LAB_RESET_PROFILE
            print("Reset segment", name, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6, "ms")
            #endif
        }

        try segment("memory_jobs", "DELETE FROM memory_jobs")
        do {
            // SQLite has one authorizer slot. This store owns it exclusively
            // during the DELETE. Skip only the per-row FTS command, retaining
            // all foreign key cascades. execute finalizes the statement here.
            let status = sqlite3_set_authorizer(db, { _, action, table, _, schema, trigger in
                guard action == SQLITE_INSERT, let table, let schema, let trigger,
                      String(cString: schema) == "main", String(cString: table) == "memory_search",
                      String(cString: trigger) == "memory_index_delete" else { return SQLITE_OK }
                return SQLITE_IGNORE
            }, nil)
            guard status == SQLITE_OK else { throw JournalStoreError.database(status) }
            defer { sqlite3_set_authorizer(db, nil, nil) }
            try segment("memory_records", "DELETE FROM memory_records")
        }
        try segment("memory_search", "INSERT INTO memory_search(memory_search) VALUES('delete-all')")
        try segment("memory_preserved", "DELETE FROM memory_preserved")
    }

    func cancelMemoryWork() throws {
        try execute("""
            DELETE FROM memory_jobs;
            DELETE FROM memory_records WHERE confirmed=0 AND id IN (
                SELECT x.memory_id FROM memory_evidence x JOIN memory_preserved p ON p.entry_id=x.entry_id);
            DELETE FROM memory_preserved;
            """)
    }

    private func currentMemory(_ snapshot: PersonalMemory) throws -> PersonalMemory {
        guard let record = try rows("""
            SELECT \(Self.memoryFields)
            FROM memory_visible m WHERE m.id=? AND m.version=?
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

    @discardableResult
    private func insertMemory(_ raw: String, sources: [MemorySource], event: String? = nil,
                      start: Date? = nil, end: Date? = nil, epoch: Int, automatic: Bool = false, algorithm: Int64 = 1) throws -> UUID {
        let wording = try checkedWording(raw)
        let event = try event.map(checkedWording)
        try validateInterval(start, end)
        guard Set(sources.map(\.id)).count == sources.count, sources.count <= 32 else { throw MemoryStoreError.invalid }
        for source in sources {
            let manual = !automatic && source.manualSelection
            let table = manual ? "memory_selectable" : "memory_allowed"
            guard let fresh = try rows("""
                SELECT id,memory_revision,text,created,kind,consent_revision,\(manual ? 1 : 0)
                FROM \(table) WHERE id=?
                """, [.uuid(source.id)], readMemorySource).first,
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
            VALUES(?,?,?,?,?,?,?,?,?,?,?)
            """, [.uuid(id), .integer(Int64(epoch)), .text(wording), event.map(Value.text) ?? .null,
                  start.map(Value.date) ?? .null, end.map(Value.date) ?? .null, .date(now), .date(now),
                  .text(method), .integer(algorithm), .integer(automatic ? 0 : 1)])
        for source in sources {
            try run("INSERT INTO memory_evidence VALUES(?,?,?,?)",
                    [.uuid(id), .uuid(source.id), .integer(Int64(source.revision)), .text(source.kind)])
            if source.manualSelection {
                try run("INSERT INTO memory_manual_links VALUES(?,?)", [.uuid(id), .uuid(source.id)])
            }
        }
        try recordDecision(id, "create")
        return id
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

    /// Preserving unrelated work requires deliberate review at this decision.
    /// A stale or ineligible exception must never interfere with forgetting.
    private func suppress(_ item: PersonalMemory, reason: String, preserving reviewed: [MemorySource]) throws {
        let broad = ["forget", "reject", "delete", "correct"].contains(reason)
        let scopes = reason == "dismiss" && !item.sources.isEmpty ? item.sources.map(\.id.uuidString) : [""]
        var denied = [item.text]
        if let identity = try rows("SELECT identity_key FROM memory_progress WHERE memory_id=?",
                                   [.uuid(item.id)], { string($0, 0) }).first {
            denied.append("progress:" + identity)
        }
        if broad {
            if let event = item.event, !memoryKey(event).isEmpty { denied.append(event) }
            denied += item.sources.map(\.text)
        }
        for text in denied {
            let digest = try memoryDigest(text)
            for scope in scopes {
                try run("INSERT OR REPLACE INTO memory_suppressions VALUES(?,?,?)",
                        [.text(digest), .text(scope), .text(reason)])
            }
        }
        if ["correct", "forget", "reject"].contains(reason) {
            for source in item.sources {
                try run("INSERT OR IGNORE INTO memory_source_veto VALUES(?)", [.uuid(source.id)])
            }
        }
        guard broad else { return }

        // Recheck against the previous barrier AND the newly written restrictions.
        // Never authorise a source solely because its ID differs from the target.
        let keys = denied.map(memoryKey).filter { !$0.isEmpty }
        var accepted: [MemorySource] = []
        for source in reviewed.prefix(32) where !item.sources.contains(where: { $0.id == source.id }) {
            guard let fresh = try quoteInput(source.id, reviewing: true),
                  fresh == source, fresh.text.utf8.elementsEqual(source.text.utf8) else { continue }
            let key = memoryKey(fresh.text)
            guard !keys.contains(where: { key.contains($0) || $0.contains(key) }) else { continue }
            accepted.append(fresh)
        }
        try execute("UPDATE memory_policy SET barrier=barrier+1; DELETE FROM memory_preserved;")
        for source in accepted {
            try run("INSERT OR IGNORE INTO memory_preserved SELECT ?,?,epoch,barrier FROM memory_policy",
                    [.uuid(source.id), .integer(Int64(source.revision))])
        }
        try run("""
            DELETE FROM memory_records WHERE confirmed=0 AND id<>?
                AND (method<>'quote' OR NOT EXISTS (
                    SELECT 1 FROM memory_evidence x JOIN memory_preserved p
                        ON p.entry_id=x.entry_id AND p.revision=x.revision
                    WHERE x.memory_id=memory_records.id)
                    OR (SELECT count(*) FROM memory_evidence WHERE memory_id=memory_records.id)<>1)
            """, [.uuid(item.id)])
        try execute("""
            DELETE FROM memory_jobs WHERE NOT EXISTS (
                SELECT 1 FROM memory_preserved p WHERE p.entry_id=memory_jobs.entry_id
                    AND p.epoch=memory_jobs.epoch AND p.revision=memory_jobs.revision)
            """)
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
    private func quoteInput(_ id: UUID, reviewing: Bool = false) throws -> MemorySource? {
        guard var source = try rows("""
            SELECT a.id,a.memory_revision,a.text,a.created,a.kind,a.consent_revision,0 FROM memory_allowed a
            WHERE a.id=? AND (SELECT enabled AND NOT paused AND (auto_cutoff IS NULL OR a.created>auto_cutoff)
                AND (a.memory_barrier=barrier OR EXISTS(
                    SELECT 1 FROM memory_preserved p WHERE p.entry_id=a.id AND p.revision=a.memory_revision
                    AND p.barrier=memory_policy.barrier AND p.epoch=memory_policy.epoch))
                FROM memory_policy)
            AND NOT EXISTS(SELECT 1 FROM memory_source_veto WHERE entry_id=a.id)
            AND NOT EXISTS(SELECT 1 FROM memory_evidence x JOIN memory_records m ON m.id=x.memory_id
                WHERE x.entry_id=a.id AND (?=0 OR m.algorithm<>1 OR m.method<>'quote' OR m.confirmed<>0 OR m.text<>trim(a.text)
                    OR x.revision<>a.memory_revision OR x.kind<>a.kind))
            """, [.uuid(id), .integer(reviewing ? 1 : 0)], readMemorySource).first, !memoryKey(source.text).isEmpty else { return nil }
        if reviewing {
            guard let decision = try rows("""
                SELECT barrier FROM memory_policy
                WHERE EXISTS(SELECT 1 FROM memory_jobs WHERE entry_id=? AND epoch=memory_policy.epoch AND revision=?)
                    OR EXISTS(SELECT 1 FROM memory_evidence WHERE entry_id=? AND revision=?)
                """, [.uuid(id), .integer(Int64(source.revision)), .uuid(id), .integer(Int64(source.revision))],
                { sqlite3_column_int64($0, 0) }).first else { return nil }
            source.reviewBarrier = decision
        }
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

extension JournalStore {
    // Called under the store lock, both before extraction and inside the
    // transaction consuming the ordinary job. A grant cannot backfill history.
    private func progressSource(_ job: EntryAnalysisJob) throws -> MemorySource? {
        guard try rows("""
            SELECT 1 FROM entries e JOIN entry_analysis_jobs j ON j.entry_id=e.id
            JOIN memory_policy p ON p.singleton=1
            WHERE e.analysis_live=1 AND length(CAST(e.text AS BLOB))<=\(LocalProgressExtractor.byteLimit)
              AND e.id=? AND j.token=? AND e.memory_revision=? AND e.memory_epoch=p.epoch
              AND p.enabled AND NOT p.paused AND e.progress_consent=p.consent_revision
              AND e.memory_barrier=p.barrier AND e.created=? AND e.kind=? AND e.creation_zone IS ?
            """, [.uuid(job.entry.id), .text(job.token), .integer(job.revision), .date(job.entry.created),
                  .text(job.entry.kind), job.entry.creationZoneID.map(Value.text) ?? .null], { _ in true }).first == true,
              let source = try quoteInput(job.entry.id),
              job.entry.text.utf8.elementsEqual(source.text.utf8) else { return nil }
        return source
    }

    struct PreparedProgress {
        fileprivate let token: String
        fileprivate let observations: [ProgressObservation]
    }

    func prepareProgress(_ job: EntryAnalysisJob) throws -> PreparedProgress? {
        guard let source = try lock.withLock({ try progressSource(job) }) else { return nil }
        return PreparedProgress(token: job.token, observations: LocalProgressExtractor().observations(in: source.text))
    }

    // Called inside the analysis transaction. Validate the optional input
    // before consuming the token and write only after consumption succeeds.
    func consumeAnalysis(_ job: EntryAnalysisJob, progress: PreparedProgress?) throws -> Bool {
        let entry = job.entry
        let source = try progress == nil ? nil : progressSource(job)
        try run("""
            DELETE FROM entry_analysis_jobs WHERE entry_id=? AND token=? AND EXISTS (
                SELECT 1 FROM entries e WHERE e.id=? AND e.memory_revision=? AND e.analysis_live=1
                  AND e.text=? AND e.created=? AND e.kind=? AND e.creation_zone IS ?
                  AND NOT EXISTS (SELECT 1 FROM entry_reviews WHERE entry_id=e.id AND excluded=1))
            """, [.uuid(entry.id), .text(job.token), .uuid(entry.id), .integer(job.revision),
                  .text(entry.text), .date(entry.created), .text(entry.kind), entry.creationZoneID.map(Value.text) ?? .null])
        guard sqlite3_changes(db) == 1 else { return false }
        if let source, let progress, progress.token == job.token {
            try storeProgress(progress.observations, source: source, job: job)
        }
        return true
    }

    #if PROGRESS_TEST
    func injectFixture(_ items: [ProgressObservation], job: EntryAnalysisJob) throws {
        try lock.withLock {
            try transaction {
                _ = try consumeAnalysis(job, progress: PreparedProgress(token: job.token, observations: items))
            }
        }
    }
    #endif

    private func storeProgress(_ observations: [ProgressObservation], source: MemorySource, job: EntryAnalysisJob) throws {
        guard let epoch = try rows("SELECT epoch FROM memory_policy", [], { Int(sqlite3_column_int64($0, 0)) }).first else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = job.entry.reviewCalendar.timeZone
        for (ordinal, item) in observations.prefix(LocalProgressExtractor.observationLimit).enumerated() {
            guard !item.quote.isEmpty, source.text.range(of: item.quote, options: .literal) != nil,
                  try rows("SELECT 1 FROM memory_suppressions WHERE digest IN (?,?) AND scope IN ('',?)",
                           [.text(try memoryDigest(item.quote)), .text(try memoryDigest("progress:" + item.identity)),
                            .uuid(source.id)], { _ in true }).isEmpty else { continue }
            if let disputed = item.dispute {
                // Never rewrite a user decision. Withhold only a unique earlier
                // unconfirmed claim while this exact denial remains eligible.
                let matches = try rows("""
                    SELECT memory_id FROM progress_basis WHERE identity_key=? AND confirmed=0
                    AND reported<? AND entry_id<>? LIMIT 2
                    """, [.text(disputed), .date(source.created), .uuid(source.id)], { string($0, 0) })
                // A later denial also vetoes weekly use of a uniquely matched
                // confirmation. Its original record and period remain authoritative.
                let targets = try matches.isEmpty ? rows("""
                    SELECT memory_id FROM progress_basis WHERE identity_key=? AND confirmed=1
                    AND reported<? AND entry_id<>? LIMIT 2
                    """, [.text(disputed), .date(source.created), .uuid(source.id)], { string($0, 0) }) : matches
                if targets.count == 1 {
                    try run("INSERT OR IGNORE INTO progress_disputes VALUES(?,?,?)",
                            [.text(targets[0]), .uuid(source.id), .integer(Int64(source.revision))])
                }
                continue
            }
            let date = calendar.date(byAdding: .day, value: item.timing == "yesterday" ? -1 : 0, to: source.created) ?? source.created
            let day = String(format: "%04d-%02d-%02d", calendar.component(.year, from: date),
                             calendar.component(.month, from: date), calendar.component(.day, from: date))
            if item.kind == .completed && !item.repeated {
                let filter = item.timing == "reported" ? "" : " AND event_day=?"
                let args: [Value] = [.text(item.identity)] + (filter.isEmpty ? [] : [.text(day)])
                if try !rows("SELECT 1 FROM permitted_progress WHERE identity_key=?" + filter + " LIMIT 1",
                             args, { _ in true }).isEmpty { continue }
            }
            let id = try insertMemory(item.quote, sources: [source], epoch: epoch, automatic: true, algorithm: 2)
            let introduced = item.introduction || item.project?.lowercased().hasPrefix("project ") == true
            try run("""
                INSERT INTO memory_progress(memory_id,kind,project,identity_key,event_day,timing,reported,ordinal,
                    project_key,alias_key,introduced,scope) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
                """, [.uuid(id), .text(item.kind == .paused ? "activity" : item.kind.rawValue),
                      item.project.map(Value.text) ?? .null, .text(item.identity), .text(day), .text(item.timing),
                      .date(source.created), .integer(Int64(ordinal)), item.project.map { .text(projectKey($0)) } ?? .null,
                      item.alias.map { .text(projectKey($0)) } ?? .null, .integer(introduced ? 1 : 0), .text(item.scope)])
        }
    }
}
