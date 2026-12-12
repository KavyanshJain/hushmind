// Visual fixture. This class supplies fictional text and meter data and never accesses disk or audio.
import SwiftUI

@MainActor
final class JournalSession: ObservableObject {
    let reminders = ReminderCenter()
    let moods = MoodCenter()
    @Published var entries: [JournalEntry] = []
    @Published var query = "" {
        didSet {
            entries = fixtureEntries.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
        }
    }
    @Published var canLoadMore = false
    @Published var captureState: CaptureState = .idle
    @Published var level = 0.0
    @Published var elapsed = 0.0
    @Published var message: String?
    @Published var processingPaused = false
    @Published var modelURL: URL?
    @Published var ready = true
    @Published var retentionDays = 30
    @Published var playingID: UUID?

    private var fixtureEntries: [JournalEntry] = []
    private var meter: Task<Void, Never>?

    init() {
        let date = Date.now
        fixtureEntries = [
            JournalEntry(
                id: UUID(), created: date,
                text: "A kestrel landed on the garden gate. I watched it turn in the winter light before the kettle clicked.",
                original: "A kestrel landed on the garden gate. I watched it turn in the winter light before the kettle clicked.",
                kind: "voice", status: "done", hasAudio: true
            ),
            JournalEntry(
                id: UUID(), created: date.addingTimeInterval(-1800),
                text: "The little bookshop was open late. I bought a postcard with a blue heron and wrote to Mira on the train.",
                original: "The little bookshop was open late. I bought a postcard with a blue heron and wrote to Mira on the train.",
                kind: "text", status: "none", hasAudio: false
            ),
            JournalEntry(
                id: UUID(), created: date.addingTimeInterval(-91_000),
                text: "Today I made a list with one thing on it. When it was finished, I went for a walk.",
                original: "Today I made a list with one thing on it. When it was finished, I went for a walk.",
                kind: "text", status: "none", hasAudio: false
            ),
            JournalEntry(
                id: UUID(), created: date.addingTimeInterval(-179_000),
                text: "The rain slowed just before dinner. A little room to think.",
                original: "The rain slowed just before dinner. A little room to think.",
                kind: "voice", status: "done", hasAudio: false
            )
        ]
        entries = fixtureEntries
    }

    func loadMore() { canLoadMore = false }

    func entry(id: UUID) async -> JournalEntry? { fixtureEntries.first { $0.id == id } }

    func saveText(_ text: String, id: UUID = UUID()) async -> Bool {
        recordEntry(id: id, text: text, kind: "text", status: "none", hasAudio: false)
        return true
    }

    func update(_ entry: JournalEntry, text: String) async -> Bool {
        guard let index = fixtureEntries.firstIndex(where: { $0.id == entry.id }) else { return false }
        fixtureEntries[index] = JournalEntry(
            id: entry.id, created: entry.created, text: text, original: entry.original,
            kind: entry.kind, status: entry.status, hasAudio: entry.hasAudio
        )
        entries = fixtureEntries
        message = "Changes saved."
        return true
    }

    func startRecording() async {
        captureState = .recording
        meter?.cancel()
        meter = Task { [weak self] in
            var sample = 0
            while !Task.isCancelled {
                guard let self else { return }
                if self.captureState == .recording {
                    sample += 1
                    let phase = Double(sample) / 24
                    let syllables = abs(sin(phase * 6.7) * cos(phase * 19.3))
                    let rhythm = 0.25 + 0.75 * abs(cos(phase * 2.4))
                    self.level = 0.05 + syllables * rhythm * 0.86
                    self.elapsed = Double(sample) / 24
                }
                try? await Task.sleep(for: .milliseconds(42))
            }
        }
    }

    func togglePause() {
        captureState = captureState == .paused ? .recording : .paused
    }

    func saveRecording(transcribe: Bool) async -> Bool {
        cancelRecording()
        recordEntry(text: "", kind: "voice", status: transcribe ? "pending" : "none", hasAudio: true)
        return true
    }

    func cancelRecording() {
        meter?.cancel()
        meter = nil
        captureState = .idle
        elapsed = 0
        level = 0
    }

    func retry(_ entry: JournalEntry) { message = "Transcript queued." }
    func delete(_ entry: JournalEntry) {
        fixtureEntries.removeAll { $0.id == entry.id }
        entries = fixtureEntries
    }
    func setProcessingPaused(_ paused: Bool) { processingPaused = paused }
    func chooseModel(_ url: URL) { modelURL = url }
    func setRetention(_ days: Int) { retentionDays = days }
    func clearRecordings() { message = "Recordings cleared." }
    func togglePlayback(_ entry: JournalEntry) { playingID = playingID == entry.id ? nil : entry.id }
    func stopPlayback() { playingID = nil }

    private func recordEntry(id: UUID = UUID(), text: String, kind: String, status: String, hasAudio: Bool) {
        fixtureEntries.insert(
            JournalEntry(id: id, created: .now, text: text, original: text, kind: kind, status: status, hasAudio: hasAudio),
            at: 0
        )
        entries = fixtureEntries
        message = "Saved to your journal."
    }
}
