import Foundation

struct MoodRecord: Identifiable, Sendable, Equatable {
    static let allDates = DateInterval(start: .distantPast, end: .distantFuture)

    var id = UUID()
    var date = Date()
    var labels: [String] = []
    var intensity: Int?
    var note = ""
    var entryID: UUID?
    enum Provenance: Sendable {
        case manual, selfReported, inferred, confirmed, corrected
    }

    var provenance: Provenance = .manual
    var isManual: Bool { provenance == .manual }
    // Existing editors and QA use this flag to identify all automatic,
    // unconfirmed records. Use provenance to describe the source to the user.
    var isInferred: Bool { provenance == .inferred || provenance == .selfReported }
}

struct MoodDay: Sendable {
    var labels: [String] = []
    var observations = 0
    var entries = 0
}

struct MoodFrequency: Identifiable, Sendable {
    var id: String { label }
    let label: String
    let count: Int
    let days: Int
}

struct MoodBucket: Identifiable, Sendable {
    var id: Date { interval.start }
    let interval: DateInterval
    let count: Int
    let days: Int
}

struct MoodStats: Sendable {
    var count = 0
    var days = 0
    var previousCount = 0
    var previousDays = 0
    var frequencies: [MoodFrequency] = []
    var buckets: [MoodBucket] = []
    // Counts from local midnight in four six-hour blocks.
    var timeOfDay = [0, 0, 0, 0]
}

struct MoodRequest: Equatable, Sendable {
    var selectedDay: Date
    var period: DateInterval
    var calendar: Calendar
    var today: Date

    func loggingDate(inInsights: Bool, now: Date, local: Calendar) -> Date {
        guard !inInsights, local == calendar, local.startOfDay(for: now) == today,
              selectedDay < today else { return now }
        let time = local.dateComponents([.hour, .minute], from: now)
        guard let date = local.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0,
                                    second: 0, of: selectedDay),
              local.isDate(date, inSameDayAs: selectedDay) else { return selectedDay }
        return date
    }
}

struct MoodSnapshot: Sendable {
    var month: [Date: MoodDay] = [:]
    var today = MoodDay()
    var selected: [MoodRecord] = []
    var entries: [JournalEntry] = []
    var recent: [MoodRecord] = []
    var stats = MoodStats()
}
