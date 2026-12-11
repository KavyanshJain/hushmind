import Foundation

/// Compiled against the published M1 model and store, before running any M2 code.
@main struct SeedLegacy {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let store = try JournalStore(root: root)
        let sample = "I felt scattered this morning. I finally sent the application. Maybe I’ll call Sam. Remind me tomorrow at eleven AM to send Maya the draft."
        let id = UUID(uuidString: "BC1620CC-685B-4820-80BF-AE8868B0D285")!
        let file = root.appendingPathComponent("Staging").appendingPathComponent(id.uuidString + ".wav")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[2]), to: file)
        try store.saveAudio(id: id, staged: file, transcribe: true)
        guard let job = try store.claim() else { throw CocoaError(.fileReadUnknown) }
        try store.complete(job, text: sample)
        try store.saveText(id: UUID(), text: "The fictional garden gate was open.")
        try store.saveText(id: UUID(), text: "I felt tired today.")
    }
}
