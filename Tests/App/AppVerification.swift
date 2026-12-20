#if HUSHMIND_QA
import AppKit
import SQLite3
import AVFoundation
import UserNotifications
import Foundation

/// Runs only in an explicitly instrumented build with a separate bundle identifier and vault.
@MainActor
enum AppVerification {
    private static var started = false
    struct Failure: LocalizedError {
        let detail: String
        var errorDescription: String? { detail }
        init(_ detail: String) { self.detail = detail }
    }

    static func watchForJournal(_ session: JournalSession) {
        Task {
            do {
                try await until({ started }, seconds: 15)
            } catch {
                guard !started else { return }
                started = true
                print("QA journal scene did not appear")
                if await session.shutdown() { _exit(EXIT_FAILURE) }
                NSApp.terminate(nil)
            }
        }
    }

    static func start(session s: JournalSession, theme: JournalTheme, recorder: RecorderPanelController) {
        let env = ProcessInfo.processInfo.environment
        guard !started, let path = env["HUSHMIND_QA_DIR"], let phase = env["HUSHMIND_QA_PHASE"] else { return }
        started = true
        let folder = URL(fileURLWithPath: path)
        var metrics: [String: String] = [:]
        Task {
            do {
                try await until({ s.ready || (!s.opening && s.message != nil) })
                guard s.ready else { throw Failure(s.message ?? "vault did not open") }
                if phase == "pictures" {
                    for note in [
                        "Took the long way home. The bakery on Birch Street had its windows open, and for once I left my headphones in my pocket.",
                        "Maya and I finished the first page of the field guide. We left room in the margins for things we might see next week.",
                        "I nearly skipped the garden this morning. Sat by the pond for ten minutes and watched a kingfisher return to the same branch."
                    ] { guard await s.saveText(note) else { throw Failure("fictional entry save") } }
                }
                let startTime = Double(env["HUSHMIND_QA_STARTED"] ?? "") ?? Date().timeIntervalSince1970
                metrics["vault_ready_ms"] = String(format: "%.1f", (Date().timeIntervalSince1970-startTime)*1000)
                try await until({ !s.entries.isEmpty })
                metrics["first_rows_ms"] = String(format: "%.1f", (Date().timeIntervalSince1970-startTime)*1000)
                // Deliver one complete AppKit display pass with the loaded rows.
                NSApp.windows.first(where: { $0.title == "Hushmind Lab" })?.displayIfNeeded()
                recorder.show(session: s, theme: theme)
                try await until({ NSApp.windows.contains { $0.title == "Quick Capture" && $0.isVisible } })
                NSApp.windows.first(where: { $0.title == "Quick Capture" })?.orderOut(nil)
                metrics["launch_to_rows_and_recorder_ms"] = String(format: "%.1f", (Date().timeIntervalSince1970-startTime)*1000)
                metrics["global_shortcut_registered"] = String(recorder.hasShortcut)
                metrics["microphone_authorization"] = String(AVCaptureDevice.authorizationStatus(for: .audio).rawValue)
                switch phase {
                case "automaticSeed", "automaticReopen", "automaticCheck":
                    guard let store = s.qaMemoryStore, let path = env["HUSHMIND_QA_REVIEW_WAV"] else { throw Failure("automation setup") }
                    let note = "I felt calm. Remind me tomorrow at 5 PM to call Maya. Make that 4 PM instead."
                    let repair = "I need to bring eight forks to the picnic on Sunday. No, hang on, they asked me for eight spoons, not forks. I'll bring eight spoons."
                    let cancelled = "Remind me tomorrow at 3 PM to check the printer. I'm good now, don't remind me."
                    let imagined = "I finished the project in my head, but I haven't even started it yet."
                    let milestone = "I finally graduated!"
                    let ramble = "i walked down to the lake i saw two ducks anyway i went home"
                    guard try store.memorySettings().blockedTerms.contains("reserved phrase"),
                          try store.reminderState().tasks.contains(where: { $0.title == "Check the lamps" }),
                          try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 30)
                            .contains(where: { $0.note == "A fictional day." }),
                          s.entries.contains(where: { $0.original == "An afternoon at the lighthouse." })
                    else { throw Failure("Build 15 preservation") }
                    metrics["build15_upgrade"] = "passed"
                    if phase == "automaticSeed" {
                        try store.applyMemory(.permissions(enabled: true, epoch: store.memorySettings().epoch))
                        let project = UUID(), skill = UUID()
                        s.setProcessingPaused(true)
                        guard await s.saveText(note), await s.saveText(repair),
                              await s.saveText(ramble), await s.saveText("I feel like everything is piling up."),
                              await s.saveText(cancelled), await s.saveText(imagined), await s.saveText(milestone),
                              await s.saveText("I started Cedar.", id: project, capture: s.beginCapture(project)),
                              await s.saveText("I learned Swift while working on cedar. Maybe I will rest tomorrow.", id: skill, capture: s.beginCapture(skill)),
                              try await s.saveFixture(URL(fileURLWithPath: path), transcribe: true),
                              try await s.saveFixture(folder.appendingPathComponent("degree.wav"), transcribe: true),
                              try store.nextAnalysis()?.entry.text == note else { throw Failure("pending work lost") }
                        metrics["typed_and_voice_queued"] = "passed"
                    } else {
                        s.setProcessingPaused(false)
                        try await until({
                            s.entries.filter { $0.kind == "voice" && $0.status == "done" && !$0.original.isEmpty }.count == 2 &&
                            s.reminders.tasks.contains { $0.automatic && $0.source.contains("Maya") && $0.alert }
                        }, seconds: 90)
                        try await until { (try? store.nextAnalysis()) == nil }
                        await s.reminders.refresh()
                        let inferred = try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 30)
                        guard s.entries.first(where: { $0.original == ramble })?.reading ==
                                "I walked down to the lake. I saw two ducks.\n\nAnyway, I went home.",
                              inferred.contains(where: { $0.labels == ["overwhelmed"] && $0.provenance == .inferred })
                        else { throw Failure("organized reading or indirect mood") }
                        metrics["reading_and_indirect_mood"] = "passed"
                        guard let typed = s.entries.first(where: { $0.original == note }),
                              let voice = s.entries.first(where: { $0.kind == "voice" && $0.original.localizedCaseInsensitiveContains("happy") }),
                              let degree = s.entries.first(where: { $0.kind == "voice" && $0.original.localizedCaseInsensitiveContains("graduated") }),
                              s.reminders.tasks.filter({ $0.entryID == typed.id }).count == 1,
                              inferred.contains(where: { $0.entryID == typed.id && $0.provenance == .selfReported }),
                              let alert = s.reminders.tasks.first(where: { $0.entryID == typed.id }),
                              alert.alert, typed.reviewCalendar.component(.hour, from: alert.due) == 16,
                              alert.source.contains("4 PM") else { throw Failure("typed analysis lost") }
                        guard let fixed = s.entries.first(where: { $0.original == repair }) else {
                            throw Failure("missing corrected commitment")
                        }
                        let revised = s.reminders.tasks.filter { $0.entryID == fixed.id }
                        guard revised.count == 1, let item = revised.first, item.automatic, !item.alert,
                              item.title == "bring eight spoons", item.dueKind == "date",
                              fixed.reviewCalendar.component(.weekday, from: item.due) == 1,
                              item.source.contains("Sunday"), item.source.contains("spoons") else {
                            throw Failure("incorrect replacement or day")
                        }
                        metrics["silent_object_and_date_repair"] = "passed"
                        guard let withdrawn = s.entries.first(where: { $0.original == cancelled }),
                              !s.reminders.tasks.contains(where: { $0.entryID == withdrawn.id }),
                              s.entries.first(where: { $0.original == imagined })?.completedCount == 0,
                              s.entries.first(where: { $0.original == milestone })?.completedCount == 1 else {
                            throw Failure("cancellation or completion evidence failed")
                        }
                        metrics["withdrawn_alert_and_completed_counts"] = "passed"
                        let voiceTasks = s.reminders.tasks.filter { $0.entryID == voice.id }
                        metrics["voice_inferred_moods"] = String(inferred.filter { $0.entryID == voice.id && $0.isInferred }.count)
                        metrics["voice_tasks"] = String(voiceTasks.count)
                        metrics["voice_explicit_alerts"] = String(voiceTasks.filter(\.alert).count)
                        guard voiceTasks.count == 1 && voiceTasks.allSatisfy({ voice.original.contains($0.source) && $0.alert })
                            else { throw Failure("synthetic speech reminder") }
                        let observations = try store.progressEvents()
                        guard let project = observations.first(where: { $0.kind == .started }),
                              observations.count == 3, observations.allSatisfy({ !$0.confirmed }),
                              observations.contains(where: { $0.source == degree.id && $0.kind == .completed }),
                              try store.progressEvents(relatedTo: project.id).map(\.kind) == [.learned],
                              try store.memoryContext(query: "", limit: 10).isEmpty else {
                            throw Failure("progress provenance or relationship")
                        }
                        let anchor = Calendar.current.startOfDay(for: Date())
                        let week = try store.progressPeriod(from: anchor.addingTimeInterval(-86400),
                            until: anchor.addingTimeInterval(2 * 86400), calendar: .current)
                        guard week.achievements.count == 3, week.confirmedAchievements.isEmpty else {
                            throw Failure("tentative progress boundary")
                        }
                        let policy = WeeklyPolicy(optedIn: true, quietStart: 1, quietEnd: 2)
                        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: anchor)!
                        guard try store.fictionalWeek(at: noon, calendar: .current) != nil,
                              try store.weeklyCandidate(at: noon, calendar: .current, history: WeeklyHistory(), policy: policy) == nil
                        else { throw Failure("weekly provisional boundary") }
                        metrics["fictional_week_only"] = "passed"
                        metrics["mixed_case_project_and_tentative_period"] = "passed"
                        metrics["two_related_written_and_one_voice_observation"] = "passed"
                        if phase == "automaticCheck" {
                            let permissions = await UNUserNotificationCenter.current().notificationSettings()
                            metrics["qa_notification_authorized"] = String(permissions.authorizationStatus == .authorized && permissions.alertSetting == .enabled)
                            try await ReviewPictures.absent("journal.page.memory")
                            try await ReviewPictures.press("journal.settings")
                            try await ReviewPictures.captureBoth("memory-settings", showing: "settings.weekly", theme: theme, folder: folder)
                            try await ReviewPictures.press("settings.memory")
                            try await ReviewPictures.captureBoth("memory-manager", showing: "memory.heading", theme: theme, folder: folder)
                            try await ReviewPictures.key(3, text: "f", at: "memory.search", flags: .command)
                            try await ReviewPictures.press("memory.privacy")
                            try await ReviewPictures.require("memory.privacyHeading")
                            try await ReviewPictures.press("memory.privacyDone")
                            try await ReviewPictures.absent("memory.privacyDone")
                            try await ReviewPictures.press("settings.memory.done")
                            try await ReviewPictures.absent("memory.heading")
                            metrics["settings_and_memory"] = "passed"
                            try store.applyMemory(.exclude(project.source))
                            guard try store.progressEvents(relatedTo: project.id).isEmpty,
                                  try store.progressEvents().count == 2 else { throw Failure("stale project link") }
                            let testID = UUID()
                            guard await s.saveText("I finished my scarf.", id: testID, capture: s.beginCapture(testID))
                            else { throw Failure("weekly fixture") }
                            try await until { (try? store.nextAnalysis()) == nil }
                            var calendar = Calendar.current
                            calendar.firstWeekday = (calendar.component(.weekday, from: noon) + 2) % 7 + 1
                            let checkIn = calendar.date(byAdding: .day, value: 1, to: noon)!
                            try store.setWeekly(WeeklyOptions(enabled: true, reports: true))
                            let claim = try store.weeklyUpdate(at: checkIn, calendar: calendar, allowed: true)
                            guard claim.send, let token = claim.token,
                                  try store.weeklyUpdate(at: checkIn, calendar: calendar, allowed: true, opening: token)
                                    .reflection?.contains("finished your scarf") == true
                            else { throw Failure("weekly selection in vault") }
                            metrics["weekly_simulated_time_and_permission"] = "passed"
                            try store.applyMemory(.reset)
                            guard try !store.weeklyUpdate(at: checkIn, calendar: calendar, allowed: true, opening: token).options.enabled
                            else { throw Failure("weekly reset") }
                            guard try store.fictionalWeek(at: noon, calendar: .current) == nil,
                                  try store.progressEvents().isEmpty,
                                  try store.entry(id: voice.id)?.original == voice.original,
                                  try store.reminderState().tasks.contains(where: { $0.id == alert.id }),
                                  try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 30)
                                    .contains(where: { $0.entryID == typed.id }) else { throw Failure("reset boundary") }
                            metrics["exclusion_and_reset"] = "passed"
                        }
                        metrics["durable_automatic_processing"] = "passed"
                    }
                case "memory", "memoryReopen":
                    guard !recorder.hasShortcut, Bundle.main.bundleIdentifier == "app.hushmind.lab.qa",
                          !ScheduledReminder.owns("hushmind.journal.daily"),
                          !ScheduledReminder.owns("hushmind.task." + UUID().uuidString),
                          let store = s.qaMemoryStore,
                          URL(fileURLWithPath: String(cString: sqlite3_db_filename(store.db, "main")))
                            .resolvingSymlinksInPath().path == folder.appendingPathComponent("Vault/Open/Journal.sqlite3")
                            .resolvingSymlinksInPath().path else { throw Failure("Lab isolation failure") }
                    metrics["isolated_storage_notifications_shortcut"] = "passed"
                    try await MemoryAcceptance.run(session: s, theme: theme, folder: folder)
                    metrics["memory_ui"] = "passed"
                case "moodLoad":
                    let result = try await MoodAcceptance.measure(session: s)
                    metrics.merge(result) { _, new in new }
                case "moodUpgrade", "moodReopen", "moodPictures":
                    let result = try await MoodAcceptance.run(session: s, phase: phase, theme: theme, folder: folder)
                    metrics.merge(result) { _, new in new }
                case "reviewUpgrade", "reviewReopen":
                    let result = try await AcceptanceReview.run(session: s, reopen: phase == "reviewReopen")
                    metrics.merge(result) { _, new in new }
                case "reviewVoice":
                    guard let wav = env["HUSHMIND_QA_REVIEW_WAV"] else { throw Failure("missing fictional review audio") }
                    metrics.merge(try await AcceptanceReview.reviewSpeech(session: s, wav: URL(fileURLWithPath: wav))) { _, new in new }
                case "reviewPictures":
                    try await ReviewPictures.run(session: s, theme: theme, folder: folder)
                case "seed":
                    s.setProcessingPaused(true)
                    theme.appearance = .dark; theme.accent = .moss
                    guard await s.saveText("Fictional field note. A kestrel landed on the garden gate.") else { throw Failure("typed save") }
                    guard let wav = env["HUSHMIND_QA_WAV"] else { throw Failure("missing wave fixture") }
                    let start = Date()
                    guard try await s.saveFixture(URL(fileURLWithPath: wav), transcribe: true) else { throw Failure("voice save") }
                    metrics["voice_save_ms_including_fixture_copy"] = String(format: "%.2f", Date().timeIntervalSince(start)*1000)
                    try await until({ s.entries.contains { $0.status == "pending" && $0.hasAudio } })
                    metrics["saved_while_paused"] = "true"
                case "resume":
                    guard theme.appearance == .dark && theme.accent == .moss && s.processingPaused else { throw Failure("saved preferences") }
                    guard let id = s.entries.first(where: { $0.status == "pending" })?.id, let bundled = s.modelURL else {
                        throw Failure("pending job or bundled model missing")
                    }
                    // Exercise failure with a real incompatible model, then retry the same row.
                    let invalid = folder.appendingPathComponent("invalid-test-model.bin")
                    try Data("fixture".utf8).write(to: invalid)
                    s.chooseModel(invalid); s.setProcessingPaused(false)
                    try await until({ s.entries.contains { $0.id == id && $0.status == "failed" && $0.hasAudio } })
                    let failed = s.entries.first { $0.id == id }!
                    s.chooseModel(bundled)
                    s.retry(failed)
                    try await until({ s.entries.contains { $0.id == id && $0.status == "done" } }, seconds: 180)
                    let entry = s.entries.first { $0.id == id }!
                    guard entry.original.lowercased().contains("country") else { throw Failure("unexpected JFK transcript") }
                    s.query = "country"
                    try await until({ s.entries.count == 1 && s.entries[0].id == id })
                    guard await s.update(entry, text: "A fictional transcript correction about a kingfisher.") else { throw Failure("edit failed") }
                    s.query = "kingfisher"
                    try await until({ s.entries.count == 1 && s.entries[0].text.contains("kingfisher") })
                    guard s.entries[0].original == entry.original, s.entries[0].hasAudio else { throw Failure("original or audio lost") }
                    metrics["failed_retry_search_edit"] = "passed"
                    s.setRetention(0)
                    try await until({
                        s.refresh()
                        return s.entries.first?.hasAudio == false
                    }, interval: 0.1)
                    metrics["retention_source_preserved"] = String(s.entries.first?.original == entry.original)
                    s.setRetention(30)
                    s.query = "kestrel"
                    try await until({ s.entries.count == 1 && s.entries[0].kind == "text" })
                    metrics["typed_entry_survived"] = "true"
                case "microphone":
                    NSApp.activate(ignoringOtherApps: true)
                    // macOS owns this prompt. Audio capture begins only after explicit permission.
                    if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                        AVCaptureDevice.requestAccess(for: .audio) { _ in }
                        try await until({ AVCaptureDevice.authorizationStatus(for: .audio) != .notDetermined }, seconds: 75)
                    }
                    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
                        throw Failure("macOS microphone permission was not granted")
                    }
                    recorder.show(session: s, theme: theme)
                    await s.startRecording()
                    guard s.captureState == .recording else { throw Failure(s.message ?? "no audio input") }
                    try await Task.sleep(for: .seconds(1))
                    s.togglePause()
                    guard s.captureState == .paused else { throw Failure("microphone did not pause") }
                    s.togglePause()
                    guard s.captureState == .recording else { throw Failure("microphone did not resume") }
                    try await Task.sleep(for: .seconds(1))
                    guard await s.saveRecording(transcribe: false) else { throw Failure("microphone save failed") }
                    try await until({ s.entries.contains { $0.kind == "voice" && $0.status == "none" && $0.hasAudio } })
                    let captured = s.entries.first { $0.kind == "voice" && $0.hasAudio }!
                    s.delete(captured)
                    try await until({ !s.entries.contains { $0.id == captured.id } })
                    metrics["microphone_record_pause_resume_save_delete"] = "passed"
                case "interrupt":
                    guard await s.saveText("Fictional interrupted session recovery marker.") else { throw Failure("interrupted save") }
                case "recoverMount":
                    s.query = "interrupted session recovery"
                    try await until({ s.entries.count == 1 && s.entries[0].text.contains("recovery marker") })
                    metrics["reattached_after_process_exit"] = "true"
                case "pictures":
                    if recorder.hasShortcut && CGPreflightPostEventAccess() {
                        NSApp.deactivate()
                        try await Task.sleep(for: .milliseconds(180))
                        let outside = NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier
                        for down in [true, false] {
                            let event = CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: down)
                            event?.flags = [.maskControl, .maskAlternate]
                            event?.post(tap: .cghidEventTap)
                        }
                        try await until({ NSApp.windows.contains { $0.title == "Quick Capture" && $0.isVisible } }, seconds: 3)
                        metrics["global_shortcut_opened_from_other_app"] = String(outside)
                        NSApp.windows.first(where: { $0.title == "Quick Capture" })?.orderOut(nil)
                    }
                    NSApp.activate(ignoringOtherApps: true)
                    for appearance in [JournalAppearance.light, .dark] {
                        theme.appearance = appearance
                        theme.accent = .iris
                        NSApp.windows.first(where: { $0.title == "Hushmind Lab" })?.makeKeyAndOrderFront(nil)
                        try await WindowPictures.capture("Hushmind Lab", at: folder.appendingPathComponent("journal-" + appearance.rawValue + ".png"))
                        recorder.show(session: s, theme: theme)
                        try await WindowPictures.capture("Quick Capture", at: folder.appendingPathComponent("recorder-" + appearance.rawValue + ".png"))
                        NSApp.windows.first(where: { $0.title == "Quick Capture" })?.orderOut(nil)
                    }
                case "load", "memoryLoad", "densityLoad":
                    guard let input = env["HUSHMIND_QA_LONG_WAV"] else { throw Failure("missing load fixture") }
                    let result = try await SwiftUILoad.run(session: s, recorder: recorder, theme: theme, wav: URL(fileURLWithPath: input))
                    metrics.merge(result) { _, updated in updated }
                case "loadReopen":
                    try await SwiftUILoad.verifySearch(s)
                    metrics["load_filtered_search_verified"] = "true"
                case "scale":
                    s.query = "journalcase049999"
                    try await until({ s.entries.count == 1 && s.entries[0].text.contains("journalcase049999") })
                    metrics["fixture_query"] = "passed"
                default: throw Failure("unknown phase")
                }
                metrics["result"] = "passed"
            } catch {
                metrics["result"] = "failed"
                metrics["error"] = error.localizedDescription
                metrics["notice_present"] = String(s.message != nil)
                metrics["save_state"] = SwiftUILoad.saveState
                metrics["last_control"] = ReviewPictures.lastControl
                metrics["sheet_depth"] = String(NSApp.windows.filter { $0.isVisible && $0.isSheet }.count)
                metrics["has_editor"] = String(NSApp.windows.contains { $0.isVisible && $0.firstResponder is NSTextView })
            }
            let report = folder.appendingPathComponent(phase + ".json")
            try? JSONSerialization.data(withJSONObject: metrics, options: [.prettyPrinted, .sortedKeys]).write(to: report, options: .atomic)
            if phase == "interrupt" && metrics["result"] == "passed" { _exit(0) }
            // A failed screenshot may leave AppKit in a sheet transition.
            // Seal the disposable vault before exiting that failed QA host.
            if metrics["result"] == "failed", await s.shutdown() { _exit(EXIT_FAILURE) }
            NSApp.terminate(nil)
        }
    }

    static func until(_ condition: () -> Bool, seconds: TimeInterval = 30, interval: TimeInterval = 0.015, file: StaticString = #fileID, line: UInt = #line) async throws {
        let end = ContinuousClock.now + .seconds(seconds)
        while !condition() {
            guard ContinuousClock.now < end else { throw Failure("timed out waiting at \(file):\(line)") }
            try await Task.sleep(for: .seconds(interval))
        }
    }
}
#endif
