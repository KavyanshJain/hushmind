import Foundation
import SQLite3

enum MoodStoreError: LocalizedError {
    case invalidRecord

    var errorDescription: String? {
        "Choose at least one mood and an intensity from 1 to 5, if you want to include one."
    }
}

private func moodLabelKey(_ label: String) -> String {
    label.trimmingCharacters(in: .whitespacesAndNewlines)
        .folding(options: .caseInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        .precomposedStringWithCanonicalMapping
}

extension JournalStore {
    func registerMoodSQLFunctions() throws {
        let status = sqlite3_create_function_v2(
            db, "mood_label_key", 1, SQLITE_UTF8 | SQLITE_DETERMINISTIC | SQLITE_INNOCUOUS,
            nil, { context, _, arguments in
                guard let value = arguments?[0], let bytes = sqlite3_value_text(value) else {
                    sqlite3_result_null(context)
                    return
                }
                let count = Int(sqlite3_value_bytes(value))
                let label = String(decoding: UnsafeBufferPointer(start: bytes, count: count), as: UTF8.self)
                let key = moodLabelKey(label)
                let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                key.withCString {
                    sqlite3_result_text64(context, $0, UInt64(key.utf8.count), copy, UInt8(SQLITE_UTF8))
                }
            }, nil, nil, nil
        )
        guard status == SQLITE_OK else { throw JournalStoreError.database(status) }
    }

    func migrateMoods() throws {
        try transaction {
            // Keep both timelines indexed by date and label. The confirmed timeline stores
            // only the lookup keys; the review remains the source of its label and quote.
            try execute("""
                CREATE TABLE mood_logs (
                    id TEXT PRIMARY KEY NOT NULL,
                    created REAL NOT NULL,
                    labels TEXT NOT NULL,
                    intensity INTEGER CHECK (intensity BETWEEN 1 AND 5),
                    note TEXT NOT NULL,
                    entry_id TEXT REFERENCES entries(id) ON DELETE SET NULL
                ) WITHOUT ROWID;
                CREATE INDEX mood_logs_timeline ON mood_logs(created DESC, id DESC);
                CREATE INDEX mood_logs_source ON mood_logs(entry_id) WHERE entry_id IS NOT NULL;
                CREATE TABLE mood_log_labels (
                    mood_id TEXT NOT NULL REFERENCES mood_logs(id) ON DELETE CASCADE,
                    label_key TEXT NOT NULL,
                    created REAL NOT NULL,
                    PRIMARY KEY (mood_id, label_key)
                ) WITHOUT ROWID;
                CREATE INDEX mood_log_labels_timeline ON mood_log_labels(label_key, created DESC, mood_id DESC);

                CREATE TABLE confirmed_mood_timeline (
                    id TEXT PRIMARY KEY NOT NULL REFERENCES review_feelings(id) ON DELETE CASCADE,
                    entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                    created REAL NOT NULL,
                    label_key TEXT NOT NULL
                ) WITHOUT ROWID;
                CREATE INDEX confirmed_mood_dates ON confirmed_mood_timeline(created DESC, id DESC);
                CREATE INDEX confirmed_mood_labels ON confirmed_mood_timeline(label_key, created DESC, id DESC);
                CREATE INDEX confirmed_mood_sources ON confirmed_mood_timeline(entry_id);

                INSERT INTO confirmed_mood_timeline (id, entry_id, created, label_key)
                SELECT f.id, e.id, e.created, mood_label_key(f.label)
                FROM review_feelings AS f
                JOIN entry_reviews AS r ON r.entry_id = f.entry_id AND r.excluded = 0
                JOIN entries AS e ON e.id = f.entry_id
                WHERE f.state = 'confirmed';

                CREATE TRIGGER mood_confirmed_insert AFTER INSERT ON review_feelings
                WHEN new.state = 'confirmed' BEGIN
                    INSERT INTO confirmed_mood_timeline (id, entry_id, created, label_key)
                    SELECT new.id, e.id, e.created, mood_label_key(new.label)
                    FROM entries AS e JOIN entry_reviews AS r ON r.entry_id = e.id
                    WHERE e.id = new.entry_id AND r.excluded = 0;
                END;
                CREATE TRIGGER mood_confirmed_update AFTER UPDATE OF state, label ON review_feelings
                WHEN old.state = 'confirmed' OR new.state = 'confirmed' BEGIN
                    DELETE FROM confirmed_mood_timeline WHERE id = old.id;
                    INSERT INTO confirmed_mood_timeline (id, entry_id, created, label_key)
                    SELECT new.id, e.id, e.created, mood_label_key(new.label)
                    FROM entries AS e JOIN entry_reviews AS r ON r.entry_id = e.id
                    WHERE e.id = new.entry_id AND r.excluded = 0 AND new.state = 'confirmed';
                END;
                CREATE TRIGGER mood_review_exclusion AFTER UPDATE OF excluded ON entry_reviews
                WHEN old.excluded <> new.excluded BEGIN
                    DELETE FROM confirmed_mood_timeline WHERE entry_id = new.entry_id;
                    INSERT INTO confirmed_mood_timeline (id, entry_id, created, label_key)
                    SELECT f.id, e.id, e.created, mood_label_key(f.label)
                    FROM review_feelings AS f JOIN entries AS e ON e.id = f.entry_id
                    WHERE f.entry_id = new.entry_id AND f.state = 'confirmed' AND new.excluded = 0;
                END;
                CREATE TRIGGER mood_entry_date AFTER UPDATE OF created ON entries
                WHEN old.created <> new.created BEGIN
                    UPDATE confirmed_mood_timeline SET created = new.created WHERE entry_id = new.id;
                END;
                PRAGMA user_version = 4;
                """)
        }
    }

    // v7 did not distinguish explicit reports from inference. Preserve that
    // uncertainty on upgrade instead of reinterpreting earlier journal text.
    func migrateObservationSources() throws {
        try execute("""
            ALTER TABLE review_feelings ADD COLUMN self_reported INTEGER NOT NULL DEFAULT 0
                CHECK (self_reported IN (0, 1));
            """)
    }

    func saveMood(_ record: MoodRecord) throws {
        var keys = Set<String>()
        let labels = record.labels.compactMap { input -> String? in
            let label = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty, keys.insert(moodLabelKey(label)).inserted else { return nil }
            return label
        }
        guard record.isManual, !labels.isEmpty, record.date.timeIntervalSince1970.isFinite, record.date <= Date(),
              record.intensity.map({ (1...5).contains($0) }) ?? true else {
            throw MoodStoreError.invalidRecord
        }

        let encoded = String(decoding: try JSONEncoder().encode(labels), as: UTF8.self)
        try lock.withLock {
            try transaction {
                if let entryID = record.entryID {
                    let entryExists = try rows("SELECT 1 FROM entries WHERE id = ?", [.uuid(entryID)]) {
                        sqlite3_column_int($0, 0)
                    }.first == 1
                    guard entryExists else { throw JournalStoreError.entryUnavailable }
                }
                try run("""
                    INSERT INTO mood_logs (id, created, labels, intensity, note, entry_id)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET created = excluded.created, labels = excluded.labels,
                        intensity = excluded.intensity, note = excluded.note, entry_id = excluded.entry_id
                    """, [.uuid(record.id), .date(record.date), .text(encoded),
                          record.intensity.map { .integer(Int64($0)) } ?? .null, .text(record.note),
                          record.entryID.map(Value.uuid) ?? .null])
                try run("DELETE FROM mood_log_labels WHERE mood_id = ?", [.uuid(record.id)])
                for key in keys {
                    try run("""
                        INSERT INTO mood_log_labels (mood_id, label_key, created) VALUES (?, ?, ?)
                        """, [.uuid(record.id), .text(key), .date(record.date)])
                }
            }
        }
    }

    func deleteMood(id: UUID) throws {
        try lock.withLock {
            try run("DELETE FROM mood_logs WHERE id = ?", [.uuid(id)])
        }
    }

    /// A caller can reuse statistics for the same period, calendar, and journal revision.
    func moodSnapshot(_ request: MoodRequest, cachedStats: MoodStats? = nil) throws -> MoodSnapshot {
        try lock.withLock {
            try transaction(readOnly: true) {
                let calendar = request.calendar
                guard let month = calendar.dateInterval(of: .month, for: request.selectedDay),
                      let selected = calendar.dateInterval(of: .day, for: request.selectedDay),
                      let today = calendar.dateInterval(of: .day, for: request.today) else {
                    throw MoodStoreError.invalidRecord
                }
                var snapshot = MoodSnapshot()
                snapshot.month = try moodDays(in: month, calendar: calendar)
                if today.start >= month.start && today.start < month.end {
                    snapshot.today = snapshot.month[today.start] ?? MoodDay()
                } else {
                    snapshot.today = try moodDays(in: today, calendar: calendar)[today.start] ?? MoodDay()
                }
                snapshot.selected = try readMoodPage(in: selected, label: nil, offset: 0, limit: 10)
                snapshot.entries = try readMoodEntryPage(in: selected, offset: 0, limit: 10)
                snapshot.recent = try readMoodPage(in: MoodRecord.allDates, label: nil, offset: 0, limit: 8)
                snapshot.stats = try cachedStats ?? readMoodStats(in: request.period, calendar: calendar)
                return snapshot
            }
        }
    }

    func moodRecords(in interval: DateInterval, label: String?, offset: Int, limit: Int) throws -> [MoodRecord] {
        try lock.withLock {
            try readMoodPage(in: interval, label: label, offset: offset, limit: limit)
        }
    }

    func moodEntries(in interval: DateInterval, offset: Int, limit: Int) throws -> [JournalEntry] {
        try lock.withLock { try readMoodEntryPage(in: interval, offset: offset, limit: limit) }
    }

    private func readMoodEntryPage(in interval: DateInterval, offset: Int, limit: Int) throws -> [JournalEntry] {
        guard limit > 0 else { return [] }
        return try rows("""
            SELECT \(Self.entryColumns) FROM entries e WHERE created >= ? AND created < ?
            ORDER BY created DESC, rowid DESC LIMIT ? OFFSET ?
            """, [.date(interval.start), .date(interval.end), .integer(Int64(limit)),
                  .integer(Int64(max(0, offset)))], readEntry)
    }

    private func readMoodPage(in interval: DateInterval, label: String?, offset: Int, limit: Int) throws -> [MoodRecord] {
        guard limit > 0 else { return [] }
        let range: [Value] = [.date(interval.start), .date(interval.end)]
        let manual: String
        let confirmed: String
        var bindings = range
        if let label {
            let key = moodLabelKey(label)
            manual = """
                SELECT mood_id AS id, created, 1 AS is_manual FROM mood_log_labels
                WHERE created >= ? AND created < ? AND label_key = ?
                """
            confirmed = """
                SELECT id, created, 0 AS is_manual FROM confirmed_mood_timeline
                WHERE created >= ? AND created < ? AND label_key = ?
                """
            bindings.append(.text(key))
        } else {
            manual = "SELECT id, created, 1 AS is_manual FROM mood_logs WHERE created >= ? AND created < ?"
            confirmed = "SELECT id, created, 0 AS is_manual FROM confirmed_mood_timeline WHERE created >= ? AND created < ?"
        }
        return try rows("""
            WITH page AS MATERIALIZED (
                \(manual) UNION ALL \(confirmed)
                ORDER BY created DESC, id DESC, is_manual DESC LIMIT ? OFFSET ?
            )
            SELECT p.id, p.created, p.is_manual, m.labels, m.intensity, m.note, m.entry_id,
                f.label, f.quote, f.entry_id, f.state, f.self_reported, f.suggestion
            FROM page AS p
            LEFT JOIN mood_logs AS m ON p.is_manual = 1 AND m.id = p.id
            LEFT JOIN review_feelings AS f ON p.is_manual = 0 AND f.id = p.id
            ORDER BY p.created DESC, p.id DESC, p.is_manual DESC
            """, bindings + bindings + [.integer(Int64(limit)), .integer(Int64(max(0, offset)))]) { row in
                guard let id = UUID(uuidString: string(row, 0)) else {
                    throw JournalStoreError.database(SQLITE_CORRUPT)
                }
                let date = Date(timeIntervalSince1970: sqlite3_column_double(row, 1))
                let isManual = sqlite3_column_int(row, 2) == 1
                if isManual {
                    let intensity = sqlite3_column_type(row, 4) == SQLITE_NULL ? nil : Int(sqlite3_column_int(row, 4))
                    return MoodRecord(id: id, date: date, labels: try decodeMoodLabels(string(row, 3)),
                                      intensity: intensity, note: string(row, 5), entryID: UUID(uuidString: string(row, 6)))
                }
                let label = string(row, 7)
                let origin: MoodRecord.Provenance
                switch string(row, 10) {
                case "suggested":
                    origin = sqlite3_column_int(row, 11) == 1 ? .selfReported : .inferred
                case "confirmed":
                    origin = moodLabelKey(label) == moodLabelKey(string(row, 12)) ? .confirmed : .corrected
                default:
                    throw JournalStoreError.database(SQLITE_CORRUPT)
                }
                return MoodRecord(id: id, date: date, labels: [label], note: string(row, 8),
                                  entryID: UUID(uuidString: string(row, 9)), provenance: origin)
            }
    }

    private func decodeMoodLabels(_ json: String) throws -> [String] {
        try JSONDecoder().decode([String].self, from: Data(json.utf8))
    }

    private func visitMoodDates(in interval: DateInterval, _ visit: (Date, OpaquePointer) throws -> Void) throws {
        let range: [Value] = [.date(interval.start), .date(interval.end)]
        try visitRows("""
            SELECT created, labels, 1 AS is_manual FROM mood_logs WHERE created >= ? AND created < ?
            UNION ALL
            SELECT m.created, f.label, 0 AS is_manual FROM confirmed_mood_timeline AS m
            CROSS JOIN review_feelings AS f ON f.id = m.id WHERE m.created >= ? AND m.created < ?
            ORDER BY created
            """, range + range) { row in
                try visit(Date(timeIntervalSince1970: sqlite3_column_double(row, 0)), row)
            }
    }

    private func observationLabels(_ row: OpaquePointer) throws -> [String] {
        let labels = string(row, 1)
        return sqlite3_column_int(row, 2) == 1 ? try decodeMoodLabels(labels) : [labels]
    }

    private func moodDays(in interval: DateInterval, calendar: Calendar) throws -> [Date: MoodDay] {
        var days: [Date: MoodDay] = [:]
        var seen: [Date: Set<String>] = [:]
        var cursor = MoodDayCursor(calendar: calendar)
        try visitMoodDates(in: interval) { date, row in
            let day = cursor.day(for: date)
            days[day, default: MoodDay()].observations += 1
            for label in try observationLabels(row) where seen[day, default: []].insert(moodLabelKey(label)).inserted {
                days[day, default: MoodDay()].labels.append(label)
            }
        }
        cursor = MoodDayCursor(calendar: calendar)
        try visitRows("SELECT created FROM entries WHERE created >= ? AND created < ? ORDER BY created",
                      [.date(interval.start), .date(interval.end)]) { row in
            let day = cursor.day(for: Date(timeIntervalSince1970: sqlite3_column_double(row, 0)))
            days[day, default: MoodDay()].entries += 1
        }
        return days
    }

    private func readMoodStats(in interval: DateInterval, calendar: Calendar) throws -> MoodStats {
        var stats = MoodStats()
        guard interval.start < interval.end else { return stats }
        var frequencies: [String: MoodFrequencyCount] = [:]
        var cursor = MoodDayCursor(calendar: calendar)
        var lastDay: Date?
        var buckets = MoodBucketCount.make(for: interval, calendar: calendar)
        var bucketIndex = 0
        try visitMoodDates(in: interval) { date, row in
            let day = cursor.day(for: date)
            let newDay = lastDay != day
            lastDay = day
            stats.count += 1
            if newDay { stats.days += 1 }
            stats.timeOfDay[calendar.component(.hour, from: date) / 6] += 1
            for label in try observationLabels(row) {
                frequencies[moodLabelKey(label), default: MoodFrequencyCount(label: label)].add(on: day)
            }
            while bucketIndex + 1 < buckets.count && date >= buckets[bucketIndex].interval.end {
                bucketIndex += 1
            }
            if !buckets.isEmpty {
                buckets[bucketIndex].count += 1
                if newDay { buckets[bucketIndex].days += 1 }
            }
        }
        stats.frequencies = frequencies.values.map {
            MoodFrequency(label: $0.label, count: $0.count, days: $0.days)
        }.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return moodLabelKey($0.label) < moodLabelKey($1.label)
        }
        stats.buckets = buckets.map { MoodBucket(interval: $0.interval, count: $0.count, days: $0.days) }

        let dayCount = localDayCount(in: interval, calendar: calendar)
        if let shifted = calendar.date(byAdding: .day, value: -dayCount, to: interval.start) {
            // Some zones start a day after midnight when their clocks skip an hour.
            let previousStart = interval.start == calendar.startOfDay(for: interval.start)
                ? calendar.startOfDay(for: shifted) : shifted
            let previous = DateInterval(start: previousStart, end: interval.start)
            cursor = MoodDayCursor(calendar: calendar)
            lastDay = nil
            let range: [Value] = [.date(previous.start), .date(previous.end)]
            try visitRows("""
                SELECT created FROM mood_logs WHERE created >= ? AND created < ?
                UNION ALL
                SELECT created FROM confirmed_mood_timeline WHERE created >= ? AND created < ?
                ORDER BY created
                """, range + range) { row in
                    let date = Date(timeIntervalSince1970: sqlite3_column_double(row, 0))
                    let day = cursor.day(for: date)
                    stats.previousCount += 1
                    if lastDay != day { stats.previousDays += 1 }
                    lastDay = day
                }
        }
        return stats
    }
}

