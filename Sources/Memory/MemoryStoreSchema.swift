import Foundation
import SQLite3

/// Substring blocks deliberately err toward matching too much. Match across
/// spaces, punctuation, invisible separators, accents, width and case variants.
func memoryKey(_ text: String) -> String {
    let folded = text.decomposedStringWithCompatibilityMapping
        .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                 locale: Locale(identifier: "en_US_POSIX"))
    return String(folded.unicodeScalars.filter {
        !$0.properties.isDefaultIgnorableCodePoint && CharacterSet.alphanumerics.contains($0)
    })
}

extension JournalStore {
    func registerMemorySQLFunctions() throws {
        let status = sqlite3_create_function_v2(
            db, "memory_key", 1, SQLITE_UTF8 | SQLITE_DETERMINISTIC | SQLITE_INNOCUOUS,
            nil, { context, _, arguments in
                guard let value = arguments?[0], let bytes = sqlite3_value_text(value) else {
                    sqlite3_result_error_code(context, SQLITE_ERROR)
                    return
                }
                let buffer = UnsafeBufferPointer(start: bytes, count: Int(sqlite3_value_bytes(value)))
                let key = memoryKey(String(decoding: buffer, as: UTF8.self))
                key.withCString {
                    sqlite3_result_text(context, $0, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
                }
            }, nil, nil, nil
        )
        guard status == SQLITE_OK else { throw JournalStoreError.database(status) }
    }

    func migrateMemory() throws {
        let version = try rows("PRAGMA user_version", [], { sqlite3_column_int($0, 0) }).first
        guard let version, (4...9).contains(version) else { return }
        try transaction {
            // A vault already on v7 must retain its grants and suppression barriers.
            if version < 7 { try upgradeThroughV7(from: version) }
            if version < 8 { try migrateObservationSources() }
            if version == 7 { try validatePendingAutomaticAlerts() }
            if version < 9 { try migrateProgress() }
            try migrateContext()
            try execute("PRAGMA user_version = 10")
        }
    }

    private func migrateContext() throws {
        // No rescanning or reclassification of earlier prose. Legacy rows
        // retain their exact titles. New keys preserve punctuation and spaces.
        try execute("""
            ALTER TABLE memory_progress ADD COLUMN project_key TEXT;
            ALTER TABLE memory_progress ADD COLUMN alias_key TEXT;
            ALTER TABLE memory_progress ADD COLUMN introduced INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE memory_progress ADD COLUMN scope TEXT NOT NULL DEFAULT 'unknown';
            CREATE INDEX progress_lookup ON memory_progress(project_key,event_day DESC,reported DESC,ordinal,memory_id);
            CREATE INDEX progress_introductions ON memory_progress(project_key) WHERE introduced=1;
            CREATE INDEX progress_alias ON memory_progress(alias_key) WHERE alias_key IS NOT NULL;

            CREATE TABLE progress_disputes(
                memory_id TEXT NOT NULL REFERENCES memory_progress(memory_id) ON DELETE CASCADE,
                entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                revision INTEGER NOT NULL,
                PRIMARY KEY(memory_id,entry_id)
            ) WITHOUT ROWID;
            CREATE INDEX dispute_source ON progress_disputes(entry_id);
            CREATE TRIGGER dispute_edit AFTER UPDATE OF memory_revision ON entries BEGIN
                DELETE FROM progress_disputes WHERE entry_id=new.id;
            END;
            CREATE TRIGGER dispute_exclude AFTER INSERT ON entry_reviews WHEN new.excluded=1 BEGIN
                DELETE FROM progress_disputes WHERE entry_id=new.entry_id;
            END;
            CREATE TRIGGER dispute_restrict AFTER UPDATE OF excluded ON entry_reviews WHEN new.excluded=1 BEGIN
                DELETE FROM progress_disputes WHERE entry_id=new.entry_id;
            END;

            DROP VIEW permitted_progress;
            DROP VIEW allowed_progress;
            CREATE VIEW progress_basis AS
                SELECT p.*,m.text,m.confirmed,x.entry_id,x.revision
                FROM memory_progress p JOIN memory_visible m ON m.id=p.memory_id
                JOIN memory_evidence x ON x.memory_id=p.memory_id
                WHERE (SELECT enabled AND NOT paused FROM memory_policy);
            CREATE VIEW allowed_progress AS
                SELECT p.* FROM progress_basis p WHERE p.confirmed OR NOT EXISTS(
                    SELECT 1 FROM progress_disputes d JOIN memory_allowed a ON a.id=d.entry_id
                    WHERE d.memory_id=p.memory_id AND d.revision=a.memory_revision);
            CREATE VIEW permitted_progress AS
                SELECT a.*, CASE WHEN a.project_key IS NULL AND
                    (a.project GLOB 'Project *' OR EXISTS(
                       SELECT 1 FROM allowed_progress s WHERE s.kind='started' AND s.project=a.project
                        AND s.project_key IS NULL)) THEN a.project END AS linked_project
                FROM allowed_progress a;
            """)
    }

    private func migrateProgress() throws {
        // No prior capture (including queued analysis or delayed audio) is live
        // for this extractor. Exclusion permanently revokes automatic replay.
        try execute("""
            ALTER TABLE entries ADD COLUMN progress_consent INTEGER NOT NULL DEFAULT 0;
            CREATE TRIGGER progress_exclude AFTER INSERT ON entry_reviews WHEN new.excluded=1 BEGIN
                UPDATE entries SET progress_consent=0 WHERE id=new.entry_id;
            END;
            CREATE TRIGGER progress_restrict AFTER UPDATE OF excluded ON entry_reviews WHEN new.excluded=1 BEGIN
                UPDATE entries SET progress_consent=0 WHERE id=new.entry_id;
            END;
            CREATE TABLE memory_progress(
                memory_id TEXT PRIMARY KEY REFERENCES memory_records(id) ON DELETE CASCADE,
                kind TEXT NOT NULL CHECK(kind IN ('started','activity','planned','learned','partial',
                    'attempted','completed','resumed','cancelled')),
                project TEXT COLLATE BINARY,
                identity_key TEXT NOT NULL,
                event_day TEXT NOT NULL,
                timing TEXT NOT NULL CHECK(timing IN ('reported','today','yesterday')),
                reported REAL NOT NULL,
                ordinal INTEGER NOT NULL
            ) WITHOUT ROWID;
            CREATE INDEX progress_project ON memory_progress(project,event_day DESC,reported DESC,ordinal,memory_id);
            CREATE INDEX progress_identity ON memory_progress(identity_key,event_day);
            CREATE INDEX progress_time ON memory_progress(event_day DESC,reported DESC,ordinal,memory_id);
            CREATE TRIGGER progress_revised AFTER UPDATE OF text,event,valid_from,valid_until ON memory_records
            WHEN new.text<>old.text OR new.event IS NOT old.event OR new.corrected=1
              OR new.valid_from IS NOT old.valid_from OR new.valid_until IS NOT old.valid_until BEGIN
                DELETE FROM memory_progress WHERE memory_id=new.id;
            END;
            CREATE INDEX progress_starts ON memory_progress(project) WHERE kind='started';
            CREATE VIEW allowed_progress AS
                SELECT p.*,m.text,m.confirmed,x.entry_id,x.revision
                FROM memory_progress p JOIN memory_visible m ON m.id=p.memory_id
                JOIN memory_evidence x ON x.memory_id=p.memory_id
                WHERE (SELECT enabled AND NOT paused FROM memory_policy);
            -- A bare title needs a separate, still-visible introduction. The
            -- candidate string alone never authorizes a relationship.
            CREATE VIEW permitted_progress AS
                SELECT a.*, CASE WHEN a.project GLOB 'Project *' OR EXISTS(
                    SELECT 1 FROM allowed_progress s WHERE s.kind='started' AND s.project=a.project
                ) THEN a.project END AS linked_project FROM allowed_progress a;
            """)
    }

    private func upgradeThroughV7(from version: Int32) throws {
        if version == 4 { try createMemoryTables() }
        if version == 5 {
            try execute("DROP VIEW memory_visible; DROP VIEW memory_allowed;")
        }
        if version < 6 {
            try createConsentBoundary()
        } else {
            try execute("""
                DROP VIEW memory_visible;
                DROP VIEW memory_linked;
                DROP VIEW memory_allowed;
                DROP VIEW memory_selectable;
                """)
        }
        try createHistoryGrants()
        try migrateEntryProcessing()
    }

    private func createMemoryTables() throws {
        try migrateTaskHistory()
        // New live captures receive the current epoch at INSERT. Imported or
        // restored rows without an explicit capture epoch default to history.
        try execute("""
            ALTER TABLE entries ADD COLUMN memory_revision INTEGER NOT NULL DEFAULT 1;
            ALTER TABLE entries ADD COLUMN memory_epoch INTEGER NOT NULL DEFAULT 0;
            CREATE TABLE memory_policy(
                singleton INTEGER PRIMARY KEY CHECK(singleton=1),
                enabled INTEGER NOT NULL DEFAULT 0,
                paused INTEGER NOT NULL DEFAULT 0,
                history INTEGER NOT NULL DEFAULT 0,
                epoch INTEGER NOT NULL DEFAULT 0,
                reset_at REAL,
                auto_cutoff REAL,
                salt TEXT NOT NULL
            );
            INSERT INTO memory_policy(singleton,salt) VALUES(1,hex(randomblob(32)));
            CREATE TABLE memory_blocks(
                key TEXT PRIMARY KEY NOT NULL CHECK(length(key)>0),
                term TEXT NOT NULL
            ) WITHOUT ROWID;
            CREATE TABLE memory_suppressions(
                digest TEXT NOT NULL,
                scope TEXT NOT NULL,
                reason TEXT NOT NULL CHECK(reason IN ('delete','reject','forget','dismiss','edit','correct')),
                PRIMARY KEY(digest,scope)
            ) WITHOUT ROWID;
            CREATE TABLE memory_source_veto(
                entry_id TEXT PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE
            ) WITHOUT ROWID;

            CREATE TABLE memory_records(
                rowid INTEGER PRIMARY KEY,
                id TEXT UNIQUE NOT NULL,
                epoch INTEGER NOT NULL,
                version INTEGER NOT NULL DEFAULT 1,
                text TEXT NOT NULL,
                event TEXT,
                valid_from REAL,
                valid_until REAL,
                created REAL NOT NULL,
                modified REAL NOT NULL,
                method TEXT NOT NULL CHECK(method IN ('manual','selection','quote')),
                algorithm INTEGER NOT NULL,
                confirmed INTEGER NOT NULL,
                corrected INTEGER NOT NULL DEFAULT 0,
                CHECK(valid_until IS NULL OR valid_from IS NULL OR valid_from<=valid_until)
            );
            CREATE INDEX memory_timeline ON memory_records(created DESC,id DESC);
            -- Retain decision metadata without retaining superseded wording.
            CREATE TABLE memory_versions(
                memory_id TEXT NOT NULL REFERENCES memory_records(id) ON DELETE CASCADE,
                version INTEGER NOT NULL,
                action TEXT NOT NULL CHECK(action IN ('create','edit','correct','confirm')),
                recorded_at REAL NOT NULL,
                PRIMARY KEY(memory_id,version)
            ) WITHOUT ROWID;
            -- A passage in v1 means the entire displayed text at that revision.
            CREATE TABLE memory_evidence(
                memory_id TEXT NOT NULL REFERENCES memory_records(id) ON DELETE CASCADE,
                entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE RESTRICT,
                revision INTEGER NOT NULL,
                kind TEXT NOT NULL,
                PRIMARY KEY(memory_id,entry_id)
            ) WITHOUT ROWID;
            CREATE INDEX memory_sources ON memory_evidence(entry_id,memory_id);
            CREATE TABLE memory_jobs(
                entry_id TEXT PRIMARY KEY NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                epoch INTEGER NOT NULL,
                revision INTEGER NOT NULL,
                token TEXT UNIQUE
            );

            CREATE VIRTUAL TABLE memory_search USING fts5(
                text, event, content='memory_records', content_rowid='rowid',
                tokenize='unicode61 remove_diacritics 2'
            );
            INSERT INTO memory_search(memory_search,rank) VALUES('secure-delete',1);
            CREATE TRIGGER memory_index_insert AFTER INSERT ON memory_records BEGIN
                INSERT INTO memory_search(rowid,text,event) VALUES(new.rowid,new.text,new.event);
            END;
            CREATE TRIGGER memory_index_delete AFTER DELETE ON memory_records BEGIN
                INSERT INTO memory_search(memory_search,rowid,text,event)
                VALUES('delete',old.rowid,old.text,old.event);
            END;
            CREATE TRIGGER memory_index_update AFTER UPDATE OF text,event ON memory_records BEGIN
                INSERT INTO memory_search(memory_search,rowid,text,event)
                VALUES('delete',old.rowid,old.text,old.event);
                INSERT INTO memory_search(rowid,text,event) VALUES(new.rowid,new.text,new.event);
            END;

            """)
        try createMemoryInvalidationTriggers()
    }

    private func createConsentBoundary() throws {
        // v5 cannot prove which captures followed activation. Start a new
        // epoch, retaining records and decisions without authorising old text.
        // Carry forward earlier automatic cutoffs even across clock changes.
        try execute("""
            DELETE FROM memory_jobs;
            ALTER TABLE memory_policy ADD COLUMN consent_revision INTEGER NOT NULL DEFAULT 1;
            ALTER TABLE memory_policy ADD COLUMN barrier INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE memory_policy ADD COLUMN legacy_links INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE entries ADD COLUMN memory_barrier INTEGER NOT NULL DEFAULT 0;
            UPDATE memory_records SET epoch=epoch+1 WHERE epoch=(SELECT epoch FROM memory_policy);
            UPDATE memory_policy SET epoch=epoch+1, history=0, barrier=(auto_cutoff IS NOT NULL),
                legacy_links=EXISTS(SELECT 1 FROM memory_evidence);
            CREATE INDEX memory_context ON memory_records(corrected DESC,created DESC,id DESC) WHERE confirmed=1;
            CREATE INDEX memory_proposals ON memory_records(id) WHERE confirmed=0;

            CREATE TABLE memory_manual_links(
                memory_id TEXT NOT NULL,
                entry_id TEXT NOT NULL,
                PRIMARY KEY(memory_id,entry_id),
                FOREIGN KEY(memory_id,entry_id) REFERENCES memory_evidence(memory_id,entry_id) ON DELETE CASCADE
            ) WITHOUT ROWID;
            CREATE TABLE memory_preserved(
                entry_id TEXT PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
                revision INTEGER NOT NULL,
                epoch INTEGER NOT NULL,
                barrier INTEGER NOT NULL
            ) WITHOUT ROWID;
            CREATE TRIGGER memory_preserved_change AFTER UPDATE OF memory_revision ON entries BEGIN
                DELETE FROM memory_preserved WHERE entry_id=old.id;
            END;
            CREATE TRIGGER memory_preserved_excluded AFTER INSERT ON entry_reviews WHEN new.excluded=1 BEGIN
                DELETE FROM memory_preserved WHERE entry_id=new.entry_id;
            END;
            CREATE TRIGGER memory_preserved_restricted AFTER UPDATE OF excluded ON entry_reviews WHEN new.excluded=1 BEGIN
                DELETE FROM memory_preserved WHERE entry_id=new.entry_id;
            END;
            """)
    }

    private func createHistoryGrants() throws {
        // v6 could not distinguish historical entries saved before the grant
        // from those saved later during a pause. Keep proven live captures
        // and every explicit link, but require renewed historical consent.
        guard let history = try rows("SELECT history FROM memory_policy", [], { sqlite3_column_int($0, 0) }).first else {
            throw JournalStoreError.database(SQLITE_CORRUPT)
        }
        if history != 0 {
            try cancelMemoryWork()
            try execute("""
                UPDATE memory_policy SET history=0, consent_revision=consent_revision+1,
                    legacy_links=legacy_links OR EXISTS(
                        SELECT 1 FROM memory_evidence x JOIN entries e ON e.id=x.entry_id
                        LEFT JOIN memory_manual_links g ON g.memory_id=x.memory_id AND g.entry_id=x.entry_id
                        WHERE g.memory_id IS NULL AND e.memory_epoch<>memory_policy.epoch);
                """)
        }
        // Stamp unproven captures at insertion, including recovery/imports.
        // A stale ticket cannot benefit from a grant made while the save was
        // pending. Delayed transcription never changes the stamp. Manual edits may tighten it.
        try execute("""
            ALTER TABLE memory_policy ADD COLUMN history_grant INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE entries ADD COLUMN memory_history_grant INTEGER NOT NULL DEFAULT 0;
            CREATE TRIGGER memory_history_capture AFTER INSERT ON entries
            WHEN new.memory_epoch=0 AND (SELECT history FROM memory_policy) BEGIN
                UPDATE entries SET memory_history_grant=(SELECT history_grant FROM memory_policy)
                WHERE rowid=new.rowid;
            END;

            -- Only deliberate manual selection may cross the history boundary.
            CREATE VIEW memory_selectable AS
                SELECT e.id,e.rowid AS rowid,e.memory_revision,e.text,e.created,e.kind,
                    (SELECT e.memory_epoch=epoch OR (history AND history_grant>e.memory_history_grant)
                     FROM memory_policy) AS allowed,
                    (SELECT consent_revision FROM memory_policy) AS consent_revision,e.memory_barrier
                FROM entries e WHERE e.text<>''
                  AND NOT EXISTS(SELECT 1 FROM entry_reviews r WHERE r.entry_id=e.id AND r.excluded=1)
                  AND NOT EXISTS(SELECT 1 FROM memory_blocks b WHERE instr(memory_key(e.text),b.key)>0);
            CREATE VIEW memory_allowed AS SELECT * FROM memory_selectable WHERE allowed;
            CREATE VIEW memory_linked AS
                SELECT a.*,x.memory_id,g.memory_id IS NOT NULL AS manual_selection
                FROM memory_evidence x JOIN memory_selectable a
                  ON a.id=x.entry_id AND a.memory_revision=x.revision AND a.kind=x.kind
                LEFT JOIN memory_manual_links g ON g.memory_id=x.memory_id AND g.entry_id=x.entry_id
                WHERE a.allowed OR g.memory_id IS NOT NULL;
            CREATE VIEW memory_visible AS
                SELECT m.* FROM memory_records m
                WHERE m.epoch=(SELECT epoch FROM memory_policy)
                  AND NOT EXISTS(SELECT 1 FROM memory_blocks b WHERE
                      instr(memory_key(m.text),b.key)>0 OR instr(memory_key(coalesce(m.event,'')),b.key)>0)
                  AND (m.method='manual' OR EXISTS(SELECT 1 FROM memory_evidence x WHERE x.memory_id=m.id))
                  AND NOT EXISTS(
                      SELECT 1 FROM memory_evidence x WHERE x.memory_id=m.id
                        AND NOT EXISTS(SELECT 1 FROM memory_linked a
                            WHERE a.memory_id=m.id AND a.id=x.entry_id));
            """)
    }

    private func createMemoryInvalidationTriggers() throws {
        // Entry deletion must take out *every* interpretation containing the
        // source before cascading foreign keys can erase just one edge.
        func invalidate(_ source: String) -> String {
            """
            DELETE FROM memory_records WHERE id IN
                (SELECT memory_id FROM memory_evidence WHERE entry_id=\(source));
            DELETE FROM memory_jobs WHERE entry_id=\(source);
            """
        }
        try execute("""
            CREATE TRIGGER memory_entry_delete BEFORE DELETE ON entries BEGIN
                \(invalidate("old.id"))
            END;
            CREATE TRIGGER memory_entry_change AFTER UPDATE OF text,kind,created ON entries
            WHEN old.text<>new.text OR old.kind<>new.kind OR old.created<>new.created BEGIN
                \(invalidate("old.id"))
                UPDATE entries SET memory_revision=old.memory_revision+1 WHERE id=old.id;
            END;
            CREATE TRIGGER memory_source_excluded AFTER INSERT ON entry_reviews WHEN new.excluded=1 BEGIN
                \(invalidate("new.entry_id"))
            END;
            CREATE TRIGGER memory_exclusion_changed AFTER UPDATE OF excluded ON entry_reviews
            WHEN new.excluded=1 BEGIN
                \(invalidate("new.entry_id"))
            END;
            """)
    }
}
