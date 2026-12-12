#if HUSHMIND_QA
import Foundation
import UserNotifications

@MainActor enum AcceptanceReview {
    static let id = UUID(uuidString: "BC1620CC-685B-4820-80BF-AE8868B0D285")!
    static let sample = "I felt scattered this morning. I finally sent the application. Maybe I’ll call Sam. Remind me tomorrow at eleven AM to send Maya the draft."

    static func check(_ ok: Bool, _ detail: String) throws {
        if !ok { throw AppVerification.Failure(detail) }
    }

    static func reviewSpeech(session: JournalSession, wav: URL) async throws -> [String: String] {
        session.setProcessingPaused(false)
        try check(try await session.saveFixture(wav, transcribe: true), "new speech fixture")
        try await AppVerification.until({
            session.entries.contains { $0.kind == "voice" && $0.id != id && $0.status == "done" }
        }, seconds: 90)
        guard let entry = session.entries.first(where: { $0.kind == "voice" && $0.id != id && $0.status == "done" }) else {
            throw AppVerification.Failure("new transcript missing")
        }
        await session.reviews.open(entry)
        await session.reviews.generate(entry)
        guard let result = session.reviews.review?.generated,
              let suggestion = result.reminders.first else { throw AppVerification.Failure("new speech review missing") }
        try check(result.reminders.count == 1 && suggestion.proposedDate != nil &&
                  entry.original.contains(suggestion.quote), "recognised reminder quote and date")
        try check(result.feelings.contains { $0.label == "scattered" } &&
                  result.passages.contains { $0.kind == "Accomplishment" && $0.quote.contains("application") } &&
                  result.passages.contains { $0.kind == "Possibility" && $0.quote.contains("Sam") }, "new speech classifications")
        return ["synthesized_voice_to_review": "passed",
                "maya_name_recognized": String(suggestion.title.localizedCaseInsensitiveContains("Maya"))]
    }

    static func run(session: JournalSession, reopen: Bool) async throws -> [String: String] {
        guard let entry = await session.entry(id: id) else { throw AppVerification.Failure("legacy entry missing") }
        let reviews = session.reviews, reminders = session.reminders
        try check(entry.original == sample, "original transcript changed")
        await reviews.open(entry)
        if reopen {
            try check(!entry.hasAudio && entry.text == sample + " The draft is ready.", "saved edit or expiry")
            try check(reviews.review?.organization == "My corrected organization.", "organized edit lost")
            let feelings = await reviews.confirmedFeelings()
            try check(feelings.contains { $0.entryID == id && $0.label == "Overloaded" }, "confirmed feeling lost")
            await reminders.refresh()
            let tasks = reminders.tasks.filter { $0.entryID == id }
            try check(tasks.count == 1 && tasks[0].title == "Send Maya my revised draft", "task count or wording after relaunch")
            guard let sourceID = tasks[0].entryID, let source = await session.entry(id: sourceID) else { throw AppVerification.Failure("source missing") }
            try check(source.original.contains(tasks[0].source), "source quote after audio removal")
            return ["legacy_review_after_relaunch": "passed", "one_task_and_source_after_expiry": "passed"]
        }
        try check(entry.hasAudio && reviews.review?.generated == nil, "upgrade generated or removed content")
        await reviews.generate(entry)
        guard let output = reviews.review?.generated, let feeling = reviews.review?.feelings.first,
              let suggestion = output.reminders.first, let due = suggestion.proposedDate else {
            throw AppVerification.Failure(reviews.notice ?? "missing first review or date")
        }
        try check(output.passages.contains { $0.kind == "Accomplishment" && $0.quote.contains("sent the application") }, "application completion")
        try check(output.passages.contains { $0.kind == "Possibility" && $0.quote.contains("Sam") }, "Sam possibility")
        try check(feeling.label.lowercased() == "scattered" && output.reminders.count == 1, "feelings or reminder count")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: entry.created)!
        try check(Calendar.current.isDate(due, inSameDayAs: tomorrow) && Calendar.current.component(.hour, from: due) == 11, "source-relative date")
        try check((await reviews.confirmedFeelings()).isEmpty, "suggested feeling tracked without confirmation")
        await reviews.setFeeling(feeling, label: "Overloaded", state: "confirmed")
        await reviews.saveOrganization("My corrected organization.")
        // The QA bundle uses provisional authorization to avoid a second interactive prompt.
        // Production authorization is requested by the user's Confirm action.
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .provisional])
        let scheduled = await reminders.confirm(entryID: id, source: suggestion.quote, title: "Send Maya my revised draft", due: due)
        try check(scheduled, "persist confirmed task")
        _ = await reminders.confirm(entryID: id, source: suggestion.quote, title: "Send Maya my revised draft", due: due)
        try check(reminders.tasks.filter { $0.entryID == id }.count == 1, "duplicate task after repeated confirmation")
        try check(await session.update(entry, text: sample + " The draft is ready."), "edit transcript")
        guard let edited = await session.entry(id: id) else { throw AppVerification.Failure("missing edited entry") }
        await reviews.open(edited)
        await reviews.generate(edited)
        try check(reviews.review?.organization == "My corrected organization." && reviews.review?.feelings.first?.label == "Overloaded", "corrections overwritten")
        session.setRetention(0)
        try await AppVerification.until({ session.entries.contains { $0.id == id && !$0.hasAudio } })
        session.setRetention(30)
        return ["populated_m1_upgrade": "passed", "corrected_feeling_organization_and_task": "passed"]
    }
}
#endif
