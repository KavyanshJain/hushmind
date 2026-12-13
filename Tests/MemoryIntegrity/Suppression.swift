import Foundation
import SQLite3

/// Compile this same fixture against both the published Lab v5 sources and v6.
/// "reviewed" simulates a human marking known unrelated passages in the picker.
@main enum Suppression {
    enum Failure: Error { case inconsistent }
    static func main() throws {
        let arm = CommandLine.arguments[1]
        let repeats = 32
        var counters = [String: Int]()
        var timings = [String: [Double]]()
        func count(_ name: String, _ value: Int) { counters[name, default: 0] += value }
        func measure(_ name: String, _ body: () throws -> Void) throws {
            let start = DispatchTime.now().uptimeNanoseconds
            try body()
            timings[name, default: []].append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        for _ in 0..<repeats {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("lab-suppression-\(UUID())")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: root) }
            var target: UUID!, duplicate: UUID!, paraphrase: UUID!, uncertain: UUID!, unrelated: Set<UUID> = []
            let claim = "I ended my friendship with Mira"
            do {
                let store = try JournalStore(root: root)
                let epoch = try store.memorySettings().epoch
                try store.applyMemory(.permissions(enabled: true, epoch: epoch))
                func queue(_ text: String) throws -> UUID {
                    let id = try store.capture(text)
                    guard try store.queueMemoryJob(sourceID: id) else { throw Failure.inconsistent }
                    return id
                }
                _ = try queue("Silver Lake")
                _ = try queue("Watered basil")
                _ = try queue("Ran a mile")
                try measure("block") { try store.applyMemory(.block("Silver Lake")) }
                count("block_unrelated_jobs_cancelled", 2 - (try store.jobs()))
                while let work = try store.beginMemoryJob() {
                    guard work.source.text != "Silver Lake" else { throw Failure.inconsistent }
                    try store.applyMemory(.exclude(work.source.id))
                }

                target = try store.capture(claim)
                let evidence = try store.memorySources(query: "friendship", offset: 0, limit: 1)
                try store.applyMemory(.create(text: claim, sources: evidence, event: nil,
                                              validFrom: nil, validUntil: nil, epoch: epoch))
                let memory = try store.memories(query: "friendship", offset: 0, limit: 1)[0]
                let project = try queue("Compiled my first program")
                guard let proposal = try store.beginMemoryJob(), try store.completeMemoryJob(proposal) else {
                    throw Failure.inconsistent
                }
                let job = try queue("Submitted the application")
                guard let leased = try store.beginMemoryJob(), leased.source.id == job else { throw Failure.inconsistent }
                let lesson = try queue("Practiced piano scales")
                unrelated = [project, job, lesson]
                duplicate = try queue("I ENDED MY FRIENDSHIP WITH MIRA!")
                paraphrase = try queue("We went our separate ways after all those years")
                uncertain = try store.capture("Learned fractions")
                #if PRIOR_LAB
                let action = MemoryAction.remove(memory, reason: .forget)
                #else
                let approved = arm == "reviewed" ? try store.unrelatedReviewCandidates().filter { unrelated.contains($0.id) } : []
                let action = MemoryAction.remove(memory, reason: .forget, preserving: approved)
                #endif
                try measure("forget") { try store.applyMemory(action) }
                count("forget_unrelated_jobs_cancelled", 2 - (try store.jobs(in: unrelated)))
                count("unrelated_proposals_discarded", try store.memories(query: "Compiled", offset: 0, limit: 1).isEmpty ? 1 : 0)
                count("lease_retained", try store.completeMemoryJob(leased) ? 1 : 0)
                try store.rebuildMemoryIndex()
                count("forgotten_identity_after_rebuild", try store.hasRecord(memory.id) ? 1 : 0)
            }
            let reopened = try JournalStore(root: root)
            while let work = try reopened.beginMemoryJob() { _ = try reopened.completeMemoryJob(work) }
            let records = try reopened.memories(query: "", offset: 0, limit: 20)
            let ids = Set(records.flatMap(\.sources).map(\.id))
            count("unrelated_missing_after_relaunch", 3 - ids.intersection(unrelated).count)
            count("related_proposals_after_relaunch", ids.intersection([target, duplicate, paraphrase]).count)
            count("unreviewed_unrelated_suppressed", try reopened.queueMemoryJob(sourceID: uncertain) ? 0 : 1)
            count("related_in_context", try reopened.memoryContext(query: "friendship", limit: 1).count)
            let epoch = try reopened.memorySettings().epoch
            try reopened.applyMemory(.permissions(enabled: false, epoch: epoch))
            try reopened.applyMemory(.permissions(enabled: true, allowHistory: true, epoch: epoch))
            for id in [target!, duplicate!, paraphrase!] {
                count("old_related_requeued_after_reconsent", try reopened.queueMemoryJob(sourceID: id) ? 1 : 0)
            }
            count("retained_unrelated_after_reconsent", try reopened.memories(query: "", offset: 0, limit: 20)
                .flatMap(\.sources).filter { unrelated.contains($0.id) }.count)
            let repeated = try reopened.capture(claim + "!")
            let newParaphrase = try reopened.capture("That old pal and I no longer speak")
            count("fresh_exact_requeued", try reopened.queueMemoryJob(sourceID: repeated) ? 1 : 0)
            count("fresh_paraphrase_requeued", try reopened.queueMemoryJob(sourceID: newParaphrase) ? 1 : 0)
            if let work = try reopened.beginMemoryJob() {
                count("fresh_paraphrase_proposed", try reopened.completeMemoryJob(work) && work.source.id == newParaphrase ? 1 : 0)
            }
        }
        let summary: [String: Any] = ["arm": arm, "repetitions": repeats, "counts": counters, "sqlite": String(cString: sqlite3_libversion()),
            "ms": timings.mapValues { values in
                let sorted = values.sorted()
                return ["median": (sorted[15] + sorted[16]) / 2, "min": sorted.first!, "max": sorted.last!]
            }]
        print(String(decoding: try JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]), as: UTF8.self))
    }
}

private extension JournalStore {
    func capture(_ text: String) throws -> UUID {
        let id = UUID()
        try saveText(id: id, text: text)
        return id
    }

    func jobs(in subset: Set<UUID>? = nil) throws -> Int {
        try rows("SELECT entry_id FROM memory_jobs", []) { UUID(uuidString: string($0, 0))! }
            .filter { subset?.contains($0) ?? true }.count
    }

    func hasRecord(_ id: UUID) throws -> Bool {
        try !rows("SELECT 1 FROM memory_records WHERE id=?", [.uuid(id)]) { _ in true }.isEmpty
    }
}
