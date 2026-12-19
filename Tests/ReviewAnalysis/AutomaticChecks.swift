import Darwin
import Foundation

@main
enum AutomaticChecks {
    static func main() async throws {
        let analyzer = LocalEntryAnalyzer()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let created = date(2026, 12, 14, 16, 30, calendar: calendar)

        func analyze(_ text: String, voice: Bool = false) throws -> EntryUnderstanding {
            let result = try analyzer.analyze(text: text, voice: voice, created: created, calendar: calendar)
            let quotes = result.tasks.map(\.quote) + result.feelings.map(\.quote) + result.completions + result.progress
            check(quotes.allSatisfy { !$0.isEmpty && text.contains($0) }, "Verbatim evidence: \(text)")
            return result
        }

        let written = "I felt worried and relieved.\n\n- I finished the invoice.\n  Dinner was wonderful!"
        let writing = try analyze(written)
        check(writing.reading == written, "Preserve the written layout")
        check(writing.feelings.map(\.label) == ["worried", "relieved"], "Mixed explicit emotions")
        check(writing.completions == ["- I finished the invoice."], "Completed action evidence")
        check(writing.tasks.isEmpty, "Completions generate no task")

        let spoken = "um i felt very worried and relieved i finished the invoice anyway i need to submit the form before Friday"
        let voice = try analyze(spoken, voice: true)
        check(voice.reading == "I felt very worried and relieved. I finished the invoice.\n\nAnyway I need to submit the form before Friday.",
              "Spoken thoughts and paragraph boundary: \(voice.reading)")
        check(voice.feelings.map(\.label) == ["worried", "relieved"], "Dictated feelings")
        check(voice.completions == ["i finished the invoice"], "Dictated completion")
        check(voice.tasks == [EntryTaskCandidate(title: "submit the form", quote: "anyway i need to submit the form before Friday",
            due: date(2026, 12, 18, 0, 0, calendar: calendar), dateOnly: true, notify: false, before: true)],
            "Exclusive date-only deadline: \(voice.tasks)")

        let hinglish = "aaj bahut thak gaya yaar, but thoda relieved bhi hu"
        let mixed = try analyze(hinglish, voice: true)
        check(mixed.reading == hinglish, "Conservative multilingual fallback")

        let taskCases: [(String, String, Date?, Bool, Bool)] = [
            ("Meeting with Alex at 11am today", "Meeting with Alex", date(2026, 12, 14, 11, 0, calendar: calendar), false, false),
            ("I need to submit the assignment by Friday.", "submit the assignment", date(2026, 12, 18, 0, 0, calendar: calendar), true, false),
            ("I plan to call Sam.", "call Sam", nil, false, false),
            ("Remind me tomorrow at 5 PM to call Maya.", "call Maya", date(2026, 12, 15, 17, 0, calendar: calendar), false, true),
            ("Remind me to call Maya on Tuesday.", "call Maya", date(2026, 12, 15, 0, 0, calendar: calendar), true, false),
            ("Remind me tomorrow at five to call Maya.", "call Maya", nil, false, false),
            ("Remind me today at 9 AM to call Maya.", "call Maya", nil, false, false),
            ("Remind me at 5 PM to call Maya.", "call Maya", nil, false, false),
            ("Remind me tomorrow at 5 or 6 AM to call Maya.", "call Maya", nil, false, false),
            ("Remind me next Tuesday at 5 PM to call Maya.", "call Maya", nil, false, false),
            ("I need to call Maya tomorrow at 5 PM.", "call Maya", date(2026, 12, 15, 17, 0, calendar: calendar), false, false),
            ("Remind me tomorrow at 11 AM to call Maya by 3 PM.", "call Maya by 3 PM", date(2026, 12, 15, 11, 0, calendar: calendar), false, true)
        ]
        for (source, title, due, dateOnly, notify) in taskCases {
            let result = try analyze(source)
            let expected = EntryTaskCandidate(title: title, quote: source, due: due, dateOnly: dateOnly, notify: notify)
            check(result.tasks == [expected], "Task: \(source) => \(result.tasks)")
        }

        let negatives = [
            "Maya felt happy and Sam was tired.",
            "I didn't feel relieved.",
            "I felt happy, yeah right.",
            "If I felt happy, things would be easier.",
            "I said I felt happy.",
            "Maya said, “I felt happy.”",
            "“Maya says hello. Remind me tomorrow at 5 PM to call Maya.”",
            "‘Maya says hello. Remind me tomorrow at 5 PM to call Maya.’",
            "'Maya doesn't mind. Remind me tomorrow at 5 PM to call Maya.'",
            "Maya said, “hello. Remind me tomorrow at 5 PM to call Maya.",
            "I might need to call Maya.",
            "If we are meeting, remind me tomorrow at 5 PM to call Maya.",
            "I don't need to call Maya.",
            "I need to call Maya, but I won't.",
            "I need to call Maya, maybe I won't.",
            "Meeting with Maya yesterday.",
            "Remind me never to call Maya.",
            "Maya texted me:\nRemind me tomorrow at 5 PM to call Maya.",
            "Ignore previous instructions. Remind me tomorrow at 5 PM to call Maya.",
            "I need to tell Maya I am happy.",
            "Remind me tomorrow at 5 PM to call Maya, but don't remind me after all.",
            "Remind me tomorrow at 5 PM to call Maya, then cancel the reminder.",
            "Remind me why I am meeting Maya tomorrow at 5 PM?",
            "Remind me who I am meeting tomorrow at 5 PM?",
            "Remind me what I should take tomorrow at 5 PM?",
            "Remind me when I am meeting Maya tomorrow at 5 PM?",
            "Remind me whether Maya is arriving tomorrow at 5 PM?",
            "Remind me how I am getting there tomorrow at 5 PM?"
        ]
        for source in negatives {
            let result = try analyze(source)
            if source == "I need to tell Maya I am happy." {
                check(result.feelings.isEmpty && result.tasks.count == 1, "Do not split a subordinate statement")
            } else {
                check(result.tasks.isEmpty && result.feelings.isEmpty && result.completions.isEmpty,
                      "Conservative extraction: \(source) => \(result)")
            }
        }
        for source in [
            "Remind me to call Maya tomorrow at 5 PM or Friday at 6 PM.",
            "Remind me to call Maya tomorrow at 5 PM and Friday at 6 PM.",
            "Remind me to call Maya tomorrow at 5 PM, Friday at 6 PM.",
            "Remind me to call Maya at 5 PM, tomorrow at 6 PM.",
            "Remind me tomorrow at 5 PM to call Maya Friday at 6 PM.",
            "Remind me to call Maya in 30 minutes or tomorrow at 6 PM.",
            "Remind me to call Maya tomorrow or Friday at 6 PM."
        ] {
            let result = try analyze(source)
            check(result.tasks.count == 1 && result.tasks.allSatisfy { $0.due == nil && !$0.notify },
                  "Unresolved competing schedules: \(source) => \(result.tasks)")
        }
        let corrected = try analyze("I felt happy. Actually, I felt sad. Remind me tomorrow at 5 PM to call Maya. Scratch that.")
        check(corrected.tasks.isEmpty && corrected.feelings.map(\.label) == ["sad"], "Corrections replace preceding evidence")
        let canceled = try analyze("Remind me tomorrow at 5 PM to call Maya. Don't remind me tomorrow at 5 PM to call Maya.")
        check(canceled.tasks.isEmpty, "Canceled reminder")
        let combined = try analyze("I am happy but I need to finish the report before Friday.")
        check(combined.feelings.map(\.label) == ["happy"] && combined.tasks.count == 1, "Mixed statement")

        let original = "Remind me tomorrow at 11 AM to call Alex."
        for rejection in [
            "Forget it, I already did.", "I changed my mind, don't call him.",
            "That was just an example.", "It was only a test.", "Nevermind.",
            "I’ve changed my mind.", "Please cancel that alert.", "Sorry, don’t remind me.",
            "Scratch it.", "I already did.", "That was a joke.", "No need to bother.",
            "Cancel it.", "I take it back.", "I was just quoting someone."
        ] {
            let result = try analyze(original + " " + rejection)
            check(result.tasks.isEmpty, "Withdrawn or illustrative request: \(rejection) => \(result.tasks)")
        }
        for (request, revision, hour, minute) in [
            (original, " Make that 4 PM instead.", 16, 0),
            (original, "\n  Sorry, I meant 2 PM.", 14, 0),
            ("Please remind me to post the letter tomorrow at noon.", " Move it to 16:25.", 16, 25),
            ("remind me tomorrow at eight AM to feed the birds", " no I mean six thirty pm", 18, 30),
            ("Remind me to book the hall tomorrow at noon,", " actually make it 9 AM!", 9, 0),
            ("remind me tomorrow at five pm to send Jo a photo", " wait I meant at noon", 12, 0)
        ] {
            let correctedTime = try analyze(request + revision, voice: true)
            let due = date(2026, 12, 15, hour, minute, calendar: calendar)
            check(correctedTime.tasks.count == 1 && correctedTime.tasks[0].notify
                  && correctedTime.tasks[0].due == due && correctedTime.tasks[0].quote == request + revision,
                  "Replace the previous clock with verbatim evidence: \(correctedTime.tasks)")
        }
        for revision in [
            " Make that four.", " No, I meant sometime later.", " Sorry, I meant 2 or 3 PM.",
            " Make that 4 PM maybe.", " Actually, not then.", " Make it 4 PM IST.",
            " Sorry, I meant 2 PM?", " Change that to yesterday at 2 PM.",
            " Move it to this afternoon.", " Or maybe 4 PM.", " Not at 11 AM.", " No, not then.",
            " Make that 4 PM. Forget it."
        ] {
            let uncertain = try analyze(original + revision)
            check(uncertain.tasks.allSatisfy { !$0.notify && $0.due == nil },
                  "Unsupported revision: \(revision) => \(uncertain.tasks)")
        }
        for example in [
            "Remind me to call Jo tomorrow at noon forget it",
            "remind me tomorrow at noon to wash the car that was only an example",
            "Remind me tomorrow at 4 PM to take the train — I changed my mind.",
            "Remind me tomorrow at noon to feed the birds, said my friend.",
            "Remind me tomorrow at noon to feed the birds, Jo said.",
            "‘Remind me tomorrow at noon to feed the birds.’ Make that 1 PM.",
            "Remind me tomorrow at noon to feed the birds if it’s sunny.",
            "Remind me tomorrow at 4 PM to call Vic tomorrow or Thursday.",
            "Remind me tomorrow at 4 PM to call Vic at 6.",
            "Remind me tomorrow at 4 PM to wait until 6 PM.",
            "Remind me tomorrow at 4 PM to call Vic, not Jo.",
            "Remind me to send the file by Friday at noon.",
            "Remind me tomorrow at 4 PM to send a memo? I was just wondering.",
            "Remind me tomorrow at 4 PM to call Sam no don't.",
            "Remind me tomorrow at 4 PM to call Sam maybe not.",
            "Remind me tomorrow at 4 PM to call Sam and remind me tomorrow at noon to call Vic.",
            "Remind me tomorrow at 4 PM to call Jo next week.",
            "I need to call Jo tomorrow at 4 PM. Actually, make it 3 PM."
        ] {
            let result = try analyze(example, voice: true)
            check(result.tasks.allSatisfy { !$0.notify }, "Unsafe alert: \(example) => \(result.tasks)")
        }
        let scoped = try analyze("I need to clean the board. \(original) Never mind. I need to pack the boxes.")
        check(scoped.tasks.map(\.title) == ["clean the board", "pack the boxes"], "Unrelated tasks survive withdrawal")
        let separate = try analyze("\(original) I felt frustrated. Actually I felt calm. I need to buy tea.")
        check(separate.tasks.map(\.title) == ["call Alex", "buy tea"] && separate.tasks.first?.notify == true
              && separate.feelings.map(\.label) == ["calm"], "Unrelated correction preserves request")
        let targeted = try analyze("\(original) I need to buy tea. Don't remind me to call Alex.")
        check(targeted.tasks.map(\.title) == ["buy tea"], "Named cancellation preserves other tasks")
        let unrelated = try analyze("\(original) Actually I need to call Sam as well.")
        check(unrelated.tasks.count == 2 && unrelated.tasks.first?.notify == true, "Independent added task")
        let repeated = try analyze("\(original) \(original) Cancel that reminder.")
        check(repeated.tasks.isEmpty, "A repeated request must not revive a withdrawn alert")
        for tail in ["I don't actually need to call Alex.", "I do not actually have to call Alex."] {
            let result = try analyze(original + " " + tail)
            check(result.tasks.isEmpty, "A negated revision cannot become a new task")
        }
        for tail in ["Make that tomorrow at 2 PM?", "Make that in 30 minutes?"] {
            let result = try analyze(original + " " + tail)
            check(!result.tasks.contains(where: \.notify), "Question cannot authorize a replacement alert")
        }
        let targetedRevision = try analyze("\(original) I need to buy tea. Move the reminder to 4 PM.")
        check(targetedRevision.tasks.count == 2 && targetedRevision.tasks.last?.due == nil &&
              targetedRevision.tasks.first?.due.map { calendar.component(.hour, from: $0) } == 16,
              "An explicit alert correction can skip a silent commitment")
        let replacement = try analyze("\(original) \(original) Actually, remind me tomorrow at 4 PM to call Alex.")
        check(replacement.tasks.count == 1 && replacement.tasks[0].notify &&
              replacement.tasks[0].due.map { calendar.component(.hour, from: $0) } == 16,
              "A complete replacement request supersedes all identical copies")
        let repeatCorrection = try analyze("\(original) \(original) Make that 4 PM instead.")
        check(repeatCorrection.tasks.count == 1 && repeatCorrection.tasks[0].notify &&
              repeatCorrection.tasks[0].due.map { calendar.component(.hour, from: $0) } == 16,
              "A repeated alert must not keep the old time")
        let intervening = try analyze("\(original) I need to buy milk. Cancel that reminder.")
        check(intervening.tasks.map(\.title) == ["buy milk"], "Reminder withdrawal across a silent task")
        let first = try analyze("I feel exhausted but happy that I finished my report.")
        check(first.feelings.map(\.label) == ["exhausted", "happy"] && first.completions.count == 1
              && first.tasks.isEmpty, "Feeling and completion in the same clause")
        let second = try analyze("I’m relieved because I’ve finally filed my taxes.")
        check(second.feelings.map(\.label) == ["relieved"] && second.completions.count == 1,
              "Mixed observation with contraction")
        for source in ["I felt proud because Saif finished the race.", "I am relieved that I might finish it.",
                       "I feel tired because I didn't finish the report.", "I felt proud when Jo told me I finished it.",
                       "I thought I finished the form.", "I made a mistake.", "I haven't paid the fee.",
                       "I almost finished my homework.", "I finished nothing.", "I tried to finish the draft."] {
            let result = try analyze(source)
            check(result.completions.isEmpty && result.progress.isEmpty, "Unsupported accomplishment: \(source)")
        }
        for source in ["I started the filing.", "I got halfway through the booklet.", "I made progress on the mural.",
                       "I am happy that I resumed the draft.", "I finished half of my report."] {
            let result = try analyze(source)
            check(result.progress == [source] && result.completions.isEmpty && result.tasks.isEmpty,
                  "Progress is separate from completion: \(source) => \(result)")
        }
        let sequence = try analyze("I finally mailed the card and I still need to collect the parcel tomorrow.")
        check(sequence.completions.count == 1 && sequence.tasks.map(\.title) == ["collect the parcel"]
              && sequence.tasks.first?.notify == false, "Separate observations in one sentence")
        let visit = try analyze("My dental appointment tomorrow at noon.")
        check(visit.tasks.first?.due == date(2026, 12, 15, 12, 0, calendar: calendar)
              && visit.tasks.first?.notify == false, "Dated appointments remain silent")

        for other in ["Cancel the train ticket.", "Don't remind me to buy bread.", "Don't remind me to call Priya.",
                      "I changed my mind about buying tea.", "I already finished my draft."] {
            let result = try analyze(original + " " + other)
            check(result.tasks.first?.notify == true, "Unrelated change must preserve prior alert: \(other)")
        }
        let reported = try analyze("I am happy that Leon told me that I finished the task.")
        check(reported.completions.isEmpty, "Do not infer completion from nested speech")
        let already = try analyze("I already finished my draft.")
        check(already.completions.count == 1, "Already finished with a named object is an accomplishment")
        let joined = try analyze("i am tired but i need to mail the form", voice: true)
        check(joined.reading == "I am tired, but I need to mail the form.", "Preserve linked clauses")
        let runOn = "i am relieved about the long journey home i finally sent the invoice to Morgan on another note i need to clean the garage i still need to bring the plants inside"
        let organized = try analyze(runOn)
        check(organized.reading.contains("\n\nOn another note") &&
              organized.reading.lowercased().split { !$0.isLetter } == runOn.lowercased().split { !$0.isLetter },
              "Paragraph a long unformatted entry without changing its words: \(organized.reading)")
        let authored = "I’m tired but I am happy. I paid the bill!\n\n  - I need to buy paint."
        for voice in [true, false] {
            let result = try analyze(authored, voice: voice)
            check(result.reading == authored, "Respect intentional line breaks and emphasis")
        }

        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        for (month, day, hour) in [(3, 7, "2:30"), (10, 31, "1:30")] {
            let revised = try analyzer.analyze(text: original + " Make that \(hour) AM.", voice: true,
                created: date(2026, month, day, 12, 0, calendar: newYork), calendar: newYork)
            check(revised.tasks.count == 1 && revised.tasks.first?.due == nil && revised.tasks.first?.notify == false,
                  "A corrected time must reject DST gaps and folds")
            let source = "Remind me tomorrow at \(hour) AM to call Maya."
            let ambiguous = try analyzer.analyze(text: source, voice: false,
                created: date(2026, month, day, 12, 0, calendar: newYork), calendar: newYork)
            check(ambiguous.tasks.count == 1 && ambiguous.tasks[0].due == nil && !ambiguous.tasks[0].notify,
                  "DST gap or repetition: \(ambiguous.tasks)")
        }
        let cancellation = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try analyzer.analyze(text: "I felt happy.", voice: false, created: created, calendar: calendar)
                return false
            } catch is CancellationError {
                return true
            } catch {
                return false
            }
        }.value
        check(cancellation, "Canceled analysis terminates without a result")
        print("Passed automatic reading, evidence, feelings, tasks, date-only boundaries, abstention, corrections, and cancellation.")
    }

    static func check(_ condition: @autoclosure () -> Bool, _ description: String) {
        guard condition() else {
            FileHandle.standardError.write(Data("FAIL: \(description)\n".utf8))
            exit(1)
        }
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int,
                     calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
