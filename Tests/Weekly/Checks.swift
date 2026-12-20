import Foundation
import SQLite3

enum Failed: Error { case line(Int) }
func check(_ predicate: @autoclosure () throws -> Bool, _ line: Int = #line) throws {
    guard try predicate() else { throw Failed.line(line) }
}

let utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = 2
    c.timeZone = TimeZone(secondsFromGMT: 0)!
    return c
}()
func day(_ number: Int) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 1, day: number, hour: 12))!
}
let optIn = WeeklyPolicy(optedIn: true)

func fixture(_ test: (JournalStore, URL) throws -> Void) throws {
    let root = URL(fileURLWithPath: ".build/b14/week-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    try test(JournalStore(root: root), root)
    try FileManager.default.removeItem(at: root)
}

extension JournalStore {
    func enable(_ enabled: Bool = true, paused: Bool = false) throws {
        try applyMemory(.permissions(enabled: enabled, paused: paused, epoch: memorySettings().epoch))
    }

    @discardableResult
    func report(_ date: Int, _ words: String, supplied: ProgressObservation? = nil) throws -> UUID {
        let id = UUID()
        try saveText(id: id, text: words)
        try run("UPDATE entries SET created=?,creation_zone='UTC' WHERE id=?", [.date(day(date)),.uuid(id)])
        let job = try nextAnalysis()!
        if let supplied { try injectFixture([supplied], job: job) }
        else { try check(processAnalysis(job)) }
        return id
    }

    func recent() throws -> PersonalMemory {
        let id = try progressEvents().first!.id
        return try memories(query: "", offset: 0, limit: 100).first { $0.id == id }!
    }

    func confirm() throws {
        let record = try recent()
        try applyMemory(.revise(record, text: record.text, edit: .confirm))
    }

    func preview(_ date: Int = 10) throws -> WeeklySelection? {
        try fictionalWeek(at: day(date), calendar: utc)
    }

    func candidate(_ date: Int = 10, _ history: WeeklyHistory = WeeklyHistory(),
                   _ policy: WeeklyPolicy = optIn) throws -> WeeklyTicket? {
        try weeklyCandidate(at: day(date), calendar: utc, history: history, policy: policy)
    }
}

func supplied() throws {
    let cases: [(ProgressKind,String,String,String?)] = [
        (.completed,"I graduated","life","You graduated this week."),
        (.completed,"I finished the map for Project Nest","component","You finished the map for Project Nest this week."),
        (.partial,"I finished half of the sketches","activity","A step worth noticing this week — you finished half of the sketches."),
        (.learned,"I learned to solder","activity","You learned to solder this week."),
        (.resumed,"I went back to swimming","activity","You went back to swimming this week."),
        (.started,"I started my mural","activity","You started your mural this week."),
        (.attempted,"I tried to sew","activity",nil),
        (.paused,"I postponed my trip","paused",nil),
        (.planned,"I plan to launch","activity",nil),
        (.cancelled,"I abandoned the album","activity",nil),
        (.activity,"I worked on paper","activity",nil),
        (.completed,"Finished the mural","inferred.component",nil),
        (.completed,"I finished my book if it counts","component",nil),
        (.completed,"I finished the program","unknown",nil)
    ]
    try fixture { store, _ in
        try store.enable()
        for (i, item) in cases.enumerated() {
            let (kind, quote, scope, expected) = item
            let date = 5 + i * 7
            try store.report(date, quote, supplied: ProgressObservation(kind: kind, quote: quote,
                project: i == 1 ? "Project Nest" : nil, identity: "fixture|\(i)", timing: "today",
                repeated: false, scope: scope))
            try check(store.preview(date + 4)?.text == expected)
            try check(store.candidate(date + 4) == nil)
        }
        try check(store.progressEvents().count == cases.count && store.preview(3) == nil)
        try check(store.preview(11)?.items.first?.event.scope == "life" && store.preview(12)?.items.first?.event.scope == "component")
        try check(store.preview(5 + cases.count * 7) == nil)
        var ny = utc
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        let week = ny.dateInterval(of: .weekOfYear, for: day(67))!
        try check(week.duration == 167 * 3600)
        try check(store.fictionalWeek(at: day(67), calendar: ny) == nil)
    }
    try fixture { store, _ in
        try store.enable()
        try store.report(6, "Finished the cards and shipped the parcel.")
        try check(store.preview() == nil)
        try store.report(7, "I finished the map. I learned to draw.")
        try check(store.preview()?.items.count == 2)
    }
    try check(FictionalWeek.examples.map { $0.message != nil } == [true,false,true,true,true,true,false,false])
    print("PASS supplied \(cases.count)/\(cases.count) weekly decisions, calendar boundaries, spring DST, 8 Lab examples")
}

func natural() throws {
    let cases = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: URL(fileURLWithPath: "Tests/Weekly/Natural.json")))
    var matches = [Int](), misses = [Int](), wrong = [Int](), quiet = [Int](), extracted = [Int]()
    for (i,pair) in cases.enumerated() {
        try fixture { store, _ in
            try store.enable()
            try store.report(6, pair[0])
            if try !store.progressEvents().isEmpty { extracted.append(i+1) }
            let preview = try store.preview()
            try check(store.candidate() == nil)
            if let preview {
                if !pair[1].isEmpty && preview.items.count == 1 && preview.text.lowercased().contains(pair[1]) { matches.append(i+1) }
                else { wrong.append(i+1) }
            } else if pair[1].isEmpty { quiet.append(i+1) }
            else { misses.append(i+1) }
        }
    }
    print("Natural one-based rows with any progress \(extracted)")
    print("Natural message match \(matches), missed \(misses), wrong \(wrong), quiet \(quiet), 0/\(cases.count) tentative tickets")
    try check(wrong.isEmpty)
}

