import Foundation
import SQLite3

struct ReviewedFeeling: Identifiable, Sendable {
    let id: String
    let label: String
    let quote: String
    let state: String
}

struct FeelingHistory: Identifiable, Sendable {
    let id: String
    let entryID: UUID
    let created: Date
    let label: String
    let quote: String
}

struct EntryReview: Sendable {
    let entryID: UUID
    let input: String
    let excluded: Bool
    let generated: GeneratedReview?
    let organization: String?
    let feelings: [ReviewedFeeling]
}

enum ReviewError: LocalizedError {
    case changed, excluded, invalid
    var errorDescription: String? {
        switch self {
        case .changed: "The entry changed. Reopen it to review your latest words."
        case .excluded: "This entry is excluded from analysis."
        case .invalid: "This review could not be saved."
        }
    }
}

extension JournalStore {
    func migrateReview() throws {
        try execute("""
            CREATE TABLE entry_reviews(
                entry_id TEXT PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
                excluded INTEGER NOT NULL DEFAULT 0 CHECK(excluded IN (0,1)),
                input TEXT, generated TEXT, organization TEXT
            );
            CREATE TABLE review_feelings(
                id TEXT PRIMARY KEY, entry_id TEXT NOT NULL REFERENCES entry_reviews(entry_id) ON DELETE CASCADE,
                suggestion TEXT NOT NULL, label TEXT NOT NULL, quote TEXT NOT NULL,
                state TEXT NOT NULL CHECK(state IN ('suggested','confirmed','dismissed')),
                UNIQUE(entry_id, suggestion)
            );
            CREATE INDEX confirmed_feelings ON review_feelings(entry_id) WHERE state='confirmed';
            """)
    }

    func loadReview(id: UUID) throws -> EntryReview {
        try lock.withLock { try readReview(id) }
    }

    private func readReview(_ id: UUID) throws -> EntryReview {
        let feelings = try rows("""
            SELECT id,label,quote,state FROM review_feelings WHERE entry_id=? ORDER BY rowid
            """, [.uuid(id)]) {
                ReviewedFeeling(id: string($0, 0), label: string($0, 1), quote: string($0, 2), state: string($0, 3))
            }
        guard let record = try rows("""
            SELECT r.excluded, r.input, r.generated, r.organization FROM entries e
            LEFT JOIN entry_reviews r ON e.id=r.entry_id WHERE e.id=?
            """, [.uuid(id)], { row in
                let generated: GeneratedReview?
                if sqlite3_column_type(row, 2) == SQLITE_NULL { generated = nil }
                else { generated = try JSONDecoder().decode(GeneratedReview.self, from: Data(string(row, 2).utf8)) }
                return EntryReview(entryID: id, input: string(row, 1), excluded: sqlite3_column_int(row, 0) != 0,
                                   generated: generated, organization: sqlite3_column_type(row, 3) == SQLITE_NULL ? nil : string(row, 3),
                                   feelings: feelings)
            }).first else { throw JournalStoreError.entryUnavailable }
        return record
    }

    func setReviewExcluded(id: UUID, excluded: Bool) throws -> EntryReview {
        try lock.withLock {
            try run("""
                INSERT INTO entry_reviews(entry_id,excluded) VALUES(?,?)
                ON CONFLICT(entry_id) DO UPDATE SET excluded=excluded.excluded
                """, [.uuid(id), .integer(excluded ? 1 : 0)])
            return try readReview(id)
        }
    }

    func saveGeneratedReview(entry: JournalEntry, result: GeneratedReview) throws -> EntryReview {
        let encoded = String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
        return try lock.withLock {
            try transaction {
                let old = try readReview(entry.id)
                guard !old.excluded else { throw ReviewError.excluded }
                let text = try rows("SELECT text FROM entries WHERE id=?", [.uuid(entry.id)]) { string($0, 0) }.first
                guard text == entry.text else { throw ReviewError.changed }
                if old.generated?.rulesVersion == GeneratedReview.currentVersion && old.input == entry.text { return old }
                try run("""
                    INSERT INTO entry_reviews(entry_id,input,generated) VALUES(?,?,?)
                    ON CONFLICT(entry_id) DO UPDATE SET input=excluded.input, generated=excluded.generated
                    """, [.uuid(entry.id), .text(entry.text), .text(encoded)])
                // Keep human decisions and their source wording when refreshing changed text.
                try run("DELETE FROM review_feelings WHERE entry_id=? AND state='suggested'", [.uuid(entry.id)])
                for feeling in result.feelings {
                    try run("""
                        INSERT INTO review_feelings(id,entry_id,suggestion,label,quote,state)
                        VALUES(?,?,?,?,?,'suggested') ON CONFLICT(entry_id,suggestion) DO NOTHING
                        """, [.uuid(UUID()), .uuid(entry.id), .text(feeling.label.lowercased()), .text(feeling.label), .text(feeling.quote)])
                }
                return try readReview(entry.id)
            }
        }
    }

