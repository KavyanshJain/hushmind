import Foundation

struct MoodRecord: Identifiable, Sendable, Equatable {
    var id = UUID()
    var date = Date()
    var labels: [String] = []
    var intensity: Int?
    var note = ""
    var entryID: UUID?
    var isManual = true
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
}

struct MoodSnapshot: Sendable {
    var month: [Date: MoodDay] = [:]
    var today = MoodDay()
    var selected: [MoodRecord] = []
    var entries: [JournalEntry] = []
    var recent: [MoodRecord] = []
    var stats = MoodStats()
}