func boundaries() throws {
    for action in ["pause","off","block","exclude","delete","edit","forget","correct","reset","deny","opt-out","dismiss"] {
        try fixture { store, _ in
            try store.enable()
            let id = try store.report(6, "I finished my scarf.")
            try check(store.preview() != nil && store.candidate() == nil)
            try store.confirm()
            var history = WeeklyHistory(), policy = optIn
            let ticket = try store.candidate()!
            switch action {
            case "pause": try store.enable(paused: true)
            case "off": try store.enable(false)
            case "block": try store.applyMemory(.block("SCÁRF"))
            case "exclude": try store.applyMemory(.exclude(id))
            case "delete": try store.delete(id: id)
            case "edit": try store.update(id: id, text: "I tried to knit.")
            case "forget": try store.applyMemory(.remove(store.recent(), reason: .forget))
            case "correct": try store.applyMemory(.revise(store.recent(), text: "Only the border", edit: .correct))
            case "reset": try store.applyMemory(.reset)
            case "deny":
                try store.report(7, "I didn't finish my scarf.")
                try check(store.progressEvents().first?.confirmed == true)
            case "opt-out": policy.optedIn = false
            default: history.dismissed.insert(try store.preview()!.items[0].subject)
            }
            try check(store.simulateWeekly(ticket, at: day(10), calendar: utc, history: &history, policy: policy) == nil)
            try check(history.events.isEmpty && history.lastPresentation == nil)
            if !["opt-out","dismiss"].contains(action) { try check(store.preview() == nil) }
            if action == "pause" {
                try store.enable()
                try check(store.simulateWeekly(ticket, at: day(10), calendar: utc, history: &history, policy: policy) == nil)
            }
            if action == "reset" || action == "forget" {
                try store.update(id: id, text: "I finished my scarf again.")
                if let job = try store.nextAnalysis() { _ = try store.processAnalysis(job) }
                try check(store.progressEvents().isEmpty)
            }
        }
    }

    try fixture { store, _ in
        try store.report(6, "I fixed the gate.")
        try store.enable()
        try store.enable(paused: true)
        try store.report(7, "I learned French.")
        try store.enable()
        try check(store.insertReminder(entryID: nil, source: "", title: "Complete a degree", due: day(7)))
        let task = try store.reminderState().tasks.first!
        try check(WeeklyEvidence.task(task) == nil && store.finishReminder(id: task.id))
        try check(WeeklyEvidence.task(store.reminderTask(task.id)!) == .markedDone && store.preview() == nil)
        try store.applyMemory(.reset)
        try check(store.reminderTask(task.id)?.isDone == true)
    }
    try fixture { store, _ in
        try store.enable()
        try store.report(5, "I completed the boat.")
        try store.report(6, "I didn't complete the boat.")
        try check(store.preview() == nil)
        try store.report(7, "I started Project Fern.")
        try store.report(8, "I postponed Project Fern.")
        try check(store.preview() == nil)
        try store.report(9, "I tried to finish my novel. I fixed the cover.")
        try check(store.preview()?.text == "You tried to finish your novel. You also fixed the cover.")
        try store.applyMemory(.remove(store.recent(), reason: .forget))
        try check(store.preview() == nil && store.progressEvents().isEmpty)
    }
    print("PASS 12 stale candidate cases, denial, pause/resume, pre-reset edits, broad suppression, tasks, inactive capture")
}