    func updateFeeling(entryID: UUID, id: String, label: String, state: String) throws -> EntryReview {
        let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, ["confirmed","dismissed"].contains(state) else { throw ReviewError.invalid }
        return try lock.withLock {
            try run("""
                UPDATE review_feelings SET label=?,state=? WHERE entry_id=? AND id=?
                  AND EXISTS (SELECT 1 FROM entry_reviews WHERE entry_id=? AND excluded=0)
                  AND (?='dismissed' OR NOT EXISTS(
                    SELECT 1 FROM review_feelings WHERE entry_id=? AND id<>? AND (state='confirmed' OR (state='suggested' AND inferred=1))
                    AND mood_label_key(label)=mood_label_key(?)))
                """, [.text(label), .text(state), .uuid(entryID), .text(id), .uuid(entryID),
                      .text(state), .uuid(entryID), .text(id), .text(label)])
            guard sqlite3_changes(db) == 1 else { throw ReviewError.invalid }
            return try readReview(entryID)
        }
    }

    func updateOrganization(entryID: UUID, text: String) throws -> EntryReview {
        try lock.withLock {
            try run("UPDATE entry_reviews SET organization=? WHERE entry_id=? AND excluded=0 AND generated IS NOT NULL",
                    [.text(text), .uuid(entryID)])
            guard sqlite3_changes(db) == 1 else { throw ReviewError.invalid }
            return try readReview(entryID)
        }
    }

    func feelingHistory() throws -> [FeelingHistory] {
        try lock.withLock {
            try rows("""
                SELECT f.id,e.id,e.created,f.label,f.quote FROM review_feelings f
                JOIN entries e ON f.entry_id=e.id JOIN entry_reviews r ON r.entry_id=e.id
                WHERE f.state='confirmed' AND r.excluded=0 ORDER BY e.created DESC, f.rowid
                """, []) { row in
                    guard let id = UUID(uuidString: string(row, 1)) else { throw ReviewError.invalid }
                    return FeelingHistory(id: string(row, 0), entryID: id, created: Date(timeIntervalSince1970: sqlite3_column_double(row, 2)),
                                          label: string(row, 3), quote: string(row, 4))
                }
        }
    }
}

