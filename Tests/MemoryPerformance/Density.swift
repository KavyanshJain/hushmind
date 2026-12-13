import Darwin
import Foundation
import SQLite3

@main enum Density {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3, let n = Int(args[1]), let count = Int(args[2]),
              DensityFixture.sizes[n]?.contains(count) == true else { throw DensityFixture.Failure.unexpectedFixture }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("density-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try JournalStore(root: root)
        func scalar(_ sql: String) throws -> Int { try DensityFixture.scalar(store, sql) }
        func bytes() throws -> Int {
            try scalar("SELECT (page_count-freelist_count)*page_size FROM pragma_page_count,pragma_page_size,pragma_freelist_count")
        }
        var samples: [String: [Double]] = [:]
        func time<T>(_ key: String, _ operation: () throws -> T) rethrows -> T {
            let t = DispatchTime.now().uptimeNanoseconds
            let value = try operation()
            samples[key, default: []].append(Double(DispatchTime.now().uptimeNanoseconds-t) / 1e6)
            return value
        }
        let begin = DispatchTime.now().uptimeNanoseconds
        let before = ProcessMeter.usage(getpid())
        try time("prepare") { try DensityFixture.prepare(store, entries: n) }
        let baseline = try bytes()
        try time("bulk") { try DensityFixture.populate(store, entries: n, memories: count) }
        let total = try bytes()
        let index = try scalar("SELECT sum(pgsize) FROM dbstat WHERE name GLOB 'memory_search_*'")
        guard try scalar("SELECT count(*) FROM memory_visible") == count else { throw DensityFixture.Failure.unexpectedFixture }
        let epoch = try store.memorySettings().epoch
        let warm = try store.memorySources(query: "", offset: 0, limit: 100)
        guard warm.count == 100 else { throw DensityFixture.Failure.unexpectedFixture }
        for i in 0..<100 {
            let slip = String(format: "slip%06d", (i*937 % count) + 1)
            let browse = try time("browse") { try store.memories(query: "", offset: 24*(i%5), limit: 24) }
            let search = try time("search") { try store.memories(query: "project\(i%97)", offset: 0, limit: 24) }
            let evidence = try time("evidence") { try store.memories(query: slip, offset: 0, limit: 1) }
            let context = try time("context") { try store.memoryContext(query: "project\(i%97)", limit: 10) }
            let picker = try time("picker") { try store.manualHistorySources(query: String(format: "notebook %06d", i+1), offset: 0, limit: 1) }
            guard browse.count == 24, search.count == 24, evidence.count == 1, context.count == 10, picker.count == 1,
                  evidence[0].sources.count == ((i*937 % count + 1)%4 == 3 ? 0 : ((i*937 % count + 1)%10 == 0 ? 2 : 1))
            else { throw DensityFixture.Failure.unexpectedFixture }
            try time("write") { try store.applyMemory(.create(text: "Incremental fieldnote \(i)", sources: [warm[i]],
                                                             event: nil, validFrom: nil, validUntil: nil, epoch: epoch)) }
            guard let first = try store.memories(query: "fieldnote", offset: 0, limit: 1).first else { throw DensityFixture.Failure.unexpectedFixture }
            try time("correct") { try store.applyMemory(.revise(first, text: "Amended fieldnote \(i)", edit: .correct)) }
            guard let next = try store.memories(query: "amended", offset: 0, limit: 1).first, next.corrected else { throw DensityFixture.Failure.unexpectedFixture }
            try time("forget") { try store.applyMemory(.remove(next, reason: .forget)) }
            guard try store.memories(query: "fieldnote", offset: 0, limit: 1).isEmpty else { throw DensityFixture.Failure.unexpectedFixture }
        }
        for _ in 0..<3 { try time("rebuild") { try store.rebuildMemoryIndex() } }
        let hubs = try store.rows("SELECT id FROM entries WHERE rowid<=10 ORDER BY rowid", []) { UUID(uuidString: store.string($0, 0))! }
        for id in hubs { try time("exclude") { try store.applyMemory(.exclude(id)) } }
        guard hubs.count == 10, try scalar("SELECT count(*) FROM memory_records") == count-count/20 else { throw DensityFixture.Failure.unexpectedFixture }
        try time("reset") { try store.applyMemory(.reset) }
        guard try scalar("SELECT count(*) FROM memory_records") == 0,
              try scalar("SELECT count(*) FROM entries") == n,
              try scalar("SELECT count(*) FROM pragma_foreign_key_check") == 0 else { throw DensityFixture.Failure.unexpectedFixture }
        let end = ProcessMeter.usage(getpid())
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let wall = Double(DispatchTime.now().uptimeNanoseconds - begin) / 1e9
        var summary: [String: Any] = ["entries":n, "memories":count, "used_bytes":total, "increment_bytes":total-baseline,
                                      "fts_bytes":index,"peak_rss_bytes":usage.ru_maxrss,"wall_s":wall,
                                      "sqlite": String(cString: sqlite3_libversion())]
        if let before, let end {
            summary["cpu_s"] = Double(end.cpuNS-before.cpuNS)/1e9
            if end.energyNJ > before.energyNJ { summary["estimated_joules"] = Double(end.energyNJ-before.energyNJ)/1e9 }
        }
        summary["ms"] = samples.mapValues { values -> [String: Any] in
            let v = values.sorted()
            if v.count < 100 { return ["observations":values] }
            return ["n":v.count,"median":(v[49]+v[50])/2, "p95":v[94], "p99":v[98]]
        }
        print(String(decoding: try JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]),as: UTF8.self))
    }
}
