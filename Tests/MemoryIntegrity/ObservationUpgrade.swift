import Foundation

extension JournalStore {
    private func observations() throws -> [MoodRecord] {
        try moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 50)
    }

    func migratedV7() throws {
        try check(scalar("PRAGMA user_version") == "10")
        let settings = try memorySettings()
        try check(settings.enabled && !settings.paused && settings.allowHistory && settings.blockedTerms == ["courtyard"])
        try check(sources("canal").count == 1 && sources("orchid").isEmpty)
        try check(sources("courtyard").isEmpty && sources("island").isEmpty)
        try check(items("selection").first?.sources.first?.manualSelection == true)
        try check(memoryContext(query: "selection", limit: 1).isEmpty)
        try check(items("Corrected").first?.corrected == true)
        try check(scalar("SELECT count(*) FROM memory_source_veto") == "1")
        try check(scalar("SELECT count(*) FROM memory_suppressions") == "2")
        try check(!queueMemoryJob(sourceID: sources("Lantern")[0].id))
        try check(scalar("SELECT count(*) FROM entry_analysis_jobs") == "1")
        let pending = try nextAnalysis()!
        try check(pending.entry.text == "I am grateful.")
        try check(beginMemoryJob()?.source.id == pending.entry.id)

        let original = try observations()
        try check(original.count == 4)
        try check(original.first { $0.labels == ["Bright"] }?.provenance == .manual)
        try check(original.first { $0.labels == ["happy"] }?.provenance == .inferred)
        try check(original.first { $0.labels == ["relieved"] }?.provenance == .confirmed)
        try check(original.first { $0.labels == ["Rested"] }?.provenance == .corrected)
        try check(scalar("SELECT count(*) FROM review_feelings WHERE state='dismissed'") == "1")
        try check(processAnalysis(pending))
        try check(nextAnalysis() == nil)
        let direct = try observations().first { $0.entryID == pending.entry.id }
        try check(direct?.provenance == .selfReported && direct?.isInferred == true)

        let tasks = try reminderState().tasks
        func task(_ title: String) -> JournalTask? { tasks.first { $0.title == title } }
        try check(tasks.count == 8 && task("call Kim") == nil)
        try check(task("Manual task")?.automatic == false && task("Manual task")?.alert == true)
        try check(task("call Leo")?.isDone == true)
        try check(task("call Alex")?.alert == false && task("call Maya")?.alert == false)
        try check(task("call Zoe")?.alert == true)
        try check(task("call Jules")?.alert == false)
        try check(task("My revision")?.alert == true)
        try check(task("My revision")?.due == task("Manual task")?.due.addingTimeInterval(3_600))
        try check(scalar("SELECT count(*) FROM declined_tasks") == "2")
        let corrected = task("call Noah")!
        let source = try entry(id: corrected.entryID!)!
        try check(corrected.alert && corrected.source == source.text)
        try check(source.reviewCalendar.component(.hour, from: corrected.due) == 16)
        try check(!queueMemoryJob(sourceID: capture("Obsolete route")))
    }

    func verifyV8Reopen() throws {
        try check(scalar("SELECT count(*) FROM task_lifecycle WHERE action='rescheduled'") == "2")
        let direct = try observations().first { $0.provenance == .selfReported }!
        try check(direct.labels == ["grateful"])
        _ = try updateFeeling(entryID: direct.entryID!, id: direct.id.uuidString, label: "Grateful", state: "confirmed")
        try check(observations().first { $0.id == direct.id }?.provenance == .confirmed)
        _ = try updateFeeling(entryID: direct.entryID!, id: direct.id.uuidString, label: "Quiet", state: "confirmed")
        try check(observations().first { $0.id == direct.id }?.provenance == .corrected)
        _ = try updateFeeling(entryID: direct.entryID!, id: direct.id.uuidString, label: "Quiet", state: "dismissed")
        try update(id: direct.entryID!, text: "I am grateful. Still here.")
        while let job = try nextAnalysis() { try check(commitAnalysis(job, job.run())) }
        try check(observations().allSatisfy { $0.entryID != direct.entryID })

        // Exact quoted words cannot authorize a withdrawn alert, a different
        // time, another person's mood or an action from an altered time zone.
        let withdrawal = "Remind me tomorrow at 11 AM to call Theo."
        let id = try capture(withdrawal + " Forget it, I already did. Erin felt happy.")
        let job = try nextAnalysis()!
        var proposal = try job.run()
        proposal.tasks = [EntryTaskCandidate(title: "call Theo", quote: withdrawal,
                                              due: .distantFuture, dateOnly: false, notify: true)]
        proposal.feelings = [FeelingCandidate(label: "happy", quote: "Erin felt happy.")]
        try check(commitAnalysis(job, proposal))
        try check(reminderState().tasks.allSatisfy { $0.entryID != id })
        try check(observations().allSatisfy { $0.entryID != id })

        let original = "I finished the invoice. A green door."
        let prose = try capture(original)
        let readingJob = try nextAnalysis()!
        let native = try readingJob.run()
        try check(native.completions.count == 1 && native.feelings.isEmpty && native.tasks.isEmpty)
        var invented = native
        invented.reading = "I sold the house."
        invented.completions += native.completions + ["A green door.", "I sold the house."]
        try check(commitAnalysis(readingJob, invented))
        let preserved = try entry(id: prose)!
        try check(preserved.original == original && preserved.reading == native.reading && preserved.completedCount == 1)

        let single = "Remind me tomorrow at 10 AM to call Lou."
        let slots = try capture(single + " Remind me tomorrow at 2 PM to call Lou.")
        let valid = try nextAnalysis()!
        var forged = try valid.run()
        forged.tasks[0].due = .distantFuture
        try run("UPDATE entries SET creation_zone=NULL WHERE id=?", [.uuid(slots)])
        try check(!commitAnalysis(valid, forged))
        try run("UPDATE entries SET creation_zone=? WHERE id=?", [.text(valid.entry.creationZoneID!), .uuid(slots)])
        try check(commitAnalysis(valid, forged))
        try check(reminderState().tasks.filter { $0.entryID == slots }.count == 1)
        try check(reminderState().tasks.allSatisfy { $0.due != .distantFuture })
        try update(id: slots, text: valid.entry.text + " A note.")
        let both = try nextAnalysis()!
        try check(commitAnalysis(both, both.run()))
        let pair = try reminderState().tasks.filter { $0.entryID == slots }
        try check(pair.count == 2)
        try check(cancelReminder(id: pair[0].id))
        try update(id: slots, text: single)
        let one = try nextAnalysis()!
        try check(commitAnalysis(one, one.run()))
        try check(reminderState().tasks.allSatisfy { $0.entryID != slots })
        try check(scalar("PRAGMA integrity_check") == "ok")
        try check(rows("PRAGMA foreign_key_check", [], { _ in true }).isEmpty)
        print("PASS populated v7 upgrade, consent, decisions, alert repair, native gate, Moodlet provenance and reopen")
    }
}
