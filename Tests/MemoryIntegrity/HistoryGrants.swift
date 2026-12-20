import Foundation

extension JournalStore {
    func migratedHistory() throws {
        let settings = try memorySettings()
        try check(scalar("PRAGMA user_version") == "10")
        try check(settings.enabled && !settings.paused && settings.hasLegacyLinks && !settings.allowHistory)
        try check(settings.epoch == 1 && settings.blockedTerms == ["hidden"])
        try check(scalar("SELECT count(*) FROM entry_analysis_jobs") == "0")
        try check(scalar("SELECT sum(analysis_live) FROM entries") == "0")
        try check(scalar("SELECT count(*) FROM memory_jobs") == "0")
        try check(scalar("SELECT count(*) FROM memory_source_veto") == "1")
        try check(scalar("SELECT count(*) FROM memory_records") == "3")
        try check(items("Route").first?.lastEdit == .correct)
        try check(memoryContext(query: "Route", limit: 1).first?.corrected == true)
        try check(items("Explicit").first?.sources.first?.manualSelection == true)
        try check(items("Broad").isEmpty && memoryContext(query: "selection", limit: 3).isEmpty)
        try check(sources("Paused").isEmpty && list(query: "Paused", offset: 0, limit: 3).count == 3)
        let live = try sources("picnic")[0]
        let review = try loadReview(id: live.id)
        try check(review.generated != nil && review.organization == "Handwritten summary")
        try check(review.feelings.count == 2 && review.feelings.contains { $0.state == "dismissed" })
        try check(feelingHistory().map(\.label) == ["Rested"])
        try check(scalar("SELECT count(*) FROM mood_logs") == "1")
        try check(reminderState().tasks.first?.title == "Pack lunch")
        let speech = try claim()!
        try check(Data(contentsOf: speech.audio) == Data("fixture-only".utf8))
        try complete(speech, text: "Paused recording")
        try check(entry(id: speech.id)?.original == "Paused recording" && !queueMemoryJob(sourceID: speech.id))
        try check(scalar("SELECT count(*) FROM entry_analysis_jobs") == "0")
    }

    func verifyRegrant() throws {
        try rebuildMemoryIndex()
        try check(sources("Paused").isEmpty && memoryContext(query: "selection", limit: 3).isEmpty)
        try applyMemory(.permissions(allowHistory: true, epoch: memorySettings().epoch))
        try check(sources("Paused").count == 4 && memoryContext(query: "selection", limit: 3).count == 2)
        try check(sources("hidden").isEmpty && sources("invisible").isEmpty)
        try check(!queueMemoryJob(sourceID: capture("Route unverified")))
        try check(queueMemoryJob(sourceID: sources("daisy")[0].id))
        try check(scalar("PRAGMA integrity_check") == "ok")
        try check(rows("PRAGMA foreign_key_check", [], { _ in true }).isEmpty)
        print("PASS populated v6 upgrade, historical revocation, live evidence, manual links, leases and no backfill")
    }

    static func testHistoryGrants(_ root: URL) throws {
        for pause in [true, false] {
            let folder = root.appendingPathComponent(pause ? "paused" : "disabled")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            try JournalStore(root: folder).captureAcrossTransition(folder, pause: pause)
            try JournalStore(root: folder).verifyAfterResume()
            try JournalStore(root: folder).verifyAfterRenewal()
            let deferred = UUID()
            let ticket = try JournalStore(root: folder).suspendBeforeClosing(deferred, pause: pause)
            try JournalStore(root: folder).resumeAfterOpening(deferred, ticket: ticket, pause: pause)
        }
        print("PASS existing grants across pause and disable, deferred drafts, recordings, transcription, reopen and reset")
    }

    private func suspendBeforeClosing(_ id: UUID, pause: Bool) throws -> MemoryCapture {
        let ticket = try memoryCapture(id: id)
        try applyMemory(.permissions(enabled: pause, paused: pause, epoch: memorySettings().epoch))
        _ = try capture("Remount before")
        return ticket
    }

    private func resumeAfterOpening(_ id: UUID, ticket: MemoryCapture, pause: Bool) throws {
        let settings = try memorySettings()
        try check(settings.allowHistory && settings.paused == pause && settings.enabled == pause)
        _ = try capture("Remount after")
        try applyMemory(.permissions(enabled: true, paused: false, epoch: settings.epoch))
        try saveText(id: id, text: "Remount draft", capture: ticket)
        try check(sources("Remount").isEmpty && list(query: "Remount", offset: 0, limit: 5).count == 3)
        try check(!queueMemoryJob(sourceID: id))
    }

