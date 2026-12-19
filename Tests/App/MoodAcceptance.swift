#if HUSHMIND_QA
import AppKit
import Foundation

@MainActor enum MoodAcceptance {
    static let source = UUID(uuidString: "E68025ED-7E2A-4629-94AA-FC712BDD7811")!
    static let excluded = UUID(uuidString: "2898764A-C664-41D5-9FE4-687BE235959D")!
    static let manual = UUID(uuidString: "F106EBBA-3F63-440B-B32C-46529F7F4359")!

    static func run(session: JournalSession, phase: String, theme: JournalTheme, folder: URL) async throws -> [String: String] {
        let moods = session.moods
        guard let entry = await session.entry(id: source), let omitted = await session.entry(id: excluded),
              let pending = session.entries.first(where: { $0.status == "pending" && $0.hasAudio }),
              session.processingPaused, session.retentionDays == 17 else {
            throw AppVerification.Failure("v3 entry, recording or preferences missing")
        }
        await session.reminders.refresh()
        let tasks = session.reminders.tasks
        try AcceptanceReview.check(tasks.contains { $0.entryID == nil && $0.title == "Collect prints" }
            && tasks.contains { $0.entryID == source && $0.source == "I finished the sketch." }
            && session.reminders.journalTime?.hour == 19 && session.reminders.journalTime?.minute == 25, "v3 reminder state")
        await session.reviews.open(entry)
        try AcceptanceReview.check(entry.priorOrganization == "Finished the garden sketch." && entry.original.contains("calm") && entry.text.contains("lighthouse")
            && session.reviews.review?.organization == "Finished the garden sketch."
            && session.reviews.review?.feelings.contains { $0.state == "dismissed" } == true, "v3 review preservation")
        if phase == "moodPictures" {
            return try await pictures(session: session, theme: theme, folder: folder)
        }
        moods.appear()
        try await AppVerification.until { moods.snapshot != nil }
        let results = await moods.searchEntries("lighthouse", offset: 0)
        try AcceptanceReview.check(results.map(\.id) == [source], "edited search")
        let original = await moods.searchEntries("scattered", offset: 0)
        try AcceptanceReview.check(original.map(\.id) == [source], "original search")
        if phase == "moodReopen" {
            guard let saved = moods.snapshot?.recent.first(where: { $0.id == manual }) else {
                throw AppVerification.Failure("manual log lost on reopen")
            }
            try AcceptanceReview.check(saved.labels.contains("Sea-glass quiet") && saved.intensity == 4
                && saved.note == "An afternoon by the coast." && saved.entryID == source, "edited log after relaunch")
            try AcceptanceReview.check(await moods.delete(saved), "delete manual")
            try await AppVerification.until { moods.snapshot?.stats.count == 1 }
            try AcceptanceReview.check(await session.entry(id: source) != nil, "manual deletion affected source")
            session.setProcessingPaused(false)
            try await AppVerification.until({ session.entries.contains { $0.id == pending.id && $0.original.lowercased().contains("country") } }, seconds: 90)
            session.setRetention(30)
            _ = await session.reminders.clearJournalReminder()
            for task in tasks { await session.reminders.done(task.id) }
            return ["manual_persistence_deletion_and_queued_transcription": "passed"]
        }

        try AcceptanceReview.check(moods.snapshot?.stats.count == 1 && moods.snapshot?.recent.first?.labels == ["At ease"],
                                   "dismissed/excluded row leaked or confirmed correction missing")
        await session.reviews.open(omitted)
        try AcceptanceReview.check(session.reviews.review?.excluded == true, "v3 exclusion missing")
        for exclude in [false, true] {
            await session.reviews.setExcluded(exclude, entry: omitted)
            moods.reload()
            try await AppVerification.until { moods.snapshot?.stats.count == (exclude ? 1 : 2) }
        }
        var log = MoodRecord(id: manual, labels: ["Calm", "Curious"], intensity: 2, note: "Walking.", entryID: source)
        try AcceptanceReview.check(await moods.save(log), "save manual mood")
        try await AppVerification.until { moods.snapshot?.stats.count == 2 && moods.snapshot?.today.observations == 2 }
        log.labels = ["Hopeful", "Sea-glass quiet"]
        log.intensity = 4
        log.note = "An afternoon by the coast."
        try AcceptanceReview.check(await moods.save(log), "edit manual mood")
        try await AppVerification.until { moods.snapshot?.stats.frequencies.contains { $0.label == "Sea-glass quiet" } == true }
        try AcceptanceReview.check(moods.snapshot?.stats.count == 2 && moods.snapshot?.stats.days == 1, "observation count")
        try await calendarChecks(moods)
        return ["populated_v3_migration": "passed", "mood_edit_exclusions_calendar": "passed"]
    }

    static func calendarChecks(_ moods: MoodCenter) async throws {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let february = cal.date(from: DateComponents(year: 2024, month: 2, day: 29))!
        let grid = MoodGrid(day: february, calendar: cal)
        try AcceptanceReview.check(grid.cells.firstIndex { $0 != nil } == 3 && grid.cells.compactMap { $0 }.count == 29, "leap month")
        let march = cal.date(from: DateComponents(year: 2024, month: 3, day: 11))!
        let week = MoodRange.week.interval(today: march, calendar: cal)
        try AcceptanceReview.check(week.duration == 167 * 3600, "calendar day across DST")
        moods.selectDay(february)
        moods.setCustomRange(from: february, through: february)
        try await AppVerification.until { moods.snapshot?.stats.count == 0 && moods.snapshot?.selected.isEmpty == true }
        try AcceptanceReview.check(moods.snapshot?.recent.count == 2, "recent incorrectly filtered")
        for index in 1...14 {
            moods.moveMonth(-1)
            moods.range = index.isMultiple(of: 2) ? .year : .week
        }
        moods.disappear()
        moods.appear()
        try await AppVerification.until { moods.displayedRequest == moods.request }
        try AcceptanceReview.check(moods.request.selectedDay == moods.request.today && moods.range == .year,
                                   "stale calendar selection on return or lost Insights range")
        moods.range = .month
        moods.goToday()
        try await AppVerification.until { moods.snapshot?.stats.count == 2 }
    }
}
#endif