extension JournalStore {
    // Runs inside the v7 migration. Existing entries and bulk imports default
    // to protected. Only a new live save can start the incremental queue.
    func migrateEntryProcessing() throws {
        try execute("""
            ALTER TABLE entries ADD COLUMN analysis_live INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE entries ADD COLUMN reading TEXT;
            ALTER TABLE entries ADD COLUMN completed_count INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE review_feelings ADD COLUMN inferred INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE journal_tasks ADD COLUMN alert INTEGER NOT NULL DEFAULT 1;
            ALTER TABLE journal_tasks ADD COLUMN due_kind TEXT NOT NULL DEFAULT 'time';
            ALTER TABLE journal_tasks ADD COLUMN auto_key TEXT;
            ALTER TABLE journal_tasks ADD COLUMN user_changed INTEGER NOT NULL DEFAULT 0;
            CREATE UNIQUE INDEX task_from_entry ON journal_tasks(entry_id,auto_key) WHERE auto_key IS NOT NULL;
            CREATE TABLE declined_tasks(
                entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                action_key TEXT NOT NULL, PRIMARY KEY(entry_id,action_key)
            ) WITHOUT ROWID;
            CREATE TABLE entry_analysis_jobs(
                entry_id TEXT PRIMARY KEY NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                token TEXT NOT NULL DEFAULT (hex(randomblob(16)))
            );
            CREATE TRIGGER analyze_written AFTER INSERT ON entries
            WHEN new.analysis_live=1 AND new.text<>'' BEGIN
                INSERT INTO entry_analysis_jobs(entry_id) VALUES(new.id);
            END;
            CREATE TRIGGER analyze_revision AFTER UPDATE OF text,created,kind ON entries
            WHEN new.analysis_live=1 AND (new.text<>old.text OR new.created<>old.created OR new.kind<>old.kind) BEGIN
                DELETE FROM entry_analysis_jobs WHERE entry_id=new.id;
                UPDATE entries SET reading=NULL,completed_count=0 WHERE id=new.id;
                DELETE FROM review_feelings WHERE entry_id=new.id AND inferred=1 AND state='suggested';
                DELETE FROM journal_tasks WHERE entry_id=new.id AND auto_key IS NOT NULL AND user_changed=0 AND done=0;
                INSERT INTO entry_analysis_jobs(entry_id)
                    SELECT new.id WHERE new.text<>'' AND NOT EXISTS(
                        SELECT 1 FROM entry_reviews WHERE entry_id=new.id AND excluded=1);
            END;
            CREATE TRIGGER analysis_resume AFTER UPDATE OF excluded ON entry_reviews
            WHEN old.excluded=1 AND new.excluded=0 BEGIN
                INSERT INTO entry_analysis_jobs(entry_id)
                    SELECT id FROM entries WHERE id=new.entry_id AND analysis_live=1 AND text<>''
                    ON CONFLICT(entry_id) DO NOTHING;
            END;

            -- Legacy unconfirmed suggestions stay invisible. A new inference
            -- shares the timeline's unique key and never masquerades as confirmed.
            CREATE TRIGGER mood_inferred_insert AFTER INSERT ON review_feelings
            WHEN new.inferred=1 AND new.state='suggested' BEGIN
                INSERT INTO confirmed_mood_timeline(id,entry_id,created,label_key)
                    SELECT new.id,e.id,e.created,mood_label_key(new.label) FROM entries e
                    JOIN entry_reviews r ON r.entry_id=e.id AND r.excluded=0 WHERE e.id=new.entry_id;
            END;
            CREATE TRIGGER mood_inferred_dismiss AFTER UPDATE OF state ON review_feelings
            WHEN old.inferred=1 AND old.state='suggested' AND new.state='dismissed' BEGIN
                DELETE FROM confirmed_mood_timeline WHERE id=old.id;
            END;
            """)
        for operation in ["INSERT", "UPDATE OF excluded"] {
            let name = operation == "INSERT" ? "insert" : "update"
            try execute("""
                CREATE TRIGGER analysis_exclusion_\(name) AFTER \(operation) ON entry_reviews
                WHEN new.excluded=1 BEGIN
                    DELETE FROM entry_analysis_jobs WHERE entry_id=new.entry_id;
                    UPDATE entries SET reading=NULL,completed_count=0 WHERE id=new.entry_id AND analysis_live=1;
                    DELETE FROM review_feelings WHERE entry_id=new.entry_id AND inferred=1 AND state='suggested';
                    DELETE FROM journal_tasks WHERE entry_id=new.entry_id AND auto_key IS NOT NULL AND user_changed=0 AND done=0;
                END;
                """)
        }
    }
}

struct EntryAnalysisJob: Sendable {
    let entry: JournalEntry
    let token: String
    let revision: Int64

    func run(using analyzer: any EntryAnalyzing = LocalEntryAnalyzer()) throws -> EntryUnderstanding {
        try Task.checkCancellation()
        return try analyzer.analyze(text: entry.text, voice: entry.kind == "voice",
                                    created: entry.created, calendar: entry.reviewCalendar)
    }
}