    private func captureAcrossTransition(_ folder: URL, pause: Bool) throws {
        let epoch = try memorySettings().epoch
        _ = try capture("Previously authorized")
        try applyMemory(.permissions(enabled: true, allowHistory: true, epoch: epoch))
        let live = try capture("Always live")
        let edited = try capture("Eligible before editing")
        let changed = try capture("Eligible draft")
        let staleEdit = try memoryCapture(id: changed)
        try check(queueMemoryJob(sourceID: live))
        let work = try beginMemoryJob()!
        let activeDraft = UUID(), activeVoice = UUID()
        let draftTicket = try memoryCapture(id: activeDraft)
        let voiceTicket = try memoryCapture(id: activeVoice)
        try applyMemory(.permissions(enabled: pause, paused: pause, epoch: epoch))
        try check(memorySettings().allowHistory)
        try update(id: edited, text: "Restricted wording")
        let text = try capture("Protected text")
        let delayed = UUID(), delayedVoice = UUID(), pending = UUID()
        let delayedTicket = try memoryCapture(id: delayed)
        let delayedVoiceTicket = try memoryCapture(id: delayedVoice)
        func stage(_ id: UUID, _ ticket: MemoryCapture?) throws {
            let audio = folder.appendingPathComponent("Staging/fiction.wav")
            try Data("fixture-only".utf8).write(to: audio)
            try saveAudio(id: id, staged: audio, transcribe: true, recordedAt: .distantFuture, capture: ticket)
        }
        try stage(pending, memoryCapture(id: pending))
        try check(claim()?.id == pending)
        try check(sources("Protected").isEmpty)
        try applyMemory(.permissions(enabled: true, paused: false, allowHistory: true, epoch: epoch))
        try update(id: changed, text: "Restricted stale draft", capture: staleEdit)
        try check(sources("Restricted").isEmpty && !queueMemoryJob(sourceID: edited) && !queueMemoryJob(sourceID: changed))
        try check(!completeMemoryJob(work))
        try update(id: text, text: "Protected revised")
        try run("UPDATE entries SET created=? WHERE id=?", [.date(.distantPast), .uuid(text)])
        try saveText(id: delayed, text: "Protected delayed", capture: delayedTicket)
        try saveText(id: activeDraft, text: "Protected spanning", capture: draftTicket)
        try stage(activeVoice, voiceTicket)
        try stage(delayedVoice, delayedVoiceTicket)
        try stage(UUID(), nil)
        try run("INSERT INTO entries(id,created,text,original,kind,status) VALUES(?,?,?,?,'text','none')",
                [.uuid(UUID()), .date(Date()), .text("Protected import"), .text("Protected import")])
        try check(sources("Protected").isEmpty && !queueMemoryJob(sourceID: text))
        try create("Mixed record", manualHistorySources(query: "revised", offset: 0, limit: 1) + sources("live"))
        try check(items("Mixed").first?.sources.count == 2 && memoryContext(query: "Mixed", limit: 1).isEmpty)
    }

    private func verifyAfterResume() throws {
        let epoch = try memorySettings().epoch
        try check(memorySettings().allowHistory && sources("Previously").count == 1 && sources("live").count == 1)
        for index in 0..<4 {
            try complete(claim()!, text: "Protected recording \(index)")
        }
        try check(claim() == nil)
        try rebuildMemoryIndex()
        let journal = try list(query: "Protected", offset: 0, limit: 20)
        try check(journal.count == 8 && sources("Protected").isEmpty)
        for entry in journal { try check(!queueMemoryJob(sourceID: entry.id)) }
        try check(items("Mixed").count == 1 && memoryContext(query: "Mixed", limit: 1).isEmpty)
        try check(queueMemoryJob(sourceID: capture("Resumed capture")))
        let pending = UUID(), ticket = try memoryCapture(id: pending)
        try applyMemory(.permissions(allowHistory: false, epoch: epoch))
        try check(sources("Previously").isEmpty && sources("Protected").isEmpty)
        try applyMemory(.permissions(allowHistory: true, epoch: epoch))
        try saveText(id: pending, text: "Protected late", capture: ticket)
        try check(!queueMemoryJob(sourceID: pending) && sources("late").isEmpty)
        try check(memoryContext(query: "Mixed", limit: 1).first?.sources.count == 2)
    }

    private func verifyAfterRenewal() throws {
        try check(sources("Protected").count == 8 && sources("late").isEmpty)
        try check(memoryContext(query: "Mixed", limit: 1).first?.sources.count == 2)
        try check(queueMemoryJob(sourceID: sources("delayed")[0].id))
        let stale = try beginMemoryJob()!
        try applyMemory(.reset)
        try check(!completeMemoryJob(stale) && sources().isEmpty && items().isEmpty)
        try check(list(query: "Protected", offset: 0, limit: 20).count == 9)
        try applyMemory(.permissions(allowHistory: true, epoch: memorySettings().epoch))
        try check(sources("Protected").count == 9 && sources("Resumed").count == 1)
    }
}
