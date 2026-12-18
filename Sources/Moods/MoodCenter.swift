import Combine
import Foundation

@MainActor
final class MoodCenter: ObservableObject {
    @Published private(set) var snapshot: MoodSnapshot?
    @Published private(set) var notice: String?
    @Published private(set) var request: MoodRequest
    @Published var range = MoodRange.month {
        didSet {
            guard range != oldValue, range != .custom else { return }
            request.period = range.interval(today: request.today, calendar: request.calendar)
            reload()
        }
    }

    var grid: MoodGrid { MoodGrid(day: request.selectedDay, calendar: request.calendar) }
    private weak var store: JournalStore?
    private(set) var displayedRequest: MoodRequest?
    private var cachedStats: MoodStats?
    private var generation = 0
    private var operations = 0
    private var loading = false
    private var visible = false

    init() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        request = MoodRequest(selectedDay: today, period: MoodRange.month.interval(today: today, calendar: calendar),
                              calendar: calendar, today: today)
    }

    func attach(_ store: JournalStore) { self.store = store }

    func detach() async {
        visible = false
        store = nil
        generation += 1
        while operations > 0 { try? await Task.sleep(for: .milliseconds(10)) }
        snapshot = nil
        cachedStats = nil
        displayedRequest = nil
        notice = nil
    }

    func appear() {
        visible = true
        refreshCalendar(resetDay: true)
    }

    func disappear() {
        visible = false
        generation += 1
        snapshot = nil
        cachedStats = nil
        displayedRequest = nil
    }

    func refreshCalendar(resetDay: Bool = false) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let previous = request
        let period: DateInterval
        if range == .custom {
            // A custom selection represents calendar dates, even after changing zones.
            let start = previous.calendar.dateComponents([.year, .month, .day], from: previous.period.start)
            let end = previous.calendar.dateComponents([.year, .month, .day], from: previous.period.end)
            if let a = calendar.date(from: start), let b = calendar.date(from: end), a < b {
                period = DateInterval(start: a, end: b)
            } else { period = previous.period }
        } else { period = range.interval(today: today, calendar: calendar) }
        let changed = previous.today != today || previous.calendar != calendar
        let day = resetDay || changed ? today : previous.selectedDay
        request = MoodRequest(selectedDay: day, period: period, calendar: calendar, today: today)
        reload()
    }

    func selectDay(_ date: Date) {
        request.selectedDay = request.calendar.startOfDay(for: date)
        scheduleRead()
    }

    func moveMonth(_ delta: Int) {
        if let date = request.calendar.date(byAdding: .month, value: delta, to: request.selectedDay) {
            selectDay(date)
        }
    }

    func goToday() { selectDay(Date()) }

    func setCustomRange(from start: Date, through last: Date) {
        let calendar = request.calendar
        let first = calendar.startOfDay(for: min(start, last))
        let final = calendar.startOfDay(for: max(start, last))
        guard let end = calendar.dateInterval(of: .day, for: final)?.end else { return }
        range = .custom
        request.period = DateInterval(start: first, end: end)
        reload()
    }

    // Coalesce rapid month changes. Only the latest completed read may update the dashboard.
    @Published private(set) var contentRevision = 0

    func reload() {
        contentRevision &+= 1
        cachedStats = nil
        scheduleRead()
    }

    private func scheduleRead() {
        guard visible, store != nil else { return }
        if let displayedRequest, displayedRequest != request {
            if displayedRequest.period != request.period || displayedRequest.calendar != request.calendar {
                snapshot = nil
            } else {
                snapshot?.selected = []
                snapshot?.entries = []
                if !request.calendar.isDate(displayedRequest.selectedDay, equalTo: request.selectedDay, toGranularity: .month) {
                    snapshot?.month = [:]
                }
            }
        }
        generation += 1
        guard !loading else { return }
        loading = true
        Task {
            defer { loading = false }
            while visible, store != nil {
                let version = generation
                let query = request
                let previous = cachedStats
                let result = await perform { try $0.moodSnapshot(query, cachedStats: previous) }
                guard version == generation else { continue }
                displayedRequest = result == nil ? nil : query
                cachedStats = result?.stats
                snapshot = result
                break
            }
        }
    }

    func revise(_ record: MoodRecord, label: String, remove: Bool) async -> Bool {
        guard !record.isManual, let entry = record.entryID,
              await perform({ try $0.updateFeeling(entryID: entry, id: record.id.uuidString, label: label,
                                                   state: remove ? "dismissed" : "confirmed") }) != nil else { return false }
        reload()
        return true
    }

    func save(_ record: MoodRecord) async -> Bool {
        guard record.isManual, await perform({ try $0.saveMood(record) }) != nil else { return false }
        cachedStats = nil
        selectDay(record.date)
        return true
    }

    func delete(_ record: MoodRecord) async -> Bool {
        guard record.isManual, await perform({ try $0.deleteMood(id: record.id) }) != nil else { return false }
        reload()
        return true
    }

    func searchEntries(_ query: String, offset: Int) async -> [JournalEntry] {
        await perform { try $0.list(query: query, offset: offset, limit: 20) } ?? []
    }

    func entry(id: UUID) async -> JournalEntry? {
        await perform { try $0.entry(id: id) } ?? nil
    }

    func records(in interval: DateInterval, label: String?, offset: Int, limit: Int = 20) async -> [MoodRecord] {
        await perform { try $0.moodRecords(in: interval, label: label, offset: offset, limit: limit) } ?? []
    }

    func entries(on date: Date, offset: Int, limit: Int = 20) async -> [JournalEntry] {
        guard let interval = request.calendar.dateInterval(of: .day, for: date) else { return [] }
        return await perform { try $0.moodEntries(in: interval, offset: offset, limit: limit) } ?? []
    }

    private func perform<T: Sendable>(_ work: @escaping @Sendable (JournalStore) throws -> T) async -> T? {
        guard let store else { return nil }
        operations += 1
        defer { operations -= 1 }
        notice = nil
        do { return try await Task.detached(priority: .userInitiated) { try work(store) }.value }
        catch {
            notice = "Moodlets couldn’t complete this request. Check your selection and try again."
            return nil
        }
    }
}