extension JournalStore {
    // v7 could retain the first alert after a spoken cancellation or correction.
    // Recheck only future, untouched automatic alerts, before ReminderCenter
    // attaches. Never create tasks, read unrelated history or enqueue analysis.
    func validatePendingAutomaticAlerts() throws {
        let pending = """
            done=0 AND due>? AND alert=1 AND auto_key IS NOT NULL AND user_changed=0
            """
        let now = Date()
        let ids = try rows("SELECT DISTINCT entry_id FROM journal_tasks WHERE \(pending)",
                           [.date(now)]) { string($0, 0) }
        for id in ids {
            let entry = try rows("""
                SELECT \(Self.entryColumns) FROM entries e WHERE e.id=? AND e.analysis_live=1
                  AND NOT EXISTS (SELECT 1 FROM entry_reviews WHERE entry_id=e.id AND excluded=1)
                """, [.text(id)], readEntry).first
            var candidates: [EntryTaskCandidate] = []
            if let entry, entry.creationZoneID.flatMap(TimeZone.init(identifier:)) != nil {
                let native = try LocalEntryAnalyzer().analyze(text: entry.text, voice: entry.kind == "voice",
                                                              created: entry.created, calendar: entry.reviewCalendar)
                candidates = native.tasks.prefix(64).filter {
                    $0.notify && !$0.dateOnly && !$0.before && ($0.due ?? .distantPast) > now
                }
            }
            let tasks = try rows("""
                SELECT id,source,title,due,auto_key FROM journal_tasks WHERE entry_id=? AND \(pending)
                """, [.text(id), .date(now)]) { row in
                    (id: string(row, 0), source: string(row, 1), title: string(row, 2),
                     due: sqlite3_column_double(row, 3), key: string(row, 4))
                }
            for task in tasks {
                // Require the same action and the original request at the start
                // of the evidence. A time change must extend the original quote.
                let matches = candidates.filter {
                    $0.title == task.title && $0.quote.utf8.starts(with: task.source.utf8)
                }
                if matches.count == 1, let item = matches.first, let due = item.due {
                    let base = String(task.key.prefix { $0 != "@" })
                    let slot = base + "@" + String(due.timeIntervalSince1970)
                    if due.timeIntervalSince1970 == task.due {
                        let declined = try rows("""
                            SELECT 1 FROM declined_tasks WHERE entry_id=? AND action_key IN (?,?) LIMIT 1
                            """, [.text(id), .text(base), .text(slot)]) { _ in true }
                        if declined.isEmpty { continue }
                    } else if item.quote.utf8.count > task.source.utf8.count {
                        let key = task.key == base ? base : slot
                        try run("""
                            UPDATE OR IGNORE journal_tasks SET due=?,source=?,auto_key=? WHERE id=?
                              AND NOT EXISTS (SELECT 1 FROM declined_tasks WHERE entry_id=? AND action_key IN (?,?))
                              AND NOT EXISTS (SELECT 1 FROM journal_tasks WHERE entry_id=? AND id<>? AND due=?
                                              AND mood_label_key(title)=mood_label_key(?))
                            """, [.date(due), .text(item.quote), .text(key), .text(task.id),
                                  .text(id), .text(base), .text(slot), .text(id), .text(task.id),
                                  .date(due), .text(item.title)])
                        if sqlite3_changes(db) == 1 { continue }
                    }
                }
                // Preserve the saved task for inspection. No unsupported date
                // can remain armed, even if a source or key conflict occurred.
                try run("UPDATE journal_tasks SET alert=0 WHERE id=?", [.text(task.id)])
            }
        }
    }

    // Read without taking a lease. A crash leaves the job ready to replay.
    func nextAnalysis() throws -> EntryAnalysisJob? {
        try lock.withLock {
            try rows("""
                SELECT \(Self.entryColumns),j.token,e.memory_revision
                FROM entry_analysis_jobs j JOIN entries e ON e.id=j.entry_id
                WHERE e.analysis_live=1 AND NOT EXISTS (
                    SELECT 1 FROM entry_reviews WHERE entry_id=e.id AND excluded=1)
                ORDER BY j.rowid LIMIT 1
                """, []) {
                    EntryAnalysisJob(entry: try readEntry($0), token: string($0, 12), revision: sqlite3_column_int64($0, 13))
                }.first
        }
    }

    // The ordinary native path performs one pass outside the store lock.
    @discardableResult
    func processAnalysis(_ job: EntryAnalysisJob) throws -> Bool {
        try commitValidated(job, job.run())
    }

    // Alternate analyzers can propose observations, never authorize them. Use
    // native values and ordering, including the native reading, so a candidate
    // cannot replace prose, multiply completions or promote a quoted request.
    @discardableResult
    func commitAnalysis(_ job: EntryAnalysisJob, _ proposed: EntryUnderstanding) throws -> Bool {
        var native = try job.run()
        native.tasks = native.tasks.prefix(64).filter { proposed.tasks.prefix(64).contains($0) }
        native.feelings = native.feelings.prefix(32).filter { proposed.feelings.prefix(32).contains($0) }
        let evidence = Set(proposed.completions.prefix(64))
        native.completions.removeAll { !evidence.contains($0) }
        return try commitValidated(job, native)
    }

