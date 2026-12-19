import Foundation

// Only these input fields are visible to the analyzer. No annotation access.
private struct Example: Decodable {
    let id, text, kind: String
    var voice: Bool { kind.hasSuffix("Voice") }
    var eligible: Bool {
        voice && !text.contains("\n") && text.split(whereSeparator: \.isWhitespace).count >= 18
            && !text.contains(where: { ".?!".contains($0) })
    }
}

// Offline replay, never linked into the application. Keep all action, actor,
// scheduling and emotion decisions native. Only permit added sentence breaks
// between words. Even those can change meaning and require blinded evaluation.
private func validatedReading(_ proposed: Any?, source: String) -> String? {
    guard !source.contains("\n"), !source.contains("\r") else { return nil }
    let candidate: String
    if let full = proposed as? String {
        candidate = full
    } else if let pairs = proposed as? [[String]], !pairs.isEmpty, pairs.count <= 64 {
        var changes: [(NSRange, String)] = []
        let input = source as NSString
        for pair in pairs {
            guard pair.count == 2, !pair[0].isEmpty, !pair[1].isEmpty else { return nil }
            let span = input.range(of: pair[0], options: .literal)
            guard span.location != NSNotFound, span == input.range(of: pair[0], options: [.literal, .backwards]),
                  !changes.contains(where: { NSIntersectionRange(span, $0.0).length > 0 }) else { return nil }
            changes.append((span, pair[1]))
        }
        let result = NSMutableString(string: source)
        for (span, text) in changes.sorted(by: { $0.0.location > $1.0.location }) {
            result.replaceCharacters(in: span, with: text)
        }
        candidate = result as String
    } else { return nil }
    guard candidate != source, candidate.count <= source.count * 2,
          candidate.allSatisfy({ !$0.isWhitespace || $0 == " " || $0 == "\n" }),
          !candidate.contains("\n\n\n"), !candidate.hasPrefix("\n"), !candidate.hasSuffix("\n") else { return nil }
    let before = source.split(whereSeparator: \.isWhitespace)
    let after = candidate.split(whereSeparator: \.isWhitespace)
    guard !before.isEmpty, before.count == after.count else { return nil }
    for (a,b) in zip(before,after) where a != b {
        guard a.last?.isLetter == true, b.last == "." || b.last == ",", b.dropLast() == a else { return nil }
    }
    return candidate
}

@main enum Compare {
    static func main() throws {
        let args = CommandLine.arguments
        let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        let entries = try JSONDecoder().decode([Example].self, from: data)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = calendar.timeZone
        func scheduled(_ t: EntryTaskCandidate) -> String {
            format.dateFormat = t.dateOnly ? "yyyy-MM-dd" : "yyyy-MM-dd'T'HH:mm"
            return t.due.map(format.string(from:)) ?? ""
        }
        var predictions: [String: [String: Any]] = [:]
        if args.count > 2 {
            let raw = try Data(contentsOf: URL(fileURLWithPath: args[2]))
            guard let rows = try JSONSerialization.jsonObject(with: raw) as? [[String: Any]] else { exit(1) }
            for row in rows where row["ok"] as? Bool == true {
                if let id = row["id"] as? String { predictions[id] = row["output"] as? [String: Any] }
            }
        }
        let rows: [[String: Any]] = try entries.map { entry in
            let t = DispatchTime.now().uptimeNanoseconds
            let native = try LocalEntryAnalyzer().analyze(text: entry.text, voice: entry.voice, created: date, calendar: calendar)
            let selected = args.count > 2 && (args.count == 3 || entry.eligible)
            let replacement = selected ? validatedReading(predictions[entry.id]?["reading"], source: entry.text) : nil
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
            let tasks = native.tasks.map { [$0.quote, $0.title, scheduled($0), $0.notify] as [Any] }
            var result: [String: Any] = ["reading": replacement ?? native.reading, "tasks": tasks,
                "moods": native.feelings.map { [$0.quote,$0.label] }, "done": native.completions, "progress": [String]()]
            #if !FROZEN
            result["progress"] = native.progress
            #endif
            return ["id":entry.id, "ok":true, "output":result, "native_ms":elapsed,
                    "selected":selected, "changed":replacement != nil && replacement != native.reading]
        }
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: rows, options: .sortedKeys))
    }
}
