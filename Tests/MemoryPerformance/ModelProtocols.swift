import Foundation

// Lab protocols only. No provider is registered, linked or downloaded.
// Feed only an already-authorized, bounded snapshot. Before using output,
// revalidate the epoch, policy, IDs, and exact revisions in the owning store.
struct PermittedPassage: Sendable {
    let id: UUID
    let revision: Int
    let epoch: Int
    let text: String
}
struct ProposedClaim: Sendable {
    struct Reference: Sendable {
        let passageID: UUID
        let revision: Int
        let utf8Range: Range<Int>
    }
    let wording: String
    let citations: [Reference]
}
protocol LocalArtifact: Sendable {
    var sha256: String { get }
    var developer: String { get }
    var licenseRevision: String { get }
    func unload() async
}
protocol LocalEmbedding: LocalArtifact {
    func embedQuery(_ text: String) async throws -> [Float]
    func embedDocuments(_ passages: [PermittedPassage]) async throws -> [[Float]]
}
protocol LocalReranker: LocalArtifact {
    // Return exactly one finite relevance score per candidate, in input order.
    func score(query: String, candidates: [PermittedPassage]) async throws -> [Float]
}
protocol LocalConsolidator: LocalArtifact {
    func suggest(from observations: [PermittedPassage], maximumClaims: Int) async throws -> [ProposedClaim]
}
protocol LocalEvidenceReader: LocalArtifact {
    // nil means insufficient support. Claims are never journal evidence.
    func answer(_ question: String, using evidence: [PermittedPassage]) async throws -> [ProposedClaim]?
}
