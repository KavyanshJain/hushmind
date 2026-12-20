import Foundation

@main struct SeedV8 {
    static func main() throws {
        let store = try JournalStore(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        let epoch = try store.memorySettings().epoch
        try store.applyMemory(.permissions(enabled: true, epoch: epoch))
        try store.applyMemory(.create(text: "Keep this note", sources: [], event: nil,
                                      validFrom: nil, validUntil: nil, epoch: epoch))
        try store.saveText(id: UUID(), text: "I felt calm. Remind me tomorrow at 4 PM to call Maya.")
        try store.processAnalysis(store.nextAnalysis()!)
        try store.saveText(id: UUID(), text: "I started Project Yesterday.")
    }
}
