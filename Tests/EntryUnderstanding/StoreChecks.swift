import Foundation
import Darwin

private func require(_ condition: Bool, _ line: Int = #line) {
    if !condition { fatalError("Entry processing check failed at line \(line)") }
}

@main enum StoreChecks {
    static func main() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lab-fixture-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        if CommandLine.arguments.last == "measure" {
            try await measure(JournalStore(root: folder))
            return
        }
        let id = UUID()
        let original = "I feel happy. I need to finish the report before Friday. I finally submitted my assignment."
        do {
            let store = try JournalStore(root: folder)
            try store.saveText(id: id, text: original)
            let old = try store.nextAnalysis()!
            try store.update(id: id, text: original + " I am tired.")
            try require(!store.commitAnalysis(old, old.run()))
            let revised = try store.nextAnalysis()!
            _ = try store.setReviewExcluded(id: id, excluded: true)
            try require(store.nextAnalysis() == nil)
            _ = try store.setReviewExcluded(id: id, excluded: false)
            try require(!store.commitAnalysis(revised, revised.run()))
        }
        let store = try JournalStore(root: folder)
        func drain() throws {
            while let job = try store.nextAnalysis() {
                let result = try job.run()
                try require(store.commitAnalysis(job, result))
                try require(!store.commitAnalysis(job, result))
            }
        }
        func moods() throws -> [MoodRecord] {
            try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 100)
        }
        func tasks() throws -> [JournalTask] { try store.reminderState().tasks }
        try drain()
        try require(store.entry(id: id)?.completedCount == 1)
        try require(tasks().count == 1 && tasks()[0].dueKind == "before" && !tasks()[0].alert)
        let observed = try moods()
        require(observed.count == 2 && observed.allSatisfy { $0.isInferred && !$0.isManual })
        _ = try store.updateFeeling(entryID: id, id: observed[0].id.uuidString, label: "Quiet", state: "confirmed")
        _ = try store.updateFeeling(entryID: id, id: observed[1].id.uuidString, label: observed[1].labels[0], state: "dismissed")
        try require(store.cancelReminder(id: tasks()[0].id))
        try store.update(id: id, text: original + " I am tired. A new line.")
        try drain()
        try require(tasks().isEmpty && moods().count == 1 && moods()[0].labels == ["Quiet"] && !moods()[0].isInferred)
        _ = try store.updateFeeling(entryID: id, id: observed[0].id.uuidString, label: "Quiet", state: "dismissed")
        try require(moods().isEmpty)
        try store.execute("INSERT INTO entry_search(entry_search) VALUES('rebuild')")
        try require(store.nextAnalysis() == nil && store.entry(id: id)?.original == original)
        let voice = UUID(), staged = folder.appendingPathComponent("Staging/test.wav")
        try Data("fiction".utf8).write(to: staged)
        try store.saveAudio(id: voice, staged: staged, transcribe: true, capture: store.memoryCapture(id: voice))
        let retry = try store.claim()!
        try store.fail(retry)
        try store.retry(id: voice)
        let current = try store.claim()!
        try store.complete(retry, text: "Remind me tomorrow at 8 AM to call Jo.")
        try require(store.nextAnalysis() == nil)
        let transcript = "um i felt relieved i finished the invoice"
        try store.complete(current, text: transcript)
        try drain()
        try require(store.entry(id: voice)?.reading != transcript)
        let correction = "My own words about the orchard."
        try store.update(id: voice, text: correction)
        try store.complete(current, text: "I am worried.")
        try drain()
        try require(store.entry(id: voice)?.reading == correction && store.entry(id: voice)?.original == transcript)
        try require(store.list(query: "orchard", offset: 0, limit: 1).first?.id == voice)
        try require(store.list(query: "invoice", offset: 0, limit: 1).first?.id == voice)
        try store.delete(id: voice)
        let action = UUID()
        let schedule = "Remind me tomorrow at 5 PM to call Maya."
        try store.saveText(id: action, text: schedule)
        try drain()
        let first = try tasks()[0]
        try store.renameTask(first.id, title: "call Sam")
        try store.update(id: action, text: schedule.replacingOccurrences(of: "Maya", with: "Sam"))
        try drain()
        try require(tasks().count == 1 && tasks()[0].id == first.id)
        try require(store.finishReminder(id: first.id))
        try store.update(id: action, text: schedule + " Done.")
        try drain()
        try require(tasks().count == 1 && tasks()[0].isDone)
        try store.delete(id: action)
        let duplicate = UUID()
        try store.saveText(id: duplicate, text: schedule + " Remind me tomorrow at 7 PM to call Maya.")
        try drain()
        try require(tasks().count == 2 && tasks().allSatisfy(\.alert))
        try store.update(id: duplicate, text: "I feel worried.")
        let deleted = try store.nextAnalysis()!
        try store.delete(id: duplicate)
        try require(!store.commitAnalysis(deleted, deleted.run()) && tasks().isEmpty)
        try store.delete(id: id)
        try require(moods().isEmpty && store.nextAnalysis() == nil)
        print("PASS revision, exclusion, reopen, exact evidence, task decisions, Moodlets, retry, manual editing, FTS and deletion")
    }

    static func measure(_ store: JournalStore) async throws {
        func elapsed(_ start: UInt64) -> Double { Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6 }
        var saves = [Double](), analysis = [Double](), writes = [Double]()
        let note = "I feel relieved. I finally submitted the report. I need to finish the assignment before Friday. Meeting with Alex at 11am today."
        let before = ProcessMeter.usage(getpid())!
        for _ in 0..<250 {
            var t = DispatchTime.now().uptimeNanoseconds
            try store.saveText(id: UUID(), text: note)
            saves.append(elapsed(t))
            t = DispatchTime.now().uptimeNanoseconds
            let job = try store.nextAnalysis()!
            let result = try job.run()
            analysis.append(elapsed(t))
            t = DispatchTime.now().uptimeNanoseconds
            try require(store.commitAnalysis(job, result))
            writes.append(elapsed(t))
        }
        let after = ProcessMeter.usage(getpid())!
        func p95(_ values: [Double]) -> Double { values.sorted()[Int(ceil(0.95 * Double(values.count))) - 1] }
        print("250 saves ms p95", p95(saves), "read+analyze", p95(analysis), "commit", p95(writes),
              "total CPU ms", Double(after.cpuNS - before.cpuNS) / 1e6, "final RSS MiB", Double(after.rss)/1048576)
        // Populate a separate blank database for a single contention probe.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lab-contention-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let heavy = try JournalStore(root: root)
        try DensityFixture.prepare(heavy, entries: 100_000)
        try DensityFixture.populate(heavy, entries: 100_000, memories: 100_000)
        let start = DispatchTime.now().uptimeNanoseconds
        try heavy.saveText(id: UUID(), text: note)
        let ordinary = elapsed(start)
        let reset = Task.detached {
            let start = DispatchTime.now().uptimeNanoseconds
            try heavy.applyMemory(.reset)
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        }
        try await Task.sleep(for: .milliseconds(20))
        let t = DispatchTime.now().uptimeNanoseconds
        let id = UUID()
        try heavy.saveText(id: id, text: note)
        let contended = elapsed(t)
        print("100k/100k ms single normal save", ordinary, "save during reset", contended, "reset", try await reset.value)
        try require(heavy.entry(id: id)?.original == note && heavy.nextAnalysis() != nil)
    }
}
