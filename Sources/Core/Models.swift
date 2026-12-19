import Foundation

struct JournalEntry: Identifiable, Hashable, Sendable {
    let id: UUID
    let created: Date
    let text: String
    let original: String
    let kind: String
    let status: String
    let hasAudio: Bool
    var creationZoneID: String? = nil

    var organized: String? = nil
    var excluded = false
    var completedCount = 0
    var priorOrganization: String? = nil
    var reading: String { organized ?? text }

    var reviewCalendar: Calendar {
        var calendar = Calendar.current
        if let creationZoneID, let zone = TimeZone(identifier: creationZoneID) { calendar.timeZone = zone }
        return calendar
    }
}

struct SpeechJob: Sendable {
    let id: UUID
    let audio: URL
    let token: UUID
}

enum CaptureState {
    case idle, requesting, recording, paused, saving
}
