import Combine
import Darwin
import Foundation

@MainActor
final class ReviewCenter: ObservableObject {
    @Published private(set) var review: EntryReview?
    @Published private(set) var busy = false
    @Published private(set) var notice: String?
    @Published private(set) var moodletsRevision = 0
    private weak var store: JournalStore?
    private var selected: UUID?
    private var request = UUID()
    private var operations = 0
    private let pressure: () -> Bool

    init(pressure: @escaping () -> Bool = ReviewCenter.systemUnderPressure) {
        self.pressure = pressure
    }

    func attach(store: JournalStore) { self.store = store }
    func detach() async {
        store = nil; selected = nil; request = UUID()
        while operations > 0 { try? await Task.sleep(for: .milliseconds(10)) }
        review = nil; busy = false; notice = nil
    }

    nonisolated static func systemUnderPressure() -> Bool {
        let system = ProcessInfo.processInfo
        if system.isLowPowerModeEnabled || [.serious, .critical].contains(system.thermalState) { return true }
        var level: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 && level > 1
    }

    func open(_ entry: JournalEntry) async {
        if selected != entry.id { review = nil }
        selected = entry.id
        await perform(id: entry.id) { try $0.loadReview(id: entry.id) }
    }

    func generate(_ entry: JournalEntry) async {
        guard selected == entry.id, !busy, review?.excluded == false else { return }
        if review?.generated?.rulesVersion == GeneratedReview.currentVersion && review?.input == entry.text { return }
        if pressure() { notice = "Local review is paused while the Mac is conserving resources. Try again later."; return }
        let calendar = entry.reviewCalendar
        await perform(id: entry.id) { store in
            let output = ReviewAnalysis.generate(text: entry.text, created: entry.created, calendar: calendar)
            return try store.saveGeneratedReview(entry: entry, result: output)
        }
    }

    func setExcluded(_ excluded: Bool, entry: JournalEntry) async {
        guard selected == entry.id else { return }
        await perform(id: entry.id) { try $0.setReviewExcluded(id: entry.id, excluded: excluded) }
        moodletsRevision += 1
    }

    func setFeeling(_ item: ReviewedFeeling, label: String, state: String) async {
        guard let id = review?.entryID else { return }
        await perform(id: id) { try $0.updateFeeling(entryID: id, id: item.id, label: label, state: state) }
        moodletsRevision += 1
    }

    func saveOrganization(_ text: String) async {
        guard let id = review?.entryID else { return }
        await perform(id: id) { try $0.updateOrganization(entryID: id, text: text) }
    }

    func confirmedFeelings() async -> [FeelingHistory] {
        guard let store else { return [] }
        operations += 1
        defer { operations -= 1 }
        do { return try await Task.detached { try store.feelingHistory() }.value }
        catch { notice = "Confirmed feelings could not be loaded."; return [] }
    }

    private func perform(id: UUID, _ work: @escaping @Sendable (JournalStore) throws -> EntryReview) async {
        guard let store else { return }
        let token = UUID()
        request = token; busy = true; notice = nil; operations += 1
        defer { operations -= 1; if request == token { busy = false } }
        do {
            let value = try await Task.detached(priority: .utility) { try work(store) }.value
            if request == token && selected == id { review = value }
        } catch {
            if request == token { notice = (error as? LocalizedError)?.errorDescription ?? "The review could not be loaded or saved." }
        }
    }
}
