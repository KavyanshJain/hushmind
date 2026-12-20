import Foundation

@main struct SeedV9 {
    static func main() throws {
        let db = try JournalStore(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        let epoch = try db.memorySettings().epoch
        try db.applyMemory(.permissions(enabled: true, epoch: epoch))
        try db.applyMemory(.block("restricted"))
        try db.applyMemory(.create(text: "My manual note", sources: [], event: nil,
                                   validFrom: nil, validUntil: nil, epoch: epoch))
        for text in ["I started Project Dawn.", "I finished the recorder for Project Dawn."] {
            try db.saveText(id: UUID(), text: text)
            try db.processAnalysis(db.nextAnalysis()!)
        }
        try db.saveText(id: UUID(), text: "I learned to sail.")
    }
}
