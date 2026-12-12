import Foundation

/// Runs against the last published pre-Moodlets database implementation.
@main struct SeedV3 {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let store = try JournalStore(root: root)
        let source = UUID(uuidString: "E68025ED-7E2A-4629-94AA-FC712BDD7811")!
        let excluded = UUID(uuidString: "2898764A-C664-41D5-9FE4-687BE235959D")!
        for id in [source, excluded] {
            let text = id == source ? "I felt calm. I felt scattered. I finished the sketch." : "I felt relieved."
            try store.saveText(id: id, text: text)
            let entry = try store.entry(id: id)!
            let review = try store.saveGeneratedReview(entry: entry, result: ReviewAnalysis.generate(
                text: text, created: entry.created, calendar: .current))
            for feeling in review.feelings {
                let dismiss = feeling.label.lowercased() == "scattered"
                _ = try store.updateFeeling(entryID: id, id: feeling.id,
                                            label: feeling.label == "calm" ? "At ease" : feeling.label,
                                            state: dismiss ? "dismissed" : "confirmed")
            }
        }
        _ = try store.setReviewExcluded(id: excluded, excluded: true)
        _ = try store.updateOrganization(entryID: source, text: "Finished the garden sketch.")
        try store.update(id: source, text: "I finished the sketch of the lighthouse.")
        let due = Date().addingTimeInterval(86400)
        _ = try store.insertReminder(entryID: nil, source: "", title: "Collect prints", due: due)
        _ = try store.insertReminder(entryID: source, source: "I finished the sketch.", title: "Frame sketch", due: due)
        try store.saveJournalReminder(JournalReminderTime(hour: 19, minute: 25))
        let pending = UUID()
        let staged = root.appendingPathComponent("Staging/\(pending.uuidString).wav")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[2]), to: staged)
        try store.saveAudio(id: pending, staged: staged, transcribe: true)
        // Populate journal activity with varied dates, empty stretches and multiple entries.
        for index in 1...76 where ![5, 8, 12, 13, 16, 17, 23, 27, 31, 41, 47].contains(index) {
            let id = UUID()
            try store.saveText(id: id, text: "The garden notebook, page \(index).")
            let date = Calendar.current.date(byAdding: .day, value: -index, to: Date())!
            try store.run("UPDATE entries SET created=? WHERE id=?", [.date(date), .uuid(id)])
        }
    }
}
