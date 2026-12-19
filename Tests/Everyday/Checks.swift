import Foundation

@main
enum EverydayChecks {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let created = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        var checks = 0, failures = 0
        func check(_ source: String, tasks: [String] = [], moods: [String] = [], done: [String] = [],
                   progress: [String] = [], voice: Bool = false) throws {
            let r = try LocalEntryAnalyzer().analyze(text: source, voice: voice, created: created, calendar: calendar)
            let actions = r.tasks.map { item in
                item.title.lowercased() + (item.due.map { " " + formatter.string(from: $0) } ?? "")
                    + (item.notify ? "!" : "")
            }
            func evidence(_ quotes: [String], _ anchors: [String]) -> Bool {
                quotes.count == anchors.count && zip(quotes, anchors).allSatisfy { $0.lowercased().contains($1) }
            }
            let quotes = r.tasks.map(\.quote) + r.feelings.map(\.quote) + r.completions + r.progress
            checks += 1
            if actions != tasks || r.feelings.map(\.label) != moods || !evidence(r.completions, done)
                || !evidence(r.progress, progress) || !quotes.allSatisfy({ source.contains($0) }) {
                print("FAIL", source, actions, r.feelings.map(\.label), r.completions, r.progress)
                failures += 1
            }
        }
        for voice in [false, true] {
            func input(_ text: String) -> String {
                voice ? text.lowercased().filter { !".,".contains($0) } : text
            }
            try check(input("I felt scattered this morning. I finally sent the application. Maybe I'll call Sam. Remind me tomorrow at eleven AM to send Maya the draft."),
                      tasks: ["send maya the draft 2026-12-08 11:00!"], moods: ["scattered"], done: ["sent the application"], voice: voice)
            try check(input("Meeting with Alex at 11am today."), tasks: ["meeting with alex 2026-12-07 11:00"], voice: voice)
            try check(input("I thought I did nothing today but I actually finished my application. I feel proud and exhausted."),
                      moods: ["proud", "exhausted"], done: ["finished my application"], voice: voice)
            try check(input("I need to bring eight forks to the picnic on Sunday. No, hang on, they asked me for eight spoons, not forks. I'll bring eight spoons."),
                      tasks: ["bring eight spoons 2026-12-13 00:00"], voice: voice)
            try check(input("I didn't finish the portfolio but I finally fixed that rendering issue after three days."),
                      done: ["fixed that rendering issue"], voice: voice)
            try check(input("Remind me tomorrow at 11 AM to call Alex. Actually make that 4 PM instead."),
                      tasks: ["call alex 2026-12-08 16:00!"], voice: voice)
        }
        try check("I have to pack four shirts by Thursday. No wait, four towels, not shirts. I'll pack four towels.",
                  tasks: ["pack four towels 2026-12-10 00:00"])
        try check("I need to bring two bags on Wednesday. No, I meant two cups, not bags. I'll call Jan.", tasks: ["call jan"])
        try check("After the play, I felt both anxious yet relieved.", moods: ["anxious", "relieved"])
        try check("I felt not happy but sad.", moods: ["sad"])
        try check("I need to clean my desk today and call Liv tomorrow.", tasks: ["clean my desk 2026-12-07 00:00","call liv 2026-12-08 00:00"])
        try check("Lunch with Ali on December 12th at half past one PM.", tasks: ["lunch with ali 2026-12-12 13:30"])
        try check("Remind me on 10 December 2026 at quarter past ten AM to rinse the brushes.",
                  tasks: ["rinse the brushes 2026-12-10 10:15!"])
        try check("I learned to bind a notebook. I got back into pottery. I decided to study art.",
                  tasks: ["study art"], progress: ["learned", "got back", "decided"])
        try check("I tried to send a parcel. I nearly finished my book. I didn't finish the test but I solved the puzzle.",
                  done: ["solved the puzzle"])
        try check("She was happy and he finished the lawn. I might need to call Sam.")
        try check("Remind me tomorrow at noon to paint the shed. Never mind.")
        try check("Lin said “Remind me tomorrow at noon to paint the shed.”")
        try check("If it clears up, remind me tomorrow at noon to paint the shed.")
        try check("I don't need to call Arun. I didn't feel nervous.")
        try check("Remind me on February 30 at 1 pm to call Jan.", tasks: ["call jan"])
        try check("Remind me tomorrow at eleven to call Jan.", tasks: ["call jan"])
        try check("Remind me tomorrow at noon to call Jan. Make it three instead.", tasks: ["call jan"])
        try check("I felt calm, but I was not sad.", moods: ["calm"])
        try check("I felt worried because my neighbours need to buy tickets.", moods: ["worried"])
        try check("Remind me tomorrow at noon to enable notifications.")
        try check("Remind me tomorrow at noon to blorp the bowl.", tasks: ["blorp the bowl 2026-12-08 12:00"])
        try check("I thought I'd never get there but I finally delivered the parcel.", done: ["delivered the parcel"])
        print(checks, "everyday cases,", failures, "failed")
        if failures > 0 { exit(1) }
    }
}