    private func commitValidated(_ job: EntryAnalysisJob, _ output: EntryUnderstanding) throws -> Bool {
        let entry = job.entry
        func cited(_ quote: String) -> Bool {
            !quote.isEmpty && entry.text.range(of: quote, options: .literal) != nil
        }
        let tasks = output.tasks.prefix(64).filter { !$0.title.isEmpty && cited($0.quote) }
        let groups = Dictionary(grouping: tasks) { task in
            task.title.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        }
        var actions: [(String, EntryTaskCandidate)] = []
        for (key, group) in groups where !key.isEmpty {
            // An explicit reminder wins over a bare plan for the same action.
            // Multiple distinct, fully specified times are separate requests.
            let precise = group.filter { $0.due != nil && !$0.dateOnly }
            if precise.isEmpty {
                if let first = group.first(where: { $0.due != nil }) ?? group.first { actions.append((key, first)) }
            } else {
                let slots = Dictionary(grouping: precise, by: { $0.due! })
                for (date, items) in slots {
                    let action = items.first(where: { $0.notify }) ?? items[0]
                    let identity = slots.count == 1 ? key : key + "@" + String(date.timeIntervalSince1970)
                    actions.append((identity, action))
                }
            }
        }
        // Only the native first-person grammar supplies new self-reports.
        let feelings = output.feelings.prefix(32).filter { !$0.label.isEmpty && cited($0.quote) }
        let completions = Set(output.completions.prefix(64).filter(cited)).count
        let reading: Value = output.reading == entry.text || output.reading.isEmpty ? .null : .text(output.reading)
        return try lock.withLock {
            try Task.checkCancellation()
            return try transaction {
                try run("""
                    DELETE FROM entry_analysis_jobs WHERE entry_id=? AND token=? AND EXISTS (
                        SELECT 1 FROM entries e WHERE e.id=? AND e.memory_revision=? AND e.analysis_live=1
                          AND e.text=? AND e.created=? AND e.kind=? AND e.creation_zone IS ?
                          AND NOT EXISTS (SELECT 1 FROM entry_reviews WHERE entry_id=e.id AND excluded=1))
                    """, [.uuid(entry.id), .text(job.token), .uuid(entry.id), .integer(job.revision),
                          .text(entry.text), .date(entry.created), .text(entry.kind), entry.creationZoneID.map(Value.text) ?? .null])
                guard sqlite3_changes(db) == 1 else { return false }
                try run("""
                    UPDATE entries SET reading=CASE WHEN edited=0 THEN ? END,completed_count=? WHERE id=?
                    """, [reading, .integer(Int64(completions)), .uuid(entry.id)])
                if !feelings.isEmpty {
                    try run("INSERT OR IGNORE INTO entry_reviews(entry_id) VALUES(?)", [.uuid(entry.id)])
                }
                for item in feelings {
                    try run("""
                        INSERT INTO review_feelings(id,entry_id,suggestion,label,quote,state,inferred,self_reported)
                        SELECT ?,?,?,?,?,'suggested',1,1 WHERE NOT EXISTS(
                            SELECT 1 FROM review_feelings WHERE entry_id=? AND mood_label_key(label)=mood_label_key(?))
                        ON CONFLICT(entry_id,suggestion) DO NOTHING
                        """, [.uuid(UUID()), .uuid(entry.id), .text(item.label.lowercased()), .text(item.label),
                              .text(item.quote), .uuid(entry.id), .text(item.label)])
                }
                for (key, item) in actions {
                    let kind = item.due == nil ? "none" : item.before ? "before" : item.dateOnly ? "date" : "time"
                    let alert = item.notify && kind == "time" && (item.due ?? .distantPast) > Date()
                        && entry.creationZoneID.flatMap(TimeZone.init(identifier:)) != nil
                    // A declined time slot stays declined if a later edit leaves
                    // only that request and its storage key loses the suffix.
                    let base = String(key.prefix { $0 != "@" })
                    let slot = item.due.map { base + "@" + String($0.timeIntervalSince1970) } ?? base
                    try run("""
                        INSERT INTO journal_tasks(id,entry_id,source,title,due,created_at,alert,due_kind,auto_key)
                        SELECT ?,?,?,?,?,?,?,?,? WHERE NOT EXISTS(
                            SELECT 1 FROM declined_tasks WHERE entry_id=? AND (action_key=? OR action_key=?))
                        AND NOT EXISTS (SELECT 1 FROM journal_tasks WHERE entry_id=?
                            AND (user_changed=1 OR done=1) AND (auto_key IN (?,?) OR mood_label_key(title)=mood_label_key(?)))
                        ON CONFLICT DO NOTHING
                        """, [.uuid(UUID()), .uuid(entry.id), .text(item.quote), .text(item.title),
                              .date(item.due ?? .distantFuture), .date(Date()), .integer(alert ? 1 : 0),
                              .text(kind), .text(key), .uuid(entry.id), .text(slot), .text(base),
                              .uuid(entry.id), .text(base), .text(slot), .text(item.title)])
                }
                try Task.checkCancellation()
                return true
            }
        }
    }
}
