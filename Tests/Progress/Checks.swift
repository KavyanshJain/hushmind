import Foundation
import SQLite3

func require(_ condition: @autoclosure () throws -> Bool, line: Int = #line) throws {
    guard try condition() else { fatalError("Progress check failed at \(line)") }
}

func fixture(_ body: (URL, JournalStore) throws -> Void) throws {
    let url = URL(fileURLWithPath: ".build/b13/fixture-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    try body(url, JournalStore(root: url))
    try FileManager.default.removeItem(at: url)
}

extension JournalStore {
    func enable() throws {
        try applyMemory(.permissions(enabled: true, epoch: memorySettings().epoch))
    }

    // A month of simulated captures at noon UTC. No label reaches the analyzer.
    @discardableResult
    func write(_ day: Int, _ words: String, voice: Bool = false, drain: Bool = true) throws -> UUID {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_767_268_800 + 86400 * Double(day-1))
        try saveText(id: id, text: words)
        try run("UPDATE entries SET created=?,kind=?,creation_zone='UTC' WHERE id=?",
                [.date(date), .text(voice ? "voice" : "text"), .uuid(id)])
        if drain { try require(processAnalysis(nextAnalysis()!)) }
        return id
    }

    func all() throws -> [ProgressEvent] { try progressEvents(limit: 100) }
    func record(_ id: UUID) throws -> PersonalMemory {
        try memories(query: "", offset: 0, limit: 100).first { $0.id == id }!
    }

    func structured() throws {
        try enable()
        for (i, project) in ["Project A", "Project A", "Project A2", "", "Project A"].enumerated() {
            let quote = "Unit \(i)"
            try write(i+1, quote, drain: false)
            let sample = ProgressObservation(kind: i == 0 ? .started : .completed, quote: quote,
                project: project.isEmpty ? nil : project, identity: "Unit \(i == 4 ? 1 : i)", timing: "reported", repeated: false)
            try injectFixture([sample], job: nextAnalysis()!)
        }
        let events = try all()
        try require(events.count == 4)
        try require(events.map(\.quote) == ["Unit 3","Unit 2","Unit 1","Unit 0"])
        for event in events {
            let peers = try progressEvents(relatedTo: event.id)
            try require(peers.count == (event.project == "Project A" ? 1 : 0))
            try require(peers.allSatisfy { $0.project == event.project && $0.id != event.id })
        }
        try delete(id: events[2].source)
        try require(progressEvents(relatedTo: events[3].id).isEmpty && all().count == 3)
        try write(6, "I worked on Copper Finch.")
        try write(7, "I practiced chords for Copper Finch.")
        try require(all().prefix(2).allSatisfy { $0.project == nil })
        let start = try write(8, "I started Copper Finch.")
        let first = try all().first!
        try require(progressEvents(relatedTo: first.id).count == 2)
        try applyMemory(.exclude(start))
        try require(all().prefix(2).allSatisfy { $0.project == nil })
        print("PASS structured 4 events, 6 unordered pairs, 1 duplicate and cascading removal")
    }

    func month() throws {
        try write(1, "I finished my historical essay.")
        try enable()
        try write(2, "I started Project Aurora.")
        try write(3, "I learned SQLite while working on Project Aurora.", voice: true)
        try write(4, "I completed the recorder for Project Aurora.")
        try write(5, "I couldn't finish the export feature.")
        try write(7, "I resumed work on Project Aurora.")
        try write(8, "I finally finished the export feature for Project Aurora.")
        try write(9, "I completed the recorder for Project Aurora.")
        try write(11, "I graduated yesterday and delivered my first paid project.")
        try write(12, "I plan to paint the shed.")
        try write(13, "I cancelled my plan to paint the shed.")
        try write(14, "I started Project Aurora North.")
        try write(15, "Mira graduated. Alex finished Project Aurora.")
        try write(16, "I finished Project Aurora in my head.")
        try write(17, "I finished Project Aurora. Actually I didn't.")
        try write(18, "I finished half of the tests for Project Aurora.")
        try write(19, "I worked on Project Aurora North.")
        try write(20, "I finished the trail today.")
        try write(21, "I finished the trail today.")
        let events = try all()
        try require(events.count == 15 && events.allSatisfy { !$0.confirmed })
        try require(events.map(\.day) == events.map(\.day).sorted(by: >))
        try require(events.filter { $0.kind == .completed }.count == 6)
        try require(events.first(where: { $0.quote.contains("graduated") })?.day == "2026-01-10")
        try require(events.filter { $0.kind == .attempted && $0.project == nil }.count == 1)
        try require(events.filter { $0.kind == .planned || $0.kind == .cancelled }.count == 2)
        let seed = events.first { $0.project == "Project Aurora" && $0.kind == .started }!
        let peers = try progressEvents(relatedTo: seed.id)
        try require(peers.map(\.kind) == [.partial,.completed,.resumed,.completed,.learned])
        try require(peers.allSatisfy { $0.project == "Project Aurora" })
        try require(memoryContext(query: "", limit: 20).isEmpty)
        try applyMemory(.block("recorder"))
        try require(progressEvents(relatedTo: seed.id).count == 4)
        try applyMemory(.unblock("recorder"))
        try applyMemory(.exclude(peers[0].source))
        _ = try setReviewExcluded(id: peers[0].source, excluded: false)
        try processAnalysis(nextAnalysis()!)
        try require(progressEvents(relatedTo: seed.id).count == 4)
        let original = peers[1]
        try update(id: original.source, text: "I tried to finish the export feature for Project Aurora.")
        try require(progressEvents(relatedTo: original.id).isEmpty)
        try processAnalysis(nextAnalysis()!)
        try require(all().first(where: { $0.source == original.source })?.kind == .attempted)
        let confirmed = try record(seed.id)
        try applyMemory(.revise(confirmed, text: confirmed.text, edit: .confirm))
        try require(memoryContext(query: "", limit: 5).count == 1)
        try applyMemory(.revise(record(peers[3].id), text: "Only a prototype", edit: .correct))
        try require(record(peers[3].id).corrected && progressEvents(relatedTo: seed.id).isEmpty)
        try require(all().map(\.id) == [seed.id])
        try write(22, "I finally completed the recorder for Project Aurora.")
        try require(all().count == 1)
        try write(23, "I learned pottery.")
        let pottery = try all().first!
        try write(24, "I completed the pot.", drain: false)
        let stale = try nextAnalysis()!
        let prepared = try prepareProgress(stale)
        try applyMemory(.remove(record(pottery.id), reason: .forget))
        try require(transaction { try consumeAnalysis(stale, progress: prepared) })
        try write(25, "I learned pottery. A quiet afternoon.")
        try require(all().count == 1 && memories(query: "pottery", offset: 0, limit: 10).isEmpty)
        try write(26, "I started Project Fog.", drain: false)
        let old = try nextAnalysis()!
        let previous = try prepareProgress(old)
        try update(id: old.entry.id, text: "I worked on Project Rain.")
        try require(!transaction { try consumeAnalysis(old, progress: previous) })
        let revised = try nextAnalysis()!
        try require(processAnalysis(revised) && !processAnalysis(revised))
        try require(all().count == 2)
        try write(27, "I started Project Lake.", drain: false)
        let before = try nextAnalysis()!
        let work = try prepareProgress(before)
        try applyMemory(.reset)
        try applyMemory(.permissions(allowHistory: true, epoch: memorySettings().epoch))
        try require(transaction { try consumeAnalysis(before, progress: work) })
        try update(id: seed.source, text: "I finished Project Aurora.")
        try processAnalysis(nextAnalysis()!)
        try rebuildMemoryIndex()
        try require(all().isEmpty && memories(query: "", offset: 0, limit: 100).isEmpty)
        try require(!list(query: "pottery", offset: 0, limit: 10).isEmpty)
        try write(29, "I learned pottery.")
        try require(all().isEmpty)
        try write(30, "I started Project Fern.", drain: false)
        print("PASS month, chronology, 2 achievements, 2 distinct trail days, correction, forgetting, exclusion, reset, stale jobs")
    }

    func races() throws {
        let parser = LocalProgressExtractor()
        for text in ["I and finished", "I just and graduated", "I almost finished it.",
                     "I imagined I graduated.", "I finished it.", "Draft for my character:\nI graduated.",
                     "I finished the report. I was wrong.", "I couldn't finish the book but I finished it in my head."] {
            try require(parser.observations(in: text).isEmpty)
        }
        try require(parser.observations(in: "I managed to start my application.").isEmpty)
        try require(parser.observations(in: "I picked up the groceries.").isEmpty)
        try require(parser.observations(in: String(repeating: "I plan to read. ", count: 20)).count == 12)
        try enable()
        try applyMemory(.block("Blue"))
        try write(1, "I started Project Blue.", drain: false)
        try applyMemory(.unblock("Blue"))
        try processAnalysis(nextAnalysis()!)
        for mode in 0..<4 {
            try write(2, "I started Project Blue.", drain: false)
            let job = try nextAnalysis()!
            let work = try prepareProgress(job)
            try require(work != nil)
            switch mode {
            case 0:
                try applyMemory(.block("Blue"))
                try applyMemory(.unblock("Blue"))
            case 1:
                try applyMemory(.permissions(paused: true, epoch: memorySettings().epoch))
                try write(3, "I graduated.", drain: false)
                try applyMemory(.permissions(paused: false, epoch: memorySettings().epoch))
            case 2: try applyMemory(.exclude(job.entry.id))
            default: try delete(id: job.entry.id)
            }
            try transaction { _ = try consumeAnalysis(job, progress: work) }
            while let remaining = try nextAnalysis() { try processAnalysis(remaining) }
            try require(all().isEmpty)
        }
        try write(4, "I learned to ski.", drain: false)
        try execute("CREATE TRIGGER fault BEFORE INSERT ON memory_progress BEGIN SELECT RAISE(ABORT,'test'); END;")
        let retry = try nextAnalysis()!
        do { try processAnalysis(retry); fatalError() } catch JournalStoreError.database { }
        try require(nextAnalysis()?.token == retry.token && all().isEmpty)
        try execute("DROP TRIGGER fault")
        try require(processAnalysis(retry) && all().count == 1)
        try require(rows("PRAGMA foreign_key_check", [], { _ in true }).isEmpty)
        print("PASS blocked capture, pause, exclusion, deletion, failed write rollback and retry")
    }
}

@main struct Checks {
    static func main() throws {
        switch CommandLine.arguments.dropFirst().first {
        case "score", "structured": try fixture { _, store in
            try store.score(structured: CommandLine.arguments[1] == "structured")
        }
        case "measure": try measure()
        #if CONTEXT_TEST
        case "context": try contextualChecks()
        case "exposed","independent","hinglish": try evaluateContext(CommandLine.arguments[1])
        case "long": try longEntries()
        #endif
        default:
            try fixture { _, store in try store.structured() }
            try fixture { _, store in try store.races() }
            try fixture { root, store in
                try store.month()
                let reopened = try JournalStore(root: root)
                try require(reopened.all().isEmpty && reopened.processAnalysis(reopened.nextAnalysis()!))
                try require(reopened.all().map(\.project) == ["Project Fern"])
                try require(JournalStore(root: root).all().map(\.id) == reopened.all().map(\.id))
                print("PASS two reopens and exactly one post-reset event")
            }
        }
    }
}