@main enum WeeklyChecks {
    static func main() throws {
        try supplied()
        try natural()
        try boundaries()
        try novelty()
        try personalWeek()
        if !CommandLine.arguments.contains("focused") { try measure() }
        for e in FictionalWeek.examples { print(e.name, e.message ?? "quiet") }
    }
}

func personalWeek() throws {
    for action in ["pause","off","block","exclude","delete","edit","forget","correct","reset","deny","permission","opt-out"] {
        try fixture { store, root in
            try store.enable()
            let id = try store.report(6, "I finished my scarf.")
            try check(store.weeklyUpdate(at: day(10), calendar: utc, allowed: true).token == nil)
            try store.setWeekly(WeeklyOptions(enabled: true))
            try check(store.weeklyUpdate(at: day(10), calendar: utc, allowed: true).token == nil)
            if action == "correct" { try store.confirm() }
            else { try store.setWeekly(WeeklyOptions(enabled: true, reports: true)) }
            try check(store.weeklyUpdate(at: day(10).addingTimeInterval(-21600), calendar: utc, allowed: true).token == nil)
            let claim = try store.weeklyUpdate(at: day(10), calendar: utc, allowed: true)
            try check(claim.send && claim.token != nil && claim.reflection == nil)
            let reopened = try JournalStore(root: root)
            try check(reopened.weeklyUpdate(at: day(10), calendar: utc, allowed: true, opening: UUID()).reflection == nil)
            try reopened.saveText(id: UUID(), text: "Just another day.")
            try check(reopened.weeklyUpdate(at: day(10), calendar: utc, allowed: true, opening: claim.token).deferred)
            try check(reopened.processAnalysis(reopened.nextAnalysis()!))
            let opened = try reopened.weeklyUpdate(at: day(10), calendar: utc, allowed: true, opening: claim.token)
            try check(!opened.send && opened.reflection == "You finished your scarf.")
            switch action {
            case "pause": try store.enable(paused: true)
            case "off": try store.enable(false)
            case "block": try store.applyMemory(.block("scarf"))
            case "exclude": try store.applyMemory(.exclude(id))
            case "delete": try store.delete(id: id)
            case "edit": try store.update(id: id, text: "I tried to knit.")
            case "forget": try store.applyMemory(.remove(store.recent(), reason: .forget))
            case "correct": try store.applyMemory(.revise(store.recent(), text: "Only the border", edit: .correct))
            case "reset": try store.applyMemory(.reset)
            case "deny": try store.report(7, "I didn't finish my scarf.")
            case "opt-out": try store.setWeekly(WeeklyOptions())
            default: break
            }
            try check(reopened.weeklyUpdate(at: day(10), calendar: utc, allowed: action != "permission", opening: claim.token).reflection == nil)
            try check(reopened.weeklyUpdate(at: day(10), calendar: utc, allowed: true).token == nil)
        }
    }
    try fixture { store, _ in
        try store.enable()
        try store.report(6, "I started Firefly.")
        try store.report(7, "Long day. Got the landing page for Firefly done at last.")
        try check(store.progressEvents().contains { $0.kind == .completed && $0.inferred && $0.project != nil })
        try store.setWeekly(WeeklyOptions(enabled: true, reports: true))
        try check(store.weeklyUpdate(at: day(10), calendar: utc, allowed: true).token == nil)
    }
    print("PASS vault ledger, reopen, consent, stale taps and tentative completion")
}
