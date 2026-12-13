import Foundation
import Darwin
import SQLite3

/// Disposable standalone measurement. A new private directory is allocated on
/// every invocation. This binary cannot be pointed at an existing journal.
@main
enum Operations {
    enum Failure: Error { case consistency }
    static func main() throws {
        let n = Int(CommandLine.arguments.last ?? "") ?? 0
        guard [50000, 100000].contains(n) else { throw Failure.consistency }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lab-perf-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        var samples: [String: [Double]] = [:]
        func measure(_ label: String, _ block: () throws -> Void) rethrows {
            let start = DispatchTime.now().uptimeNanoseconds
            try block()
            samples[label, default: []].append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        func size(_ store: JournalStore) throws -> Int64 {
            try store.rows("SELECT (page_count-freelist_count)*page_size FROM pragma_page_count,pragma_page_size,pragma_freelist_count", []) {
                sqlite3_column_int64($0, 0)
            }.first!
        }
        var meter = ProcessMeter()
        let start = ProcessMeter.usage(getpid())
        let began = Date()
        var baseline: Int64 = 0, indexed: Int64 = 0
        let count = n / 25
        do {
            let store = try JournalStore(root: root)
            try store.applyMemory(.permissions(enabled: true, paused: false, allowHistory: true, epoch: store.memorySettings().epoch))
            try measure("seed_journal") {
                try store.transaction {
                    try store.execute("""
                        WITH RECURSIVE series(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM series WHERE i<\(n)),
                        fictional AS (SELECT i, printf('Fictional notebook %d. Working on garden plot %d. I planted rosemary and took a break by the windowsill.',i,i%40) AS note FROM series)
                        INSERT INTO entries(id,created,text,original,kind,status)
                        SELECT printf('00000000-0000-4000-8000-%012d',i),1600000000+i*1200,note,note,'text','none' FROM fictional;
                        """)
                }
            }
            baseline = try size(store)
            try measure("seed_memory") {
                // One source-backed interpretation per 25 entries. Time bulk
                // fixture inserts separately from durable individual operations.
                try store.transaction {
                    try store.execute("""
                        INSERT INTO memory_records(id,epoch,text,event,created,modified,method,algorithm,confirmed)
                            SELECT id,(SELECT epoch FROM memory_policy),printf('Rosemary plot %d notebook%06d',rowid%37,rowid),NULL,
                            created+60,created+60,'selection',1,1 FROM entries WHERE rowid%25=0;
                        INSERT INTO memory_evidence SELECT id,id,1,'text' FROM memory_records;
                        INSERT INTO memory_versions SELECT id,version,'create',created FROM memory_records;
                        """)
                }
            }
            indexed = try size(store)
            meter.sample()
        }
        for _ in 0..<12 {
            try measure("fresh_open_and_first_search") {
                let store = try JournalStore(root: root)
                guard try store.memories(query: "rosemary", offset: 0, limit: 24).count == 24 else { throw Failure.consistency }
            }
        }
        let store = try JournalStore(root: root)
        let epoch = try store.memorySettings().epoch
        let sources = try store.memorySources(query: "", offset: 0, limit: 100)
        guard sources.count == 100 else { throw Failure.consistency }
        for i in 0..<100 {
            try measure("browse") {
                guard try store.memories(query: "", offset: i % 5 * 24, limit: 24).count == 24 else { throw Failure.consistency }
            }
            try measure("context") {
                guard try store.memoryContext(query: i%2 == 0 ? "rosemary" : "plot \(i%37)", limit: 10).count == 10 else { throw Failure.consistency }
            }
            try measure("picker") {
                guard try store.memorySources(query: "notebook \(n-i)", offset: 0, limit: 20).first != nil else { throw Failure.consistency }
            }
            try measure("write") {
                try store.applyMemory(.create(text: "Fictional musings \(i)", sources: [sources[i]], event: nil,
                                              validFrom: nil, validUntil: nil, epoch: epoch))
            }
            guard let original = try store.memories(query: "musings", offset: 0, limit: 1).first,
                  original.sources == [sources[i]] else { throw Failure.consistency }
            try measure("correct") {
                try store.applyMemory(.revise(original, text: "Fictional correction \(i)", edit: .correct))
            }
            guard let update = try store.memories(query: "correction", offset: 0, limit: 1).first,
                  update.id == original.id, update.corrected else { throw Failure.consistency }
            try measure("forget") { try store.applyMemory(.remove(update, reason: .forget)) }
            guard try store.memoryContext(query: "correction", limit: 1).isEmpty else { throw Failure.consistency }
            meter.sample()
        }
        for _ in 0..<5 { try measure("reindex") { try store.rebuildMemoryIndex() } }
        guard try store.memories(query: "rosemary", offset: 0, limit: 1).count == 1 else { throw Failure.consistency }
        try measure("reset") { try store.applyMemory(.reset) }
        meter.sample()
        guard try store.memories(query: "rosemary", offset: 0, limit: 1).isEmpty,
              try store.list(query: "rosemary", offset: 0, limit: 1).count == 1,
              try store.rows("PRAGMA foreign_key_check", [], { _ in true }).isEmpty else { throw Failure.consistency }
        let end = ProcessMeter.usage(getpid())
        let elapsed = Date().timeIntervalSince(began)
        var result: [String: Any] = ["entries": n, "linked_memories": count, "journal_used_bytes": baseline,
                                    "incremental_used_bytes": indexed-baseline, "sampled_peak_footprint": meter.peakFootprint,
                                    "sampled_peak_rss": meter.peakRSS, "sample_count": meter.samples,
                                    "wall_seconds": elapsed, "sqlite": String(cString: sqlite3_libversion())]
        if let start, let end {
            result["one_core_percent"] = Double(end.cpuNS-start.cpuNS) / elapsed / 1e7
            result["estimated_joules"] = Double(end.energyNJ-start.energyNJ) / 1e9
        }
        result["ms"] = samples.mapValues { values in
            let v = values.sorted()
            func p(_ percentage: Int) -> Double { v[(percentage * v.count + 99) / 100 - 1] }
            return ["n": Double(v.count), "median": p(50), "p95": p(95), "p99": p(99)]
        }
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted,.sortedKeys]), as: UTF8.self))
    }
}
