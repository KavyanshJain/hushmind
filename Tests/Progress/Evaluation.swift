import Foundation
import SQLite3

private struct Example: Decodable {
    let day: Int
    let voice: Bool
    let text: String
    let events: [Expected]
    let `repeat`: Bool?
    struct Expected: Decodable {
        let kind: String
        let anchor: String
        let project: String
    }
}

extension JournalStore {
    func score(structured: Bool) throws {
        let path = URL(fileURLWithPath: "Tests/Progress/independent.json")
        let samples = try JSONDecoder().decode([Example].self, from: Data(contentsOf: path))
        try enable()
        var sources = [UUID]()
        for sample in samples {
            sources.append(try write(sample.day, sample.text, voice: sample.voice, drain: !structured))
            if structured {
                // This arm supplies explicit project labels and distinct occurrence
                // IDs. Its score measures storage and links only.
                let items = sample.events.enumerated().map { index, expected in
                    ProgressObservation(kind: ProgressKind(rawValue: expected.kind)!, quote: expected.anchor,
                        project: expected.project.isEmpty ? nil : "Project " + expected.project,
                        identity: "\(sample.day)-\(index)", timing: "reported", repeated: false)
                }
                try injectFixture(items, job: nextAnalysis()!)
            }
        }
        let predicted = try all()
        let expected = samples.flatMap(\.events)
        var pairs = [UUID: Int]()
        var unsupported = 0, assignments = 0, extra = 0, repeats = 0
        var start = 0
        for (index, sample) in samples.enumerated() {
            let actual = predicted.filter { $0.source == sources[index] }
            if sample.repeat == true && actual.isEmpty { repeats += 1 }
            var unused = Set(start..<(start+sample.events.count))
            for item in actual {
                guard let match = unused.sorted().first(where: {
                    expected[$0].kind == item.kind.rawValue &&
                    item.quote.localizedCaseInsensitiveContains(expected[$0].anchor)
                }) else {
                    if item.kind == .completed { unsupported += 1 }
                    extra += 1
                    continue
                }
                pairs[item.id] = match
                unused.remove(match)
                let title = expected[match].project
                let target = structured && !title.isEmpty ? "Project " + title : title
                if (item.project ?? "") == target { assignments += 1 }
            }
            start += sample.events.count
        }
        var correct = 0, proposed = 0, total = 0, merges = 0
        for i in expected.indices where !expected[i].project.isEmpty {
            total += expected.prefix(i).filter { $0.project == expected[i].project }.count
        }
        for (i, event) in predicted.enumerated() {
            let peers = try progressEvents(relatedTo: event.id, limit: 100)
            for other in predicted.prefix(i) where peers.contains(where: { $0.id == other.id }) {
                proposed += 1
                if let a = pairs[event.id], let b = pairs[other.id], !expected[a].project.isEmpty,
                   expected[a].project == expected[b].project { correct += 1 }
                else { merges += 1 }
            }
        }
        let result = ["expected": expected.count, "predicted": predicted.count, "correct": pairs.count,
            "unmatched": extra, "unmatchedCompletions": unsupported,
            "expectedCompletions": expected.filter { $0.kind == "completed" }.count,
            "predictedCompletions": predicted.filter { $0.kind == .completed }.count,
            "projectOrNoneCorrectAmongMatched": assignments, "expectedPairs": total,
            "predictedPairs": proposed, "correctPairs": correct, "incorrectLinks": merges,
            "repeatEntriesWithNoEvent": repeats, "repeatEntries": samples.filter { $0.repeat == true }.count]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted,.sortedKeys]), as: UTF8.self))
    }
}

func measure() throws {
    func time(_ action: () throws -> Void) rethrows -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        try action()
        return Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
    }
    func stats(_ values: [Double]) -> String {
        let ordered = values.sorted()
        return String(format: "%.3f/%.3f/%.3f", ordered[values.count/2], ordered[(values.count*95-1)/100], ordered.last!)
    }
    let enabled = CommandLine.arguments.last == "enabled"
    try fixture { _, store in
        if enabled { try store.enable() }
        var saves = [Double](), analysis = [Double](), queries = [Double]()
        var peak: UInt64 = 0
        for i in 0..<500 {
            let text = "I completed module \(i) for Project Cedar."
            saves.append(try time { try store.saveText(id: UUID(), text: text) })
            analysis.append(try time { try store.processAnalysis(store.nextAnalysis()!) })
            if i % 10 == 9 { peak = max(peak, ProcessMeter.usage(getpid())!.footprint) }
        }
        if enabled {
            let seed = try store.all().first!.id
            for _ in 0..<100 {
                queries.append(try time { try require(store.progressEvents(relatedTo: seed).count == 32) })
            }
            print("related32 ms " + stats(queries))
        }
        try store.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        let bytes = try store.rows("SELECT page_count*page_size FROM pragma_page_count,pragma_page_size", []) {
            sqlite3_column_int64($0, 0)
        }.first!
        print("enabled \(enabled), save ms \(stats(saves)), analysis ms \(stats(analysis)), SQLite bytes \(bytes), peak sampled footprint \(peak)")
    }
}
