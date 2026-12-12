import Darwin
import Foundation

@main
enum ReviewAnalysisChecks {
    static func main() throws {
        let calendar = calendar(in: "Asia/Kolkata")
        let created = makeDate(2026, 12, 11, 16, 30, calendar: calendar)
        let tomorrow = makeDate(2026, 12, 12, 11, 0, calendar: calendar)
        let samples = [
            "I felt scattered this morning. I finally sent the application. Maybe I’ll call Sam. Remind me tomorrow at eleven AM to send Maya the draft.",
            "i felt scattered this morning i finally sent the application maybe i'll call Sam remind me tomorrow at eleven a m to send Maya the draft"
        ]
        for sample in samples {
            let result = ReviewAnalysis.generate(text: sample, created: created, calendar: calendar)
            check(result.passages.map(\.kind) == ["Note", "Accomplishment", "Possibility", "Intention"],
                  "typed and dictated classification: \(result.passages)")
            check(result.feelings.map(\.label) == ["scattered"], "explicit feeling")
            check(result.reminders.count == 1, "one direct reminder: \(result.reminders)")
            check(result.reminders[0].title == "send Maya the draft", "faithful reminder title")
            check(result.reminders[0].proposedDate == tomorrow, "spelled clock time")
            let quotes = result.passages.map(\.quote) + result.feelings.map(\.quote) + result.reminders.map(\.quote)
            check(quotes.allSatisfy { sample.contains($0) && !$0.isEmpty }, "verbatim supporting quotes")
            check(joinedWords(result.passages.map(\.quote)) == joinedWords([sample]), "all passage words in order")
            let encoded = try JSONEncoder().encode(result)
            let decoded = try JSONDecoder().decode(GeneratedReview.self, from: encoded)
            check(decoded == result, "Codable round trip")
        }

        let meeting = "meeting with alex at 11am today"
        let morning = makeDate(2026, 12, 11, 11, 0, calendar: calendar)
        let result = ReviewAnalysis.generate(text: meeting, created: created, calendar: calendar)
        check(result.reminders == [ReminderCandidate(title: "meeting with alex", quote: meeting, proposedDate: morning)],
              "calendar shorthand preserves the same-day clock even after it passes")
        check(ReviewAnalysis.generate(text: "Maybe a meeting with Alex at 11am today.", created: created, calendar: calendar).reminders.isEmpty, "tentative meeting stays a possibility")
        let negativeCases = [
            "Meeting with Alex was cancelled at 11am today.",
            "I didn’t send the application.",
            "I have not sent the application.",
            "I don’t think I sent the application.",
            "If I sent the application, it will be in the portal.",
            "I sent the application, if it actually went through.",
            "I sent the application, or maybe I didn’t.",
            "I sent the application, I think.",
            "Did I send the application?",
            "I finished nothing today.",
            "I sent the application?!",
            "I felt no relief.",
            "I didn’t feel happy.",
            "I felt anything but happy.",
            "I felt happy?",
            "I felt relieved, maybe.",
            "I said I was feeling anxious.",
            "Don’t remind me tomorrow at eleven AM to call Sam.",
            "Please don’t remind me tomorrow at eleven AM to call Sam.",
            "I told Jo to remind me tomorrow at eleven AM to call Sam.",
            "I said remind me tomorrow at eleven AM to call Sam.",
            "I sent Jo a message: “Remind me tomorrow at eleven AM to call Sam.”",
            "I sent Jo a message remind me tomorrow at eleven AM to call Sam",
            "Jo said, “Do this first. Remind me tomorrow at eleven AM to call Sam.”",
            "Jo said:\nRemind me tomorrow at eleven AM to call Sam.",
            "If it rains, remind me tomorrow at eleven AM to call Sam.",
            "If it rains; remind me tomorrow at eleven AM to call Sam.",
            "If it rains,\nremind me tomorrow at eleven AM to call Sam.",
            "Remind me tomorrow at eleven AM to call Sam only if it rains.",
            "Unless it’s late, could you remind me tomorrow at eleven AM to call Sam?",
            "I’ll probably see Sam tomorrow.",
            "I’ll never book that venue."
        ]
        for sample in negativeCases {
            let result = ReviewAnalysis.generate(text: sample, created: created, calendar: calendar)
            check(result.passages.allSatisfy { $0.kind == "Note" || sample.hasPrefix("I sent Jo a message") },
                  "conservative classification: \(sample) => \(result.passages)")
            check(result.feelings.isEmpty && result.reminders.isEmpty, "no unsupported suggestions: \(sample)")
        }
        let correctionCases = [
            "I finally sent the letter. Actually, I only saved it as a draft.",
            "I finally sent the letter. I didn’t actually send it.",
            "I finally sent the letter actually I saved it as a draft",
            "I felt happy. Wait, I didn’t feel happy.",
            "Remind me tomorrow at eleven AM to call Sam. Scratch that.",
            "Remind me tomorrow at eleven AM to call Sam, actually no.",
            "Remind me tomorrow at eleven AM to call Sam never mind"
        ]
        for sample in correctionCases {
            let result = ReviewAnalysis.generate(text: sample, created: created, calendar: calendar)
            check(result.passages.allSatisfy { $0.kind == "Note" }, "correction downgrades previous excerpt: \(sample)")
            check(result.feelings.isEmpty && result.reminders.isEmpty, "correction removes suggestions: \(sample)")
            check(joinedWords(result.passages.map(\.quote)) == joinedWords([sample]), "correction remains in source order")
        }
        let passages = ReviewAnalysis.generate(text: "Maybe I won’t call. I might have sent the letter. I’ll try to finish. I felt very worried and relieved. 🪴", created: created, calendar: calendar)
        check(passages.passages.map(\.kind) == ["Possibility", "Possibility", "Intention", "Note", "Note"],
              "hedged and intentional clauses")
        check(passages.feelings.map(\.label) == ["worried", "relieved"], "multiple explicitly stated feelings")
        check(passages.passages.last?.quote == "🪴", "Unicode supporting quote")

        let reminderCases: [(String, String, Date?)] = [
            ("I will send Maya the draft tomorrow at eleven AM.", "send Maya the draft", tomorrow),
            ("I plan to call Sam.", "call Sam", nil),
            ("Could you remind me tomorrow at eleven A.M. to show the letter to Jo?", "show the letter to Jo", tomorrow),
            ("Remind me tomorrow at eleven A. M. to show Jo the letter.", "show Jo the letter", tomorrow),
            ("Remind me to show Jo the letter at 11 a.m. tomorrow.", "show Jo the letter", tomorrow),
            ("Remind me to show Jo the letter tomorrow at eleven in the morning.", "show Jo the letter", tomorrow),
            ("Remind me tomorrow at eleven AM not to show Jo the letter.", "not to show Jo the letter", tomorrow),
            ("Remind me not to show Jo the letter tomorrow at eleven AM.", "not to show Jo the letter", tomorrow),
            ("Remind me tomorrow at eleven AM to not show Jo the letter.", "not show Jo the letter", tomorrow),
            ("Remind me tomorrow at eleven AM never to show Jo the letter.", "never to show Jo the letter", tomorrow),
            ("Remind me about the letter to Jo tomorrow at eleven AM.", "about the letter to Jo", tomorrow),
            ("Remind me to read “Why?” tomorrow at eleven AM.", "read “Why?”", tomorrow),
            ("Remind me tomorrow at eight oh five PM to call Jo.", "call Jo", makeDate(2026, 12, 12, 20, 5, calendar: calendar)),
            ("Remind me at 23:40 today to call Jo.", "call Jo", makeDate(2026, 12, 11, 23, 40, calendar: calendar)),
            ("Remind me tomorrow at 08:30 to call Jo.", "call Jo", makeDate(2026, 12, 12, 8, 30, calendar: calendar)),
            ("Remind me the day after tomorrow at noon to call Jo.", "call Jo", makeDate(2026, 12, 13, 12, 0, calendar: calendar)),
            ("Remind me on Tuesday at midnight to call Jo.", "call Jo", makeDate(2026, 12, 15, 0, 0, calendar: calendar)),
            ("Remind me on 2027-01-02 at 12 AM to call Jo.", "call Jo", makeDate(2027, 1, 2, 0, 0, calendar: calendar)),
            ("Remind me in twenty minutes to call Jo.", "call Jo", makeDate(2026, 12, 11, 16, 50, calendar: calendar)),
            ("Remind me to call Jo in 2 hours.", "call Jo", makeDate(2026, 12, 11, 18, 30, calendar: calendar)),
            ("Remind me to call Jo on Tuesday.", "call Jo", nil),
            ("Remind me to call Jo tomorrow at eight.", "call Jo", nil),
            ("Remind me tomorrow at 8:00 to call Jo.", "call Jo", nil),
            ("Remind me today at nine AM to call Jo.", "call Jo", nil),
            ("Remind me yesterday at eleven AM to call Jo.", "call Jo", nil),
            ("Remind me on 2026-02-31 at 11 AM to call Jo.", "call Jo", nil),
            ("Remind me tomorrow around eleven AM to call Jo.", "call Jo", nil),
            ("Remind me next Tuesday at eleven AM to call Jo.", "call Jo", nil),
            ("Remind me next week to call Jo.", "call Jo", nil),
            ("Remind me tomorrow at five or six AM to call Jo.", "call Jo", nil),
            ("Remind me to revise tomorrow’s agenda.", "revise tomorrow’s agenda", nil),
            ("Remind me to schedule an appointment for tomorrow at 11 AM.", "schedule an appointment for tomorrow at 11 AM", nil),
            ("Remind me tomorrow at eleven AM to call Jo by 3 PM.", "call Jo by 3 PM", tomorrow)
        ]
        for (sample, title, date) in reminderCases {
            let result = ReviewAnalysis.generate(text: sample, created: created, calendar: calendar)
            check(result.reminders == [ReminderCandidate(title: title, quote: sample, proposedDate: date)],
                  "reminder extraction: \(sample) => \(result.reminders)")
        }

        let newYork = Self.calendar(in: "America/New_York")
        let clockChanges = [
            makeDate(2026, 3, 7, 12, 0, calendar: newYork),
            makeDate(2026, 10, 31, 12, 0, calendar: newYork)
        ]
        for (index, clockChange) in clockChanges.enumerated() {
            let hour = index == 0 ? "2:30" : "1:30"
            let result = ReviewAnalysis.generate(text: "Remind me tomorrow at \(hour) AM to call Jo.", created: clockChange, calendar: newYork)
            check(result.reminders.count == 1 && result.reminders[0].proposedDate == nil,
                  "skipped or repeated hour requires choice: \(result.reminders)")
        }

        let empty = ReviewAnalysis.generate(text: " \n \t", created: created, calendar: calendar)
        check(empty == GeneratedReview(passages: [], feelings: [], reminders: []), "whitespace-only entry")
        print("Passed typed, dictated, uncertainty, negation, corrections, reminders, calendar, and Codable checks.")
        benchmark(samples[0], created: created, calendar: calendar,
                  measureFootprint: CommandLine.arguments.contains("--measure"))
    }

