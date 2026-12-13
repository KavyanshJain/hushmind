import Foundation

/// A passage always comes from the current, displayed journal revision.
struct MemorySource: Identifiable, Sendable, Hashable {
    let id: UUID
    let revision: Int
    let text: String
    let created: Date
    let kind: String
    // Only the explicit manual picker can request a record-specific link.
    var manualSelection = false
    var consentRevision: Int64 = 0
    // An exception approved for one decision cannot authorise another.
    var reviewBarrier: Int64?
}

struct PersonalMemory: Identifiable, Sendable {
    let id: UUID
    let version: Int
    let text: String
    let confirmed: Bool
    let corrected: Bool
    let lastEdit: MemoryEdit?
    let created: Date
    let validFrom: Date?
    let validUntil: Date?
    let event: String? // A user's description, including approximate or unknown dates.
    let sources: [MemorySource]
}

struct MemorySettings: Sendable {
    let enabled: Bool
    let paused: Bool
    let allowHistory: Bool
    let hasLegacyLinks: Bool
    let blockedTerms: [String]
    let epoch: Int
}

enum MemoryRemoval: String, Sendable { case delete, forget, reject, dismiss }
enum MemoryEdit: String, Sendable { case edit, correct, confirm }
struct MemoryPeriod: Sendable {
    let event: String?
    let start: Date?
    let end: Date?
}

enum MemoryAction: Sendable {
    case create(text: String, sources: [MemorySource], event: String?, validFrom: Date?, validUntil: Date?, epoch: Int)
    case revise(PersonalMemory, text: String, edit: MemoryEdit, period: MemoryPeriod? = nil, preserving: [MemorySource] = [])
    case remove(PersonalMemory, reason: MemoryRemoval, preserving: [MemorySource] = [])
    case exclude(UUID)
    case block(String)
    case unblock(String)
    case permissions(enabled: Bool? = nil, paused: Bool? = nil, allowHistory: Bool? = nil, epoch: Int)
    case reset
}

protocol PersonalMemoryStore: Sendable {
    func memorySettings() throws -> MemorySettings
    func memories(query: String, offset: Int, limit: Int) throws -> [PersonalMemory]
    func memorySources(query: String, offset: Int, limit: Int) throws -> [MemorySource]
    func manualHistorySources(query: String, offset: Int, limit: Int) throws -> [MemorySource]
    func unrelatedReviewCandidates() throws -> [MemorySource]
    func applyMemory(_ action: MemoryAction) throws
}
