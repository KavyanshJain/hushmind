import Foundation

/// Compile only against the published v5 Lab implementation.
@main struct SeedV5 {
    static func main() throws {
        let store = try JournalStore(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        try store.applyMemory(.reset)
        let epoch = try store.memorySettings().epoch
        try store.applyMemory(.permissions(enabled: true, allowHistory: true, epoch: epoch))
        func add(_ text: String, sources: [MemorySource] = []) throws {
            try store.applyMemory(.create(text: text, sources: sources, event: nil,
                                          validFrom: nil, validUntil: nil, epoch: epoch))
        }
        func capture(_ text: String) throws -> UUID {
            let id = UUID()
            try store.saveText(id: id, text: text)
            return id
        }
        let veto = try capture("Freight rerouted")
        try add("Old route", sources: store.memorySources(query: "Freight", offset: 0, limit: 1))
        try store.applyMemory(.remove(store.memories(query: "route", offset: 0, limit: 1)[0], reason: .forget))
        try store.update(id: veto, text: "Container diverted")
        try add("Edited")
        try store.applyMemory(.revise(store.memories(query: "Edited", offset: 0, limit: 1)[0],
                                      text: "Authoritative", edit: .edit))
        _ = try capture("Ticket is in the blue box")
        try add("Ticket in blue", sources: store.memorySources(query: "Ticket", offset: 0, limit: 1))
        try store.applyMemory(.revise(store.memories(query: "Ticket", offset: 0, limit: 1)[0],
                                      text: "Ticket in green", edit: .correct))
        _ = try capture("Hidden")
        try store.applyMemory(.block("hidden"))
        try store.applyMemory(.exclude(capture("Invisible")))
        let pending = try capture("Unfinished old job")
        guard try store.queueMemoryJob(sourceID: pending), try store.beginMemoryJob() != nil else {
            fatalError("v5 fixture missing job")
        }
    }
}
