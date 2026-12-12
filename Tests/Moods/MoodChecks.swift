import Darwin
import Foundation

@main
struct MoodChecks {
    static func main() {
        do {
            try run()
        } catch {
            FileHandle.standardError.write(Data("Mood check failed: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "populate" {
            try check(arguments.count == 2, "usage: run.sh populate <new or empty QA directory>")
            let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
            try populate(at: root)
            return
        }
        try check(arguments.count <= 2, "usage: run.sh [check|benchmark] [scratch parent]")
        let parent = arguments.dropFirst().first.map { URL(fileURLWithPath: $0, isDirectory: true) }
        let root = (parent ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("HushmindMoods-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try JournalStore(root: root)
        switch arguments.first {
        case nil, "check":
            try manualAndReview(store: store, root: root)
            try calendarAndStats(store: store)
            print("PASS: mood CRUD, links, review lifecycle, half-open intervals, pagination, leap day, timezone, DST, and statistics")
        case "benchmark":
            try benchmark(store: store)
        default:
            throw Failure("usage: run.sh [check|benchmark] [scratch parent]")
        }
    }

    private static func manualAndReview(store: JournalStore, root: URL) throws {
        let calendar = calendar("Asia/Kolkata")
        let start = date(2024, 2, 29, calendar: calendar)
        let end = date(2024, 3, 1, calendar: calendar)
        let interval = DateInterval(start: start, end: end)
        let entryID = UUID()
        try store.saveText(id: entryID, text: "I felt relieved. I felt scattered.")
        try store.run("UPDATE entries SET created = ? WHERE id = ?", [.date(start), .uuid(entryID)])
        guard let entry = try store.entry(id: entryID) else { throw Failure("source entry missing") }
        let generated = ReviewAnalysis.generate(text: entry.text, created: entry.created, calendar: calendar)
        let review = try store.saveGeneratedReview(entry: entry, result: generated)
        guard let relief = review.feelings.first(where: { $0.label == "relieved" }),
              let scattered = review.feelings.first(where: { $0.label == "scattered" }),
              let derivedID = UUID(uuidString: relief.id) else { throw Failure("review fixtures missing") }

        func page(label: String? = nil) throws -> [MoodRecord] {
            try store.moodRecords(in: interval, label: label, offset: 0, limit: 20)
        }

        try check(try page().isEmpty, "suggestions never become observations by themselves")
        _ = try store.updateFeeling(entryID: entryID, id: relief.id, label: "Élan", state: "confirmed")
        _ = try store.updateFeeling(entryID: entryID, id: scattered.id, label: scattered.label, state: "dismissed")
        var manual = MoodRecord(date: start.addingTimeInterval(3_600),
                                labels: [" elated ", "", "ÉLAN", "Élan", "relieved"],
                                intensity: 5, note: "Fictional mood from a sketching class.", entryID: entryID)
        try store.saveMood(manual)
        var list = try page()
        try check(list.map(\.id) == [manual.id, derivedID], "one manual row and one confirmed feeling, newest first")
        try check(list[0].labels == ["elated", "ÉLAN", "relieved"], "manual labels trim, deduplicate, and retain order")
        try check(list[0].intensity == 5 && list[0].note == manual.note && list[0].entryID == entryID && list[0].isManual,
                  "manual details and linked source round trip")
        try check(list[1].note == relief.quote && list[1].intensity == nil && list[1].entryID == entryID && !list[1].isManual,
                  "confirmed observation retains its UUID, source, and quote")
        try check(try page(label: " e\u{301}lan ").map(\.id) == [manual.id, derivedID],
                  "filter handles Unicode canonical equivalence and case")
        try check(try store.moodRecords(in: interval, label: "éLAN", offset: 1, limit: 1).map(\.id) == [derivedID],
                  "label pagination merges manual and confirmed rows")
        let snapshot = try store.moodSnapshot(MoodRequest(selectedDay: start, period: interval, calendar: calendar, today: end))
        try check(snapshot.month[start]?.observations == 2 && snapshot.month[start]?.entries == 1,
                  "month counts observations separately from journal entries")
        try check(snapshot.stats.count == 2 && snapshot.stats.days == 1 &&
                  snapshot.stats.frequencies.first?.count == 2 && snapshot.stats.frequencies.first?.days == 1,
                  "a multi-label check-in is one observation and shared labels count on one day")
        try check(snapshot.today.observations == 0, "today uses its own day, which can be outside the selected month")
        try check(snapshot.selected.map(\.id) == list.map(\.id) && snapshot.entries.map(\.id) == [entryID],
                  "selected day includes manual and confirmed observations and its corresponding entry")

        var invalid = manual
        invalid.intensity = 6
        do {
            try store.saveMood(invalid)
            throw Failure("intensity outside 1–5 was accepted")
        } catch MoodStoreError.invalidRecord {}
        invalid = manual
        invalid.labels = ["\n "]
        do {
            try store.saveMood(invalid)
            throw Failure("blank labels were accepted")
        } catch MoodStoreError.invalidRecord {}
        invalid = list[1]
        do {
            try store.saveMood(invalid)
            throw Failure("confirmed mood was saved as manual")
        } catch MoodStoreError.invalidRecord {}
        invalid = manual
        invalid.entryID = UUID()
        do {
            try store.saveMood(invalid)
            throw Failure("missing source was saved")
        } catch JournalStoreError.entryUnavailable {}
        try check(try page() == list, "failed saves leave all mood details and labels intact")

        let reopen = try JournalStore(root: root)
        try check(try reopen.moodRecords(in: interval, label: nil, offset: 0, limit: 20) == list,
                  "both sources persist after reopening")
        _ = try reopen.setReviewExcluded(id: entryID, excluded: true)
        try check(try page().map(\.id) == [manual.id], "excluding a review hides its confirmed feeling and keeps linked manual")
        _ = try reopen.setReviewExcluded(id: entryID, excluded: false)
        try check(try page().map(\.id) == [manual.id, derivedID], "reinclusion restores the same confirmed UUID")
        _ = try reopen.updateFeeling(entryID: entryID, id: relief.id, label: "hopeful", state: "confirmed")
        try check(try page(label: "Hopeful").map(\.id) == [derivedID], "correction is immediately matched by its new label")
        try check(try page(label: "Élan").map(\.id) == [manual.id], "correction leaves no stale derived label index")
        _ = try reopen.updateFeeling(entryID: entryID, id: relief.id, label: "hopeful", state: "dismissed")
        try check(try page().map(\.id) == [manual.id], "dismissal removes the previously confirmed mood")
        _ = try reopen.updateFeeling(entryID: entryID, id: relief.id, label: "hopeful", state: "confirmed")
        try reopen.run("UPDATE entries SET created = ? WHERE id = ?", [.date(end), .uuid(entryID)])
        try check(try page().map(\.id) == [manual.id], "edited source date updates derived date and excludes the end boundary")
        try check(try store.moodEntries(in: interval, offset: 0, limit: 10).isEmpty, "entry pages also exclude the end boundary")
        try reopen.run("UPDATE entries SET created = ? WHERE id = ?", [.date(start), .uuid(entryID)])
        try reopen.delete(id: entryID)
        list = try page()
        try check(list.map(\.id) == [manual.id] && list[0].entryID == nil,
                  "deletion removes confirmed mood and clears only the manual link")
        manual.entryID = nil
        manual.intensity = nil
        manual.labels = ["peaceful"]
        manual.note = ""
        manual.date = start
        try store.saveMood(manual)
        try check(try page() == [manual], "edit and move update the same UUID and remove optional fields")
        try check(try page(label: "relieved").isEmpty && page(label: "peaceful") == [manual],
                  "editing replaces old label index keys")
        try store.deleteMood(id: manual.id)
        try store.deleteMood(id: manual.id)
        try check(try page().isEmpty, "manual deletion is durable and idempotent")
    }

    private static func calendarAndStats(store: JournalStore) throws {
        let calendar = calendar("America/New_York")
        let start = date(2024, 3, 10, calendar: calendar)
        let next = date(2024, 3, 11, calendar: calendar)
        try check(next.timeIntervalSince(start) == 23 * 3_600, "daylight saving fixture is 23 hours")
        let now = date(2024, 3, 10, 14, calendar: calendar)
        var request = MoodRequest(selectedDay: start, period: DateInterval(start: start, end: next),
                                  calendar: calendar, today: start)
        func log(_ insights: Bool, at instant: Date, in zone: Calendar) -> Date {
            request.loggingDate(inInsights: insights, now: instant, local: zone)
        }
        request.selectedDay = date(2024, 3, 9, calendar: calendar)
        try check(log(false, at: now, in: calendar) == date(2024, 3, 9, 14, calendar: calendar), "intentional backdate")
        try check(log(true, at: now, in: calendar) == now, "Insights always logs now")
        try check(log(false, at: next, in: calendar) == next, "midnight before refresh")
        try check(log(false, at: now, in: Self.calendar("UTC")) == now, "zone change before refresh")
        request.selectedDay = next
        try check(log(false, at: now, in: calendar) == now, "future day defaults to now")
        do {
            try store.saveMood(MoodRecord(date: Date().addingTimeInterval(3600), labels: ["Future"]))
            throw Failure("future save succeeded")
        } catch MoodStoreError.invalidRecord {}
        let stamps = [
            date(2024, 3, 9, 23, calendar: calendar),
            start,
            date(2024, 3, 10, 6, calendar: calendar),
            date(2024, 3, 10, 12, calendar: calendar),
            date(2024, 3, 10, 20, calendar: calendar),
            next
        ]
        for timestamp in stamps {
            try store.saveMood(MoodRecord(date: timestamp, labels: ["Calm", "other"]))
        }
        let day = DateInterval(start: start, end: next)
        let dailyRequest = MoodRequest(selectedDay: start, period: day, calendar: calendar, today: start)
        let snapshot = try store.moodSnapshot(dailyRequest)
        try check(snapshot.stats.count == 4 && snapshot.stats.days == 1 &&
                  snapshot.stats.previousCount == 1 && snapshot.stats.previousDays == 1,
                  "period comparison uses the preceding local day")
        try check(snapshot.stats.timeOfDay == [1, 1, 1, 1], "time bands use local clock time across DST")
        try check(snapshot.today.observations == 4 && snapshot.month[next]?.observations == 1,
                  "local days respect midnight and keep exact end in next date")
        let utc = Self.calendar("UTC")
        let utcSnapshot = try store.moodSnapshot(MoodRequest(selectedDay: start, period: day, calendar: utc, today: start))
        try check(utcSnapshot.today.observations == 4 &&
                  utcSnapshot.month[utc.startOfDay(for: next)]?.observations == 2 &&
                  utcSnapshot.stats.timeOfDay == [2, 1, 1, 0],
                  "reopening the same timestamps in another timezone changes grouping and local hour bands")

        var extraIDs: [UUID] = []
        for _ in 0..<12 {
            let entryID = UUID()
            extraIDs.append(entryID)
            try store.saveText(id: entryID, text: "Fictional daylight saving entry")
            try store.run("UPDATE entries SET created = ? WHERE id = ?", [.date(start), .uuid(entryID)])
            try store.saveMood(MoodRecord(date: start, labels: ["Calm"], entryID: entryID))
        }
        let dense = try store.moodSnapshot(dailyRequest)
        try check(dense.entries.count == 10 && dense.selected.count == 10 && dense.recent.count == 8,
                  "snapshot pages cap selected and recent details while allowing aggregate counts")
        try check(dense.today.entries == 12 && dense.today.observations == 16 && dense.stats.count == 16,
                  "aggregate counts include records outside the detail pages")
        try check(try store.moodEntries(in: day, offset: 10, limit: 10).map(\.id) == Array(extraIDs.prefix(2).reversed()),
                  "entry pagination keeps deterministic row order for equal timestamps")
        let first = try store.moodRecords(in: day, label: nil, offset: 0, limit: 10)
        let second = try store.moodRecords(in: day, label: nil, offset: 10, limit: 10)
        try check(Set((first + second).map(\.id)).count == 16, "mood pagination is complete without repeated ties")

        let year = DateInterval(start: date(2024, 1, 1, calendar: calendar), end: date(2025, 1, 1, calendar: calendar))
        let annual = try store.moodSnapshot(MoodRequest(selectedDay: start, period: year, calendar: calendar, today: start)).stats
        try check((1...14).contains(annual.buckets.count) && annual.buckets.first?.interval.start == year.start &&
                  annual.buckets.last?.interval.end == year.end && annual.buckets.reduce(0, { $0 + $1.count }) == 18 &&
                  annual.buckets.reduce(0, { $0 + $1.days }) == 3 && annual.buckets.contains(where: { $0.count == 0 }),
                  "sparse multi-month buckets cover the period, count only observed days, and represent empty intervals")

        let saoPaulo = Self.calendar("America/Sao_Paulo")
        let skippedMidnight = date(2018, 11, 4, 1, calendar: saoPaulo)
        let nextMidnight = date(2018, 11, 5, calendar: saoPaulo)
        try store.saveMood(MoodRecord(date: date(2018, 11, 3, calendar: saoPaulo), labels: ["Content"]))
        try store.saveMood(MoodRecord(date: nextMidnight, labels: ["Content"]))
        let twoDays = DateInterval(start: skippedMidnight, end: date(2018, 11, 6, calendar: saoPaulo))
        let midnightRequest = MoodRequest(selectedDay: nextMidnight, period: twoDays, calendar: saoPaulo,
                                          today: nextMidnight)
        let midnightStats = try store.moodSnapshot(midnightRequest).stats
        try check(midnightStats.count == 1 && midnightStats.previousCount == 1 &&
                  midnightStats.buckets.map(\.count) == [0, 1] && midnightStats.buckets[1].interval.start == nextMidnight,
                  "buckets use true day boundaries when a timezone skips midnight")
        for age in [31, 91, 400] {
            let old = calendar.date(byAdding: .day, value: -age, to: start)!
            try store.saveMood(MoodRecord(date: old, labels: ["Archive"]))
        }
        let pages = try stride(from: 0, to: 25, by: 5).flatMap {
            try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: $0, limit: 5)
        }
        try check(pages.count == 23 && Set(pages.map(\.id)).count == 23 &&
                  pages.map(\.date) == pages.map(\.date).sorted(by: >), "all history, newest first across years")
        try check(try store.moodSnapshot(midnightRequest).recent.map(\.id) == Array(pages.prefix(8)).map(\.id),
                  "recent ignores a historical Insights range")
        var shortRequest = midnightRequest
        shortRequest.period = DateInterval(start: skippedMidnight, end: nextMidnight)
        try check(try store.moodSnapshot(shortRequest).stats.previousCount == 1,
                  "previous period includes the complete preceding calendar day when midnight is skipped")
    }

    private static func benchmark(store: JournalStore) throws {
        try seed(store: store)
        let calendar = calendar("America/New_York")
        let current = date(2025, 11, 15, 12, calendar: calendar)
        let archive = DateInterval(start: date(2018, 1, 1, calendar: calendar),
                                   end: date(2026, 1, 1, calendar: calendar))
        var monthTimes: [Double] = []
        var archiveTimes: [Double] = []
        var allTimes: [Double] = []
        var filteredTimes: [Double] = []
        for sample in 0..<100 {
            let selected = calendar.date(byAdding: .month, value: -(sample % 95), to: current)!
            let month = calendar.dateInterval(of: .month, for: selected)!
            let request = MoodRequest(selectedDay: selected, period: month, calendar: calendar, today: current)
            monthTimes.append(try elapsed {
                let snapshot = try store.moodSnapshot(request)
                try check(snapshot.stats.count > 0 && snapshot.month.count >= 27, "fixture has a populated month")
            })
            if sample < 25 {
                archiveTimes.append(try elapsed {
                    var request = request
                    request.period = archive
                    let snapshot = try store.moodSnapshot(request)
                    try check(snapshot.stats.count > 8_000, "archive covers most observations")
                })
            }
            allTimes.append(try elapsed {
                let page = try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: sample * 80, limit: 20)
                try check(page.count == 20, "deep history pages")
            })
            filteredTimes.append(try elapsed {
                let results = try store.moodRecords(in: archive, label: sample.isMultiple(of: 2) ? "proud" : "unrecorded",
                                                    offset: 35, limit: 20)
                try check(results.count == (sample.isMultiple(of: 2) ? 20 : 0), "indexed archive label pages")
            })
        }
        print("Fictional seed: 50,000 entries, 6,250 manual observations, 1,863 visible confirmed observations over nearly eight years")
        printStats("All history pages through offset 7920", allTimes)
        printStats("Month snapshot", monthTimes)
        printStats("Eight-year snapshot", archiveTimes)
        printStats("Eight-year filtered page (present and missing labels)", filteredTimes)
    }

    private static func populate(at root: URL) throws {
        let files = FileManager.default
        if !files.fileExists(atPath: root.path) {
            try files.createDirectory(at: root, withIntermediateDirectories: false)
        }
        let values = try root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try check(values.isDirectory == true && values.isSymbolicLink != true, "QA root must be a real directory")
        let allowed: Set<String> = [".fseventsd", ".metadata_never_index", ".Spotlight-V100", ".Trashes", ".vol"]
        try check(try files.contentsOfDirectory(atPath: root.path).allSatisfy(allowed.contains),
                  "QA directory must be empty of journal and staging files")
        let file = root.appendingPathComponent("Journal.sqlite3")
        let fd = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        try check(fd >= 0, "fictional fixture needs a new SQLite file")
        close(fd)
        try seed(store: JournalStore(root: root))
        print("Populated 50,000 fictional entries and 8,113 visible mood observations in \(root.path)")
    }

    private static func seed(store: JournalStore) throws {
        try store.transaction {
            try store.execute("""
                WITH RECURSIVE fixture(i) AS (VALUES(0) UNION ALL SELECT i + 1 FROM fixture WHERE i < 49999)
                INSERT INTO entries (id, created, text, original, kind, status)
                SELECT printf('A1000000-0000-0000-0000-%012d', i), 1514764800 + i * 5020,
                    'Fictional journal entry after class and a walk by the river.',
                    'Fictional journal entry after class and a walk by the river.', 'text', 'none'
                FROM fixture;
                INSERT INTO entry_reviews (entry_id, excluded)
                SELECT id, rowid % 7 = 0 FROM entries WHERE rowid % 23 = 0;
                WITH fixture AS (
                    SELECT e.rowid AS i, e.id AS entry_id FROM entries AS e JOIN entry_reviews AS r ON r.entry_id = e.id
                )
                INSERT INTO review_feelings (id, entry_id, suggestion, label, quote, state)
                SELECT printf('A2000000-0000-0000-0000-%012d', i), entry_id, 'first',
                    CASE i % 3 WHEN 0 THEN 'calm' WHEN 1 THEN 'uneasy' ELSE 'proud' END,
                    'I wrote a fictional note about this feeling.', 'confirmed' FROM fixture;
                INSERT INTO mood_logs (id, created, labels, intensity, note)
                SELECT printf('A3000000-0000-0000-0000-%012d', rowid), created + 60,
                    CASE rowid % 5 WHEN 0 THEN '["calm","proud"]' ELSE '["calm"]' END,
                    1 + rowid % 5, 'Fictional check-in after practice.' FROM entries WHERE rowid % 8 = 0;
                INSERT INTO mood_log_labels (mood_id, label_key, created)
                SELECT m.id, j.value, m.created FROM mood_logs AS m, json_each(m.labels) AS j;
                """)
        }
    }

    private static func elapsed(_ work: () throws -> Void) rethrows -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        try work()
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }

    private static func printStats(_ title: String, _ samples: [Double]) {
        let sorted = samples.sorted()
        let median = sorted[Int(ceil(Double(sorted.count) * 0.5)) - 1]
        let p95 = sorted[Int(ceil(Double(sorted.count) * 0.95)) - 1]
        print(String(format: "%@: n=%d, p50 %.2f ms, p95 %.2f ms, max %.2f ms",
                     title, samples.count, median, p95, sorted.last!))
    }

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private static func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw Failure(message) }
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
