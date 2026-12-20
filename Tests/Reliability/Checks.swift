import Foundation

@main
enum Reliability {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
        var total = 0, failed = 0
        func check(_ text: String, alerts: [String] = [], done: [String] = [], progress: [String] = [],
                   voice: Bool = false, silent: [String] = []) throws {
            let r = try LocalEntryAnalyzer().analyze(text: text, voice: voice, created: date, calendar: calendar)
            let actual = r.tasks.filter(\.notify).map { $0.title.lowercased() }
            let quotes = r.tasks.map(\.quote) + r.completions + r.progress
            func matches(_ output: [String], _ expected: [String]) -> Bool {
                output.count == expected.count && zip(output, expected).allSatisfy { $0.lowercased().contains($1) }
            }
            total += 1
            if actual != alerts || r.tasks.filter({ !$0.notify }).map({ $0.title.lowercased() }) != silent ||
                !matches(r.completions, done) || !matches(r.progress, progress) ||
                !quotes.allSatisfy({ text.contains($0) }) {
                print("FAIL",total,text,"=>",actual,r.completions,r.progress)
                failed += 1
            }
        }

        let request = "Remind me tomorrow at 3 PM to check the printer."
        let other = "Remind me tomorrow at noon to call Jamie."
        for tail in ["I already checked it, so cancel that reminder.", "I'm good now, don't remind me.",
                     "All sorted — please cancel the alert!", "It’s done now so don’t remind me.",
                     "I took care of it. No need to remind me anymore.", "I’m all set now. Cancel it.",
                     "It's handled, you can cancel that reminder now.", "we're fine now dont remind me"] {
            try check(request + " " + tail)
            try check(other + " " + request + " " + tail, alerts: ["call jamie"])
            let voice = (request + " " + tail).lowercased().filter { !".,!—".contains($0) }
            try check(voice, voice: true)
        }
        for tail in ["Mina said don't remind me.", "“Don't remind me.”", "If it's done, cancel that reminder.",
                     "I’m good now, don’t remind me to buy paint.", "Don't cancel that reminder.",
                     "Cancel the reminder for my dentist appointment.", "She told me to cancel that reminder."] {
            try check(request + " " + tail, alerts: ["check the printer"])
        }
        try check(request + " " + other + " It’s handled, don't remind me to check the printer.", alerts: ["call jamie"])
        try check(other + " " + request + " I'm good, don't remind me. I need to buy tea.",
                  alerts: ["call jamie"], silent: ["buy tea"])
        try check(request + " I felt anxious. It's handled now, cancel that reminder.")
        for s in ["I finished the project in my head, but I haven't even started it yet.",
                  "i finished the novel in my imagination", "I completed the climb in a dream.",
                  "I finished my application. Just joking!", "I won the race. I wish!",
                  "I finished my thesis. Actually I haven't even started it.",
                  "I finished the proposal. I haven't even started it yet.",
                  "I finished the poster but it's still unfinished.", "I graduated tomorrow.",
                  "I graduated in my dreams!", "I graduated, just kidding.", "I almost graduated.",
                  "I thought I graduated yesterday.", "If I graduated I would move away.",
                  "My friend graduated yesterday.", "She said I got my first job.",
                  "I got my first job interview.", "I dreamed I got the job.", "I hope I get my first job.",
                  "I passed my driving test, or so I thought.", "I didn't graduate after all.",
                  "I was going to submit the work but didn't.", "I got my license next week."] {
            try check(s, voice: !s.contains("."))
        }
        for s in ["I graduated yesterday.", "I finally graduated!", "i graduated", "I graduated from college.",
                  "I got my first job.", "I passed my driving test.", "I delivered my first paid project.",
                  "I earned a degree in music.", "I landed a new job.", "I finally got my driver's license.",
                  "I got promoted last week.", "I received my diploma."] {
            try check(s, done: [s.lowercased()], voice: !s.contains("."))
        }
        try check("I didn't finish the portfolio but I finally fixed the layout.", done: ["fixed"])
        try check("I didn't finish the novel but I wrote half of the first chapter.", progress: ["wrote half"])
        try check("I finished the essay. I haven't started the slides yet.", done: ["finished the essay"])
        try check("I completed the report. I submitted the form. Just kidding!", done: ["completed the report"])
        try check("I graduated yesterday. I feel proud and tired.", done: ["graduated"])
        let plans = "Remind me tomorrow at 4 PM to order a uniform. " + other
        try check(plans + " My size is sold out. Forget the uniform reminder.", alerts: ["call jamie"])
        try check(plans + " We won't need a uniform after all, so drop that alert.", alerts: ["call jamie"])
        try check(plans + " I no longer need the uniform, please cancel that reminder.", alerts: ["call jamie"])
        try check(plans + " Cancel the garden reminder.", alerts: ["order a uniform", "call jamie"])
        try check(plans + " If the event is off, forget the uniform reminder.", alerts: ["order a uniform", "call jamie"])
        try check(plans + " Jamie said ‘cancel the uniform reminder.’", alerts: ["order a uniform", "call jamie"])
        try check(plans + " Remind me tomorrow at 6 PM to wash the uniform. Cancel the uniform reminder.",
                  alerts: ["order a uniform", "call jamie", "wash the uniform"])
        try check("I made it through two pages but stopped before the third.", progress: ["through two pages"])
        try check("I got through the book and then went home.", done: ["got through the book"])
        try check("I started the mural. I haven't finished it yet.", progress: ["started the mural"])
        try check("I made progress on the forms but I haven't finished them.", progress: ["made progress"])
        try check("I started the sketch. I haven't even started it yet.")
        print(total, "reliability checks,", failed, "failed")
        if failed != 0 { exit(1) }
    }
}
