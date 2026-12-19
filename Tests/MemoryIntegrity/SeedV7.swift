import Foundation

/// Compiled with build 8. Exercise its actual misinterpretation of corrections
/// and withdrawals, the history stamp, quote suppression and unfinished work.
@main struct SeedV7 {
    static func main() throws {
        let store = try JournalStore(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        func capture(_ text: String) throws -> UUID {
            let id = UUID()
            try store.saveText(id: id, text: text)
            return id
        }
        let epoch = try store.memorySettings().epoch
        _ = try capture("Earlier canal")
        try store.applyMemory(.permissions(enabled: true, allowHistory: true, epoch: epoch))
        _ = try capture("Lantern route")
        let live = try store.memorySources(query: "Lantern", offset: 0, limit: 1)
        try store.applyMemory(.create(text: "Obsolete route", sources: live, event: nil,
                                      validFrom: nil, validUntil: nil, epoch: epoch))
        try store.applyMemory(.revise(store.memories(query: "Obsolete", offset: 0, limit: 1)[0],
                                      text: "Corrected route", edit: .correct))
        try store.applyMemory(.permissions(paused: true, epoch: epoch))
        _ = try capture("Sheltered orchid")
        try store.applyMemory(.permissions(paused: false, epoch: epoch))
        let paused = try store.manualHistorySources(query: "orchid", offset: 0, limit: 1)
        try store.applyMemory(.create(text: "Deliberate selection", sources: paused, event: nil,
                                      validFrom: nil, validUntil: nil, epoch: epoch))
        _ = try capture("Blocked courtyard")
        try store.applyMemory(.block("courtyard"))
        try store.applyMemory(.exclude(capture("Private island")))
        let source = try capture("I felt calm. I felt relieved. I felt happy. I felt nervous.")
        try store.saveMood(MoodRecord(labels: ["Bright"], entryID: source))

        for phrase in ["Alex. Forget it, I already did.", "Noah. Make that 4 PM instead.",
                       "Maya. That was just an example.", "Zoe.", "Sam. Sorry, I meant 2 PM.",
                       "Leo.", "Kim."] {
            _ = try capture("Remind me tomorrow at 11 AM to call " + phrase)
        }
        while let job = try store.nextAnalysis() {
            try store.commitAnalysis(job, job.run())
        }
        for mood in try store.loadReview(id: source).feelings where mood.label != "happy" {
            _ = try store.updateFeeling(entryID: source, id: mood.id,
                                        label: mood.label == "calm" ? "Rested" : mood.label,
                                        state: mood.label == "nervous" ? "dismissed" : "confirmed")
        }
        let tasks = try store.reminderState().tasks
        guard tasks.count == 7, tasks.allSatisfy(\.alert),
              let moved = tasks.first(where: { $0.title == "call Sam" }),
              let done = tasks.first(where: { $0.title == "call Leo" }),
              let deleted = tasks.first(where: { $0.title == "call Kim" }),
              try store.moveReminder(id: moved.id, to: moved.due.addingTimeInterval(3_600), title: "My revision"),
              try store.finishReminder(id: done.id), try store.cancelReminder(id: deleted.id),
              try store.insertReminder(entryID: nil, source: "", title: "Manual task", due: moved.due) else {
            fatalError("v7 task fixture failed")
        }
        // The previous build loses the declined time suffix when two requests
        // collapse to one. Reproduce the stale alert before upgrading.
        let single = "Remind me tomorrow at 10 AM to call Jules."
        let slots = try capture(single + " Remind me tomorrow at 2 PM to call Jules.")
        let pair = try store.nextAnalysis()!
        try store.commitAnalysis(pair, pair.run())
        let alarms = try store.reminderState().tasks.filter { $0.entryID == slots }
        guard alarms.count == 2, try store.cancelReminder(id: alarms.min(by: { $0.due < $1.due })!.id)
            else { fatalError("v7 cancellation setup failed") }
        try store.update(id: slots, text: single)
        let one = try store.nextAnalysis()!
        try store.commitAnalysis(one, one.run())
        guard try store.reminderState().tasks.contains(where: { $0.entryID == slots && $0.alert })
            else { fatalError("v7 stale alert not reproduced") }
        let pending = try capture("I am grateful.")
        guard try store.queueMemoryJob(sourceID: pending), try store.beginMemoryJob() != nil else {
            fatalError("v7 pending work fixture failed")
        }
    }
}
