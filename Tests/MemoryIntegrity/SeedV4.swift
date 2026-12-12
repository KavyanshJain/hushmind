import Foundation

/// Compile only against the published v4 implementation.
@main struct SeedV4 {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let store = try JournalStore(root: root)
        let source = UUID(), privateEntry = UUID()
        let words = "I felt calm. I felt scattered. The lighthouse is open."
        try store.saveText(id: source, text: words)
        try store.run("UPDATE entries SET created=? WHERE id=?", [.date(Date().addingTimeInterval(-16 * 86400)), .uuid(source)])
        let entry = try store.entry(id: source)!
        let review = try store.saveGeneratedReview(entry: entry, result: ReviewAnalysis.generate(
            text: words, created: entry.created, calendar: .current))
        for feeling in review.feelings {
            _ = try store.updateFeeling(entryID: source, id: feeling.id, label: feeling.label, state: "confirmed")
        }
        try store.saveMood(MoodRecord(labels: ["Hopeful"], intensity: 4, note: "A fictional day.", entryID: source))
        try store.saveText(id: privateEntry, text: "Private island")
        _ = try store.setReviewExcluded(id: privateEntry, excluded: true)
        let due = Date().addingTimeInterval(86400)
        _ = try store.insertReminder(entryID: source, source: "Lighthouse", title: "Draw", due: due)
        _ = try store.finishReminder(id: store.reminderState().tasks.first!.id)
        _ = try store.insertReminder(entryID: nil, source: "", title: "Buy paints", due: due)
        try store.saveJournalReminder(JournalReminderTime(hour: 19, minute: 25))
        let wav = root.appendingPathComponent("Staging/fiction.wav")
        try Data("fixture-only".utf8).write(to: wav)
        try store.saveAudio(id: UUID(), staged: wav, transcribe: true)
        try store.complete(store.claim()!, text: "I submitted the application")
    }
}
