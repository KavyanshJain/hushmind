import Foundation

/// Compile against the published v6 source so the fixture includes the actual
/// pre-repair history leak, manual grants, a leased job and user decisions.
@main struct SeedV6 {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let store = try JournalStore(root: root)
        let epoch = try store.memorySettings().epoch
        func capture(_ text: String) throws -> UUID {
            let id = UUID()
            try store.saveText(id: id, text: text)
            return id
        }
        func link(_ text: String, _ sources: [MemorySource]) throws {
            guard sources.count == 1 else { fatalError("Missing v6 source") }
            try store.applyMemory(.create(text: text, sources: sources, event: nil,
                                          validFrom: nil, validUntil: nil, epoch: epoch))
        }
        try store.applyMemory(.permissions(enabled: true, allowHistory: true, epoch: epoch))
        _ = try capture("Canal route")
        try link("Route unverified", store.memorySources(query: "Canal", offset: 0, limit: 1))
        try store.applyMemory(.revise(store.memories(query: "Route", offset: 0, limit: 1)[0],
                                      text: "Route corrected", edit: .correct))

        let live = try capture("I felt calm. I felt scattered. A picnic.")
        let entry = try store.entry(id: live)!
        let review = try store.saveGeneratedReview(entry: entry, result: ReviewAnalysis.generate(
            text: entry.text, created: entry.created, calendar: .current))
        for feeling in review.feelings {
            let approved = feeling.label.lowercased() == "calm"
            _ = try store.updateFeeling(entryID: live, id: feeling.id, label: approved ? "Rested" : feeling.label,
                                        state: approved ? "confirmed" : "dismissed")
        }
        _ = try store.updateOrganization(entryID: live, text: "Handwritten summary")
        try store.saveMood(MoodRecord(labels: ["Hopeful"], intensity: 4, note: "Fiction", entryID: live))
        _ = try store.insertReminder(entryID: live, source: "Picnic", title: "Pack lunch", due: Date())
        _ = try capture("Hidden")
        try store.applyMemory(.block("hidden"))
        try store.applyMemory(.exclude(capture("Invisible")))

        try store.applyMemory(.permissions(paused: true, epoch: epoch))
        _ = try capture("Paused orchid")
        _ = try capture("Paused lily")
        let job = try capture("Paused daisy")
        let voice = UUID(), audio = root.appendingPathComponent("Staging/fixture.wav")
        try Data("fixture-only".utf8).write(to: audio)
        try store.saveAudio(id: voice, staged: audio, transcribe: true, capture: store.memoryCapture(id: voice))
        try store.applyMemory(.permissions(paused: false, epoch: epoch))
        try link("Explicit selection", store.manualHistorySources(query: "orchid", offset: 0, limit: 1))
        try link("Broad selection", store.memorySources(query: "lily", offset: 0, limit: 1))
        guard try store.memoryContext(query: "selection", limit: 3).count == 2,
              try store.queueMemoryJob(sourceID: job), try store.beginMemoryJob() != nil,
              try store.claim() != nil else { fatalError("Failed to reproduce v6 behavior") }
    }
}
