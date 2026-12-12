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
                """, [.text(label), .text(state), .uuid(entryID), .text(id), .uuid(entryID)])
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
