#if HUSHMIND_QA || DENSITY_TEST
import Foundation
import SQLite3

/// Shared, deterministic fixture. Only built in the disposable QA host or the
/// standalone density program. Never accepts an external database path.
enum DensityFixture {
    enum Failure: Error { case unexpectedFixture }
    static let sizes = [50_000: [4_000, 25_000, 50_000], 100_000: [4_000, 25_000, 100_000]]

    static func prepare(_ store: JournalStore, entries: Int) throws {
        let epoch = try store.memorySettings().epoch
        try store.applyMemory(.permissions(enabled: true, paused: false, allowHistory: true, epoch: epoch))
        try store.lock.withLock {
            let original = try scalar(store, "SELECT count(*) FROM entries")
            guard sizes[entries] != nil, (original == 0 || original == 50_000),
                  try scalar(store, "SELECT count(*) FROM memory_records") == 0 else { throw Failure.unexpectedFixture }
            if original < entries {
                try store.transaction {
                    try store.execute("""
                        WITH RECURSIVE series(i) AS (
                            SELECT \(original + 1) UNION ALL SELECT i+1 FROM series WHERE i<\(entries)
                        ), notes AS (
                            SELECT i, printf('Fictional notebook %06d. Working on garden plot %d. I planted rosemary and stopped at the library.',i,i%40) AS note FROM series
                        )
                        INSERT INTO entries(id,created,text,original,kind,status)
                            SELECT printf('11111111-0000-4000-8000-%012d',i),1500000000+i*600,note,note,'text','none' FROM notes;
                        """)
                }
            }
            // Non-overlapping restrictions on 2% excluded and 2% vetoed sources.
            try store.transaction {
                try store.execute("""
                    INSERT INTO entry_reviews(entry_id,excluded) SELECT id,1 FROM entries WHERE rowid>\(entries*98/100);
                    INSERT INTO memory_source_veto SELECT id FROM entries WHERE rowid>\(entries*96/100) AND rowid<=\(entries*98/100);
                    """)
            }
        }
    }

    static func populate(_ store: JournalStore, entries: Int, memories: Int) throws {
        guard sizes[entries]?.contains(memories) == true else { throw Failure.unexpectedFixture }
        try store.lock.withLock {
            try store.transaction {
                // 25% direct, 65% single, 10% paired. Every twentieth
                // record links to one of ten high-fan-out sources.
                let width = entries * 96 / 100 - 10
                try store.execute("""
                    WITH RECURSIVE series(i) AS (
                        SELECT 1 UNION ALL SELECT i+1 FROM series WHERE i<\(memories)
                    ), stamps AS (
                        SELECT i, 1500000000+i*600 AS stamp FROM series
                    )
                    INSERT INTO memory_records(rowid,id,epoch,version,text,event,valid_from,valid_until,
                                               created,modified,method,algorithm,confirmed,corrected)
                    SELECT i,printf('22222222-0000-4000-8000-%012d',i),(SELECT epoch FROM memory_policy),
                           1+(i%10=1),printf('%s project%d slip%06d',
                               CASE i%5 WHEN 0 THEN 'Fieldwork ledger' WHEN 1 THEN 'Library visit'
                               WHEN 2 THEN 'Resumed practice' WHEN 3 THEN 'Garden planning'
                               ELSE 'Application draft' END,i%97,i),
                           CASE WHEN i%8=0 THEN 'around the spring break' END,
                           CASE WHEN i%5=2 THEN stamp END, CASE WHEN i%10=2 THEN stamp+86400 END,
                           stamp,stamp+60*(i%10=1),CASE WHEN i%4=3 THEN 'manual' ELSE 'selection' END,1,1,(i%10=1)
                    FROM stamps;
                    INSERT INTO memory_evidence(memory_id,entry_id,revision,kind)
                        SELECT m.id,e.id,e.memory_revision,e.kind FROM memory_records m
                        JOIN entries e ON e.rowid=CASE WHEN m.rowid%20=0 THEN (m.rowid/20-1)%10+1
                            ELSE 11+(m.rowid*37)%\(width) END WHERE m.method='selection';
                    INSERT INTO memory_evidence(memory_id,entry_id,revision,kind)
                        SELECT m.id,e.id,e.memory_revision,e.kind FROM memory_records m
                        JOIN entries e ON e.rowid=11+(m.rowid*37+1)%\(width) WHERE m.rowid%10=0;
                    INSERT INTO memory_versions SELECT id,1,'create',created FROM memory_records;
                    INSERT INTO memory_versions SELECT id,2,'correct',modified FROM memory_records WHERE corrected=1;
                    """)
                guard try scalar(store, "SELECT count(*) FROM memory_records") == memories,
                      try scalar(store, "SELECT count(*) FROM memory_evidence") == memories*85/100 else {
                    throw Failure.unexpectedFixture
                }
            }
        }
    }

    static func scalar(_ store: JournalStore, _ sql: String) throws -> Int {
        guard let number = try store.rows(sql, [], { Int(sqlite3_column_int64($0, 0)) }).first else {
            throw Failure.unexpectedFixture
        }
        return number
    }
}
#endif
