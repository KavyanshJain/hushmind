import Foundation

private struct Sample: Decodable {
    struct Event: Decodable {
        let kind: String
        let anchor: String
        let project: String
    }
    let history: Int?
    let day: Int
    let voice: Bool
    let text: String
    let events: [Event]
    let `repeat`: Bool?
    let retracted: Bool?
    let action: String?
}

// Free-text only. Keep action probes separate so broad suppression after
// forgetting cannot erase the earlier history before it is scored.
func evaluateContext(_ name: String) throws {
    let path = name == "exposed" ? "Tests/Progress/independent.json" : "Tests/Context/\(name).json"
    let samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    var result = [String:Int]()
    func count(_ key: String, _ n: Int = 1) { result[key,default:0] += n }
    for key in ["matches","predicted","expected","completions","completionMatches","expectedCompletions",
                "projectCorrect","assigned","expectedAssigned","associatedCorrect","links","correctLinks","expectedLinks",
                "extractableLinks","conditionalPredictions","wrongMerges","duplicates","repeatRows","retracted",
                "retractedAbsent","excluded","excludedAbsent","forgotten","forgottenAbsent","forgetAbstained"] { count(key,0) }
    for (_,history) in Dictionary(grouping: samples, by: { $0.history ?? 0 }) {
        try fixture { _, store in
            try store.enable()
            let rows = history.filter { $0.action == nil }
            var sources = [UUID]()
            for row in rows {
                sources.append(try store.write(row.day,row.text,voice:row.voice))
            }
            let expected = rows.flatMap(\.events)
            let observed = try store.all()
            count("histories")
            count("scoredEntries",rows.count)
            count("predicted",observed.count)
            count("expected",expected.count)
            count("expectedAssigned",expected.filter { !$0.project.isEmpty }.count)
            count("assigned",observed.filter { $0.project != nil }.count)
            count("completions",observed.filter { $0.kind == .completed }.count)
            count("expectedCompletions",expected.filter { $0.kind == "completed" }.count)
            var mapped = [UUID:Int](), base = 0
            for (i,row) in rows.enumerated() {
                let items = observed.filter { $0.source == sources[i] }
                if row.repeat == true {
                    count("repeatRows")
                    count("duplicates",items.filter { $0.kind == .completed }.count)
                }
                if row.retracted == true {
                    count("retracted")
                    count("retractedAbsent",items.contains(where: { $0.kind == .completed }) ? 0 : 1)
                }
                var pool = Set(base..<(base+row.events.count))
                for item in items {
                    guard let j = pool.sorted().first(where: {
                        item.kind.rawValue == expected[$0].kind &&
                        item.quote.localizedCaseInsensitiveContains(expected[$0].anchor)
                    }) else { continue }
                    pool.remove(j)
                    mapped[item.id] = j
                    count("matches")
                    if item.kind == .completed { count("completionMatches") }
                    if projectKey(item.project ?? "") == projectKey(expected[j].project) {
                        count("projectCorrect")
                        if item.project != nil { count("associatedCorrect") }
                    }
                }
                base += row.events.count
            }
            func linked(_ i: Int, _ j: Int) -> Bool {
                !expected[i].project.isEmpty && projectKey(expected[i].project) == projectKey(expected[j].project)
            }
            let extracted = Set(mapped.values)
            for i in expected.indices {
                for j in 0..<i where linked(i,j) {
                    count("expectedLinks")
                    if extracted.contains(i) && extracted.contains(j) { count("extractableLinks") }
                }
            }
            for (i,event) in observed.enumerated() {
                let peers = Set(try store.progressEvents(relatedTo: event.id, limit: 100).map(\.id))
                for other in observed.prefix(i) where peers.contains(other.id) {
                    count("links")
                    if let a = mapped[event.id], let b = mapped[other.id] {
                        count("conditionalPredictions")
                        if linked(a,b) { count("correctLinks") }
                        else { count("wrongMerges") }
                    }
                }
            }
            for row in history where row.action != nil {
                let id = try store.write(row.day,row.text,voice:row.voice)
                if row.action == "exclude" {
                    count("excluded")
                    try store.applyMemory(.exclude(id))
                } else if row.action == "forget" {
                    guard let item = try store.all().first(where: { $0.source == id }) else {
                        count("forgetAbstained")
                        continue
                    }
                    count("forgotten")
                    try store.applyMemory(.remove(store.record(item.id), reason: .forget))
                    let replay = try store.write(row.day+1,row.text,voice:row.voice)
                    try require(!store.all().contains { $0.source == replay })
                } else { fatalError("Unknown action") }
                try store.rebuildMemoryIndex()
                try require(!store.all().contains { $0.source == id })
                count(row.action == "exclude" ? "excludedAbsent" : "forgottenAbsent")
            }
        }
    }
    print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted,.sortedKeys]), as: UTF8.self))
}

func longEntries() throws {
    func sample(_ words: String, enabled: Bool) throws {
        try fixture { _, store in
            if enabled { try store.enable() }
            var saves = [Double](), work = [Double]()
            for _ in 0..<32 {
                let began = ProcessInfo.processInfo.systemUptime
                try store.saveText(id: UUID(), text: words)
                let saved = ProcessInfo.processInfo.systemUptime
                try store.processAnalysis(store.nextAnalysis()!)
                saves.append((saved-began)*1000)
                work.append((ProcessInfo.processInfo.systemUptime-saved)*1000)
            }
            print("bytes \(words.utf8.count), enabled \(enabled), 32 saves ms p95 \(saves.sorted()[30]), analysis ms p95 \(work.sorted()[30])")
        }
    }
    let passage = "I worked on the draft for Project Harbor. The early morning ferry came through the fog while I was eating toast. "
    for n in [120,180] {
        for mode in [false,true] { try sample(String(repeating: passage,count:n),enabled:mode) }
    }
}
