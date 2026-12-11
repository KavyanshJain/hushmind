import Foundation
import FoundationModels

@Generable
private struct JournalCheck {
    @Guide(description: "Completed actions supported by the dated notes.")
    var completed: [String]
    @Guide(description: "Plans whose completion is unknown.")
    var unconfirmed: [String]
}

@main
struct FoundationModelsProbe {
    static func main() async throws {
        let model = SystemLanguageModel.default
        print("Availability: \(model.availability)")
        print("en-IN supported: \(model.supportsLocale(Locale(identifier: "en-IN")))")
        print("en-US supported: \(model.supportsLocale(Locale(identifier: "en-US")))")
        guard model.isAvailable else { return }

        let session = LanguageModelSession(model: model, instructions: """
            Use only the supplied journal notes. Keep completed actions distinct from plans.
            Include the date alongside each completed action.
            """)
        let response = try await session.respond(to: """
            3 December: I plan to call Maya and finish the backend.
            6 December: Finished the backend today. I still haven't called Maya.
            """, generating: JournalCheck.self)
        print("Completed: \(response.content.completed)")
        print("Unconfirmed: \(response.content.unconfirmed)")
    }
}