private func localDayCount(in interval: DateInterval, calendar: Calendar) -> Int {
    let firstDay = calendar.startOfDay(for: interval.start)
    let lastBoundary = calendar.startOfDay(for: interval.end)
    let wholeDays = calendar.dateComponents([.day], from: firstDay, to: lastBoundary).day ?? 0
    return max(1, wholeDays + (interval.end > lastBoundary ? 1 : 0))
}

private struct MoodDayCursor {
    let calendar: Calendar
    var interval: DateInterval?

    mutating func day(for date: Date) -> Date {
        if let interval, date >= interval.start && date < interval.end { return interval.start }
        interval = calendar.dateInterval(of: .day, for: date)
        return interval?.start ?? calendar.startOfDay(for: date)
    }
}

private struct MoodFrequencyCount {
    let label: String
    var count = 0
    var days = 0
    var lastDay: Date?

    mutating func add(on day: Date) {
        count += 1
        if lastDay != day { days += 1 }
        lastDay = day
    }
}

private struct MoodBucketCount {
    let interval: DateInterval
    var count = 0
    var days = 0

    static func make(for interval: DateInterval, calendar: Calendar) -> [Self] {
        let stride = Int(ceil(Double(localDayCount(in: interval, calendar: calendar)) / 14))
        var buckets: [Self] = []
        var start = interval.start
        while start < interval.end {
            guard let shifted = calendar.date(byAdding: .day, value: stride, to: calendar.startOfDay(for: start)) else { break }
            let boundary = calendar.startOfDay(for: shifted)
            guard boundary > start else { break }
            let end = min(interval.end, boundary)
            buckets.append(Self(interval: DateInterval(start: start, end: end)))
            start = end
        }
        return buckets
    }
}