    static func check(_ condition: @autoclosure () -> Bool, _ description: String) {
        guard condition() else {
            FileHandle.standardError.write(Data("FAIL: \(description)\n".utf8))
            exit(1)
        }
    }

    static func calendar(in zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    static func makeDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int,
                         calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func joinedWords(_ quotes: [String]) -> [Substring] {
        quotes.joined(separator: " ").split(whereSeparator: \.isWhitespace)
    }

    static func benchmark(_ sample: String, created: Date, calendar: Calendar, measureFootprint: Bool) {
        let sampleGroups = [("short", sample, 500),
                            ("long", Array(repeating: sample, count: 128).joined(separator: "\n"), 50)]
        let clock = ContinuousClock()
        var footprint: UInt64 = 0
        for (name, text, iterations) in sampleGroups {
            var durations: [Double] = []
            for _ in 0..<iterations {
                let start = clock.now
                let result = ReviewAnalysis.generate(text: text, created: created, calendar: calendar)
                let elapsed = start.duration(to: clock.now).components
                durations.append(Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15)
                check(!result.passages.isEmpty, "benchmark work completed")
                if measureFootprint, let usage = ProcessMeter.usage(getpid()) {
                    footprint = max(footprint, usage.footprint)
                }
            }
            durations.sort()
            let median = durations[durations.count / 2]
            let p95 = durations[Int((Double(durations.count) * 0.95).rounded(.up)) - 1]
            print(String(format: "%@ (%d UTF-8 bytes, n=%d): median %.3f ms, p95 %.3f ms",
                         name, text.utf8.count, iterations, median, p95))
        }
        if measureFootprint {
            var usage = rusage()
            if getrusage(RUSAGE_SELF, &usage) == 0 {
                print(String(format: "Process peak RSS %.2f MiB", Double(usage.ru_maxrss) / 1_048_576))
            }
            if footprint > 0 {
                print(String(format: "Process maximum sampled physical footprint %.2f MiB",
                             Double(footprint) / 1_048_576))
            }
        }
    }
}
