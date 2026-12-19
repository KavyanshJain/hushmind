import Foundation

// The analyzer sees only the original text, medium and fixed local clock.
private struct History: Decodable {
    struct Input: Decodable {
        let text: String
        let voice: Bool
    }
    let id: String
    let entries: [Input]
}

@main enum Evaluation {
    static func main() throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let histories = try JSONDecoder().decode([History].self, from: Data(contentsOf: url))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = calendar.timeZone
        func date(_ value: Date?, day: Bool = false) -> String {
            format.dateFormat = day ? "yyyy-MM-dd" : "yyyy-MM-dd'T'HH:mm"
            return value.map(format.string(from:)) ?? ""
        }
        for history in histories {
            for entry in history.entries {
                let old = ReviewAnalysis.generate(text: entry.text, created: start, calendar: calendar)
                let new = try LocalEntryAnalyzer().analyze(text: entry.text, voice: entry.voice, created: start, calendar: calendar)
                let legacy: [String: Any] = [
                    "tasks": old.reminders.map { ["title": $0.title, "due": date($0.proposedDate), "notify": false] as [String: Any] },
                    "moods": old.feelings.map(\.label),
                    "completed": old.passages.contains { $0.kind == "Accomplishment" },
                    "reading": old.passages.map(\.quote).joined(separator: "\n")
                ]
                let automatic: [String: Any] = [
                    "tasks": new.tasks.map { ["title": $0.title, "due": date($0.due, day: $0.dateOnly), "notify": $0.notify] as [String: Any] },
                    "moods": new.feelings.map(\.label),
                    "completed": !new.completions.isEmpty,
                    "reading": new.reading
                ]
                let line = try JSONSerialization.data(withJSONObject: ["id": history.id, "legacy": legacy, "automatic": automatic])
                print(String(decoding: line, as: UTF8.self))
            }
        }
    }
}
