import Foundation

struct JournalEntry: Identifiable, Hashable, Sendable {
    let id: UUID
    let created: Date
    let text: String
    let original: String
    let kind: String
    let status: String
    let hasAudio: Bool
}

struct SpeechJob: Sendable {
    let id: UUID
    let audio: URL
    let token: UUID
}

enum CaptureState {
    case idle, requesting, recording, paused, saving
}
