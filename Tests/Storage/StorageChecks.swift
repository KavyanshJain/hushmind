import Darwin
import Foundation
import SQLite3

@main
struct StorageChecks {
    private static let durableText = UUID(uuidString: "9C77A3F9-C717-463B-8364-93F5BC5E8405")!
    private static let durableVoice = UUID(uuidString: "3C4B72CD-2E43-460C-85C2-27398E360408")!

    static func main() {
        do {
            try run(CommandLine.arguments.dropFirst())
        } catch {
            FileHandle.standardError.write(Data("Storage check failed: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run(_ arguments: ArraySlice<String>) throws {
        switch arguments.first {
        case "__save-and-exit":
            let root = URL(fileURLWithPath: arguments.last!, isDirectory: true)
            try saveAndExit(root: root)
        case "benchmark":
            try require(arguments.count <= 2, "usage: benchmark [scratch parent]")
            try bench(parent: arguments.dropFirst().first)
        case "populate":
            try require(arguments.count == 2, "usage: populate <new directory or empty QA mount>")
            try populate(at: arguments.last!)
        case "check", nil:
            try require(arguments.count <= 2, "usage: check [scratch parent]")
            try integration(parent: arguments.dropFirst().first)
        case let mode?:
            throw Failure("Unknown storage check mode: \(mode)")
        }
    }

    private static func integration(parent: String?) throws {
        let root = try temporaryDirectory(parent: parent)
        defer { try? FileManager.default.removeItem(at: root) }
        let child = Process()
        child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        child.arguments = ["__save-and-exit", root.path]
        try child.run()
        child.waitUntilExit()
        try require(child.terminationStatus == 0, "cold save subprocess exited successfully")

        var oldJob: SpeechJob?
        do {
            let store = try JournalStore(root: root)
            let initial = try store.list(query: "", offset: 0, limit: 10)
            try require(initial.count == 2, "text and voice survived process exit without normal SQLite close")
            try require(initial.first?.id == durableVoice && initial.first?.status == "pending",
                        "newest voice is listed with pending job")
            try require(initial.last?.original == "A quiet café near the library.", "typed original survived relaunch")
            try require(try store.list(query: "cafe \"library\"", offset: 0, limit: 10).map(\.id) == [durableText],
                        "literal AND query finds accent-insensitive text")
            try require(try store.list(query: "near OR balcony", offset: 0, limit: 10).isEmpty,
                        "query terms cannot invoke FTS operators")
            try require(try store.list(query: "()", offset: 0, limit: 10).isEmpty, "punctuation-only query is safe")
            try require(try store.list(query: "", offset: 1, limit: 1).map(\.id) == [durableText],
                        "timeline pagination advances")
            try require(try store.list(query: "", offset: 0, limit: 0).isEmpty, "zero-sized page is empty")
            oldJob = try store.claim()
            try require(oldJob?.id == durableVoice, "pending recording can be claimed")
            try require(try store.claim() == nil, "only one job can be in flight")
        }

        let store = try JournalStore(root: root)
        let recovered = try unwrap(store.claim(), "interrupted claim recovers on reopen")
        try require(recovered.id == durableVoice && recovered.token != oldJob?.token, "recovered claim gets a new token")
        try require(try Data(contentsOf: recovered.audio) == Data("fixture audio bytes".utf8),
                    "audio content survived file handoff")
        try store.complete(try unwrap(oldJob, "initial claim"), text: "stale transcript")
        try require(try store.list(query: "stale", offset: 0, limit: 5).isEmpty, "stale completion is ignored")

        try store.fail(recovered)
        try store.pruneAudio(olderThan: .distantFuture)
        try require(FileManager.default.fileExists(atPath: recovered.audio.path), "retention preserves failed audio")
        try store.retry(id: recovered.id)
        try store.retry(id: recovered.id)
        let retried = try unwrap(store.claim(), "retry returns the existing recording")
        try require(retried.id == durableVoice, "retry preserves entry identity")
        try store.update(id: durableVoice, text: "My edited transcript")
        try store.complete(retried, text: "aaj ka din badiya tha then I finished the backend")
        try store.complete(retried, text: "duplicate completion")
        try store.retry(id: durableVoice)
        try require(try store.claim() == nil, "retry after completion leaves entry finished")
        let voice = try unwrap(store.list(query: "badiya backend", offset: 0, limit: 10).first, "voice original is indexed")
        try require(voice.text == "My edited transcript" && voice.original.hasPrefix("aaj ka din"),
                    "first transcript preserves the user's concurrent edit and original")
        try require(try store.list(query: "duplicate", offset: 0, limit: 10).isEmpty, "late duplicate completion is ignored")
        try store.saveText(id: durableText, text: "attempted duplicate")
        try store.saveAudio(id: durableVoice, staged: retried.audio, transcribe: true)
        try require(try store.list(query: "", offset: 0, limit: 10).count == 2, "repeated saves do not create entries")
        try store.update(id: durableText, text: "Changing the subject to astronomy")
        try store.update(id: durableText, text: "An evening among constellations")
        try require(try store.list(query: "astronomy", offset: 0, limit: 10).isEmpty, "superseded edit leaves the index")
        try require(try store.list(query: "constell", offset: 0, limit: 10).map(\.id) == [durableText],
                    "changed text is indexed incrementally with prefix search")
        try require(try store.list(query: "library", offset: 0, limit: 10).map(\.id) == [durableText],
                    "typed original remains available and searchable")
        let binaryText = "text\u{0000}with café"
        let binaryID = UUID()
        try store.saveText(id: binaryID, text: binaryText)
        try require(try store.list(query: "", offset: 0, limit: 1).first?.text == binaryText, "text survives embedded null")
        try store.delete(id: binaryID)

        try store.pruneAudio(olderThan: .distantPast)
        try require(FileManager.default.fileExists(atPath: retried.audio.path), "retention respects requested age")
        try store.pruneAudio(olderThan: Date())
        try require(!FileManager.default.fileExists(atPath: retried.audio.path), "immediate retention removes finished audio")
        let retained = try unwrap(store.list(query: "edited transcript", offset: 0, limit: 10).first, "retained transcript")
        try require(retained.id == durableVoice && retained.status == "done" && !retained.hasAudio,
                    "audio expiry preserves transcript, search and entry identity")

        let noAnalysis = UUID()
        let firstPending = UUID()
        let secondPending = UUID()
        try store.saveAudio(id: noAnalysis, staged: makeRecording(root, noAnalysis), transcribe: false)
        try require(try store.claim() == nil, "save without analysis creates no job")
        try store.saveAudio(id: firstPending, staged: makeRecording(root, firstPending), transcribe: true)
        try store.saveAudio(id: secondPending, staged: makeRecording(root, secondPending), transcribe: true)
        let first = try unwrap(store.claim(), "queue claims oldest pending")
        try require(first.id == firstPending, "queue works oldest first")
        try require(try store.claim() == nil, "active job blocks subsequent pending job")
        try store.delete(id: firstPending)
        try require(!FileManager.default.fileExists(atPath: first.audio.path), "entry deletion removes the recording")
        try store.complete(first, text: "deleted entry")
        let second = try unwrap(store.claim(), "queue can resume after deletion")
        try require(second.id == secondPending, "next pending recording is still available")
        try store.release(second)
        let resumed = try unwrap(store.claim(), "released lease can be resumed")
        try require(resumed.id == second.id && resumed.token != second.token, "resumed lease receives fresh token")
        try store.fail(second)
        try require(try store.claim() == nil, "a stale failure leaves resumed work active")
        try store.release(resumed)
        try store.retry(id: noAnalysis)
        let manual = try unwrap(store.claim(), "save without analysis can be transcribed by request")
        try require(manual.id == noAnalysis, "manual transcription keeps the existing entry")
        try store.clearAudio()
        try store.complete(second, text: "late canceled transcript")
        try require(try store.list(query: "", offset: 0, limit: 10).allSatisfy { !$0.hasAudio },
                    "clear all leaves entries without audio")
        let fileCount = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Audio").path).count
        try require(fileCount == 0, "all committed recording files removed")
        try require(try store.list(query: "canceled", offset: 0, limit: 10).isEmpty, "clear invalidates active job")
        try store.delete(id: durableVoice)
        try require(try store.list(query: "badiya", offset: 0, limit: 10).isEmpty, "deletion updates FTS")

        try checkReviewAndExpiry(store, root: root)

        // Timeline order differs from insertion order. Include exact timestamp ties.
        try store.transaction {
            try store.execute("""
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 800)
                INSERT INTO entries (id, created, text, original, kind, status)
                SELECT printf('44444444-0000-4000-8000-%012d', i), 2300000000 - i/3,
                       'fennel', CASE WHEN i=780 THEN 'rare fennel' ELSE 'fennel' END, 'text','none' FROM n
                """)
        }
        let ordered = try store.list(query: "", offset: 0, limit: 800)
        for offset in [0, 150, 471, 480, 699, 786] {
            let matches = try store.list(query: "fenn", offset: offset, limit: 41)
            try require(matches.map(\.id) == ordered.dropFirst(offset).prefix(41).map(\.id), "match full chronological page")
        }
        try require(try store.list(query: "rare fennel", offset: 0, limit: 41).count == 1, "older original outside recent window")
        let reap = UUID().uuidString + ".wav"
        let fakeOrphan = root.appendingPathComponent("Audio").appendingPathComponent(reap)
        try Data("interrupted handoff".utf8).write(to: fakeOrphan)
        _ = try JournalStore(root: root)
        try require(!FileManager.default.fileExists(atPath: fakeOrphan.path), "reopen reaps unreferenced recording names")

        print("PASS: abrupt-process durable save, FTS, pagination, interrupted jobs, retry, edit preservation, retention, clear, deletion and file reconciliation")
    }

    private static func checkReviewAndExpiry(_ store: JournalStore, root: URL) throws {
        let cutoff = Date(timeIntervalSince1970: 1_800_000_000 - 30 * 86_400)
        let travelID = UUID()
        let zone = try unwrap(TimeZone(identifier: "Pacific/Auckland"), "fixture zone")
        try store.saveAudio(id: travelID, staged: makeRecording(root, travelID), transcribe: false, recordedAt: cutoff, zone: zone)
        let recorded = try unwrap(store.entry(id: travelID), "recorded entry")
        try require(recorded.created == cutoff && recorded.reviewCalendar.timeZone == zone, "capture date and time zone survive save")
        for transcribe in [true, false] {
            for seconds in [-1, 0, 1] {
                let id = UUID()
                try store.saveAudio(id: id, staged: makeRecording(root, id), transcribe: transcribe)
                if transcribe {
                    let job = try unwrap(store.claim(), "dated recording claimed")
                    try store.complete(job, text: "I felt relieved. I felt scattered.")
                }
                try store.run("UPDATE entries SET created=? WHERE id=?", [.date(cutoff.addingTimeInterval(Double(seconds))), .uuid(id)])
                try store.pruneAudio(olderThan: cutoff, includeAudioOnly: true)
                let entry = try unwrap(store.entry(id: id), "retention preserves entry")
                try require(entry.hasAudio == (seconds > 0), "expiry at 30 days using dated fixtures")
                if transcribe {
                    try require(entry.original == entry.text && entry.text.contains("relieved"), "expiry preserves words")
                }
            }
        }
        let id = UUID()
        try store.saveText(id: id, text: "I felt relieved. I felt scattered.")
        var entry = try unwrap(store.entry(id: id), "written review fixture")
        let first = try store.saveGeneratedReview(entry: entry, result: ReviewAnalysis.generate(text: entry.text, created: entry.created, calendar: .current))
        let dismissed = try unwrap(first.feelings.first { $0.label == "relieved" }, "relieved suggestion")
        let confirmed = try unwrap(first.feelings.first { $0.label == "scattered" }, "scattered suggestion")
        _ = try store.updateFeeling(entryID: id, id: dismissed.id, label: dismissed.label, state: "dismissed")
        _ = try store.updateFeeling(entryID: id, id: confirmed.id, label: "Overloaded", state: "confirmed")
        try store.update(id: id, text: entry.text + " I sent the message.")
        entry = try unwrap(store.entry(id: id), "edited review fixture")
        let output = ReviewAnalysis.generate(text: entry.text, created: entry.created, calendar: .current)
        _ = try store.saveGeneratedReview(entry: entry, result: output)
        let reopened = try JournalStore(root: root)
        let saved = try reopened.loadReview(id: id)
        try require(saved.feelings.contains { $0.id == dismissed.id && $0.state == "dismissed" }, "dismissal survives regeneration and reopen")
        try require(try reopened.feelingHistory().map(\.label) == ["Overloaded"], "only confirmed vocabulary enters history")
        _ = try reopened.setReviewExcluded(id: id, excluded: true)
        try require(try reopened.feelingHistory().isEmpty, "excluded entry omitted from history")
        do {
            _ = try reopened.saveGeneratedReview(entry: entry, result: output)
            throw Failure("excluded generation was accepted")
        } catch ReviewError.excluded {}
        _ = try reopened.setReviewExcluded(id: id, excluded: false)
        try require(try reopened.feelingHistory().map(\.label) == ["Overloaded"], "including restores confirmed Moodlets")
        try reopened.delete(id: id)
        try require(try reopened.feelingHistory().isEmpty, "delete cascades to feelings")
    }

    private static func saveAndExit(root: URL) throws {
        let store = try JournalStore(root: root)
        try store.saveText(id: durableText, text: "A quiet café near the library.")
        let staged = try makeRecording(root, durableVoice)
        try store.saveAudio(id: durableVoice, staged: staged, transcribe: true)
        try require(!FileManager.default.fileExists(atPath: staged.path), "staging path removed after durable commit")
        withExtendedLifetime(store) { _exit(0) }
    }

    private static func makeRecording(_ root: URL, _ id: UUID) throws -> URL {
        let stage = root.appendingPathComponent("Staging").appendingPathComponent(id.uuidString + ".wav")
        try Data("fixture audio bytes".utf8).write(to: stage)
        return stage
    }

    private static let fixtures = [
        "Evening reflections by the library and a quick draft for the backend project",
        "Aaj ka din badiya tha, then I finished the backend and sent notes to Priya",
        "Quiet café with cedar trees outside, a sketchbook and a glass of water",
        "Final backend review, checked the calendar and took a walk by the river",
        "Remember to pick up groceries and finish reading the research notes",
        "A short conversation after the photography class about a new lens",
        "A deadline for the research draft, with time set aside for a regular break",
        "Called Arjun and worked on the astronomy notes at the kitchen table"
    ]
    private static let paragraph = """
    I took a few minutes to capture what happened and what I want to pick up next time. Today I had     enough energy for the main work, then went back to a note from earlier in the week. Some parts     went more smoothly than I expected. I wrote down the part that still feels open so I can return     to it after a full night's sleep. There is a detail I want to keep because it may explain a     change over the next month. This is a fictional entry for measuring the history and search database.
    """

    private static func bench(parent: String?) throws {
        let root = try temporaryDirectory(parent: parent)
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try JournalStore(root: root)
        let count = 50_000
        let seedTime = try elapsed {
            try seed(count: count, root: root)
        }
        let queryMix = ["backend", "cafe cedar", "aaj badiya", "astron", "fictional entry",
                        "river draft", "journalcase043217", "zzmissing"]
        let lengths = fixtures.map { "\($0). \(paragraph) journalcase000000".utf8.count }
        print("Entries: \(count); text bytes: \(lengths.min()!)–\(lengths.max()!) per version; original and editable copies equal")
        print("Seed: \(format(seedTime)) ms; search: \(queryMix.joined(separator: " | "))")
        let file = root.appendingPathComponent("Journal.sqlite3")
        let bytes = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber
        print("SQLite file: \(bytes?.intValue ?? 0) bytes")

        var freshTimeline: [Double] = []
        var freshSearch: [Double] = []
        var warmSearch: [Double] = []
        var warmTimeline: [Double] = []
        for run in 0..<12 {
            let start = DispatchTime.now().uptimeNanoseconds
            let store = try JournalStore(root: root)
            let latest = try store.list(query: "", offset: 0, limit: 50)
            freshTimeline.append(milliseconds(since: start))
            try require(latest.count == 50 && latest.first?.text.contains("journalcase049999") == true,
                        "first timeline page reads recent data")
            let freshQuery = queryMix[run % queryMix.count]
            freshSearch.append(try elapsed { _ = try store.list(query: freshQuery, offset: 0, limit: 50) })
            for _ in 0..<10 {
                for query in queryMix {
                    warmSearch.append(try elapsed {
                        _ = try store.list(query: query, offset: 0, limit: 50)
                    })
                }
                warmTimeline.append(try elapsed {
                    _ = try store.list(query: "", offset: 50, limit: 50)
                })
            }
        }
        printStats("Open plus first timeline page, fresh SQLite connection, OS cache available", freshTimeline)
        printStats("First search, fresh SQLite connection", freshSearch)
        printStats("Search, warm connection", warmSearch)
        printStats("Second timeline page, warm connection", warmTimeline)
    }

    private static func populate(at path: String) throws {
        let root = URL(fileURLWithPath: path, isDirectory: true)
        let files = FileManager.default
        if !files.fileExists(atPath: root.path) {
            try files.createDirectory(at: root, withIntermediateDirectories: false)
        }
        let values = try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try require(values.isDirectory == true && values.isSymbolicLink != true, "QA root must be a real directory")
        let apfsMetadata: Set<String> = [
            ".fseventsd", ".metadata_never_index", ".Spotlight-V100", ".TemporaryItems", ".Trashes", ".vol"
        ]
        let listed = try files.contentsOfDirectory(atPath: root.path)
        try require(listed.allSatisfy(apfsMetadata.contains), "QA directory must be empty of journal or staging files")
        let database = root.appendingPathComponent("Journal.sqlite3")
        let fd = open(database.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        try require(fd >= 0, "fixture needs a new SQLite file")
        close(fd)
        _ = try JournalStore(root: root)
        try seed(count: 50_000, root: root)
        let store = try JournalStore(root: root)
        let newest = try store.list(query: "", offset: 0, limit: 1).first
        try require(newest?.text.contains("journalcase049999") == true, "fixture timeline contains the last seeded entry")
        print("Populated 50,000 fictional entries in \(root.path)")
    }

    private static func seed(count: Int, root: URL) throws {
        var db: OpaquePointer?
        try sqlite(sqlite3_open(root.appendingPathComponent("Journal.sqlite3").path, &db))
        defer { sqlite3_close(db) }
        try sqlite(sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil))
        var stmt: OpaquePointer?
        try sqlite(sqlite3_prepare_v2(db, """
            INSERT INTO entries (id, created, text, original, kind, status)
            VALUES (?, ?, ?, ?, 'text', 'none')
            """, -1, &stmt, nil))
        defer { sqlite3_finalize(stmt) }
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for index in 0..<count {
            let marker = String(format: "journalcase%06d", index)
            let entry = "\(fixtures[index % fixtures.count]). \(paragraph) \(marker)"
            try sqlite(sqlite3_bind_text(stmt, 1, UUID().uuidString, -1, copy))
            try sqlite(sqlite3_bind_double(stmt, 2, 1_700_000_000 + Double(index) * 60))
            try sqlite(sqlite3_bind_text(stmt, 3, entry, -1, copy))
            try sqlite(sqlite3_bind_text(stmt, 4, entry, -1, copy))
            let status = sqlite3_step(stmt)
            try require(status == SQLITE_DONE, "fixture inserts through production FTS triggers")
            try sqlite(sqlite3_reset(stmt))
        }
        try sqlite(sqlite3_exec(db, "COMMIT", nil, nil, nil))
    }

    private static func elapsed(_ operation: () throws -> Void) rethrows -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        try operation()
        return milliseconds(since: start)
    }

    private static func milliseconds(since start: UInt64) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }

    private static func printStats(_ label: String, _ samples: [Double]) {
        let sorted = samples.sorted()
        let median = sorted[Int(ceil(Double(sorted.count) * 0.5)) - 1]
        let p95 = sorted[Int(ceil(Double(sorted.count) * 0.95)) - 1]
        print("\(label): n=\(sorted.count), p50 \(format(median)) ms, p95 \(format(p95)) ms, max \(format(sorted.last!)) ms")
    }

    private static func format(_ ms: Double) -> String { String(format: "%.2f", ms) }

    private static func temporaryDirectory(parent: String?) throws -> URL {
        let base = parent.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory
        let root = base.appendingPathComponent("HushmindStorage-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private static func sqlite(_ code: Int32) throws {
        try require(code == SQLITE_OK, "SQLite status \(code)")
    }

    private static func unwrap<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw Failure(message) }
        return value
    }

    private static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw Failure(message) }
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
