import Foundation
import SQLite3

enum ProgressKind: String, Sendable {
    case started, activity, planned, learned, partial, attempted, completed, resumed, cancelled
}

struct ProgressObservation: Sendable {
    let kind: ProgressKind
    let quote: String
    let project: String?
    let identity: String
    let timing: String
    let repeated: Bool
}

protocol ProgressExtracting: Sendable {
    func observations(in text: String) -> [ProgressObservation]
}

/// A narrow grammar over the saved words. No proposals from the reading copy
/// or an alternate analyzer. Abstain across ambiguous speakers or retractions.
struct LocalProgressExtractor: ProgressExtracting {
    private static let veto = try! NSRegularExpression(pattern:
        #"(?i)["“”?]|\b(if|fiction|character|script|example|dialogue|story|wish|dream\w*|imagin\w*|pretend\w*|hypothetical\w*|would|could have|might|maybe|probably|almost|nearly|joking|joke|kidding|in my head|actually|correction|scratch that|take that back|i lied|turns out|on second thought|i was wrong|i meant|just a dream|didn['’]t|did not|never|wasn['’]t|haven['’]t|not really|not yet|just kidding|said|told|wrote that|remember|recap|as i mentioned|looking back)\b"#)
    private static let split = try! NSRegularExpression(pattern: #"(?i)\s+and\s+(?=(?:i\s+)?(?:graduated|completed|delivered|finished|learned|passed|submitted|published|shipped|started|resumed|won)\b)"#)
    private static let opening = try! NSRegularExpression(pattern:
        #"(?i)^(?:(?:um|uh|oh|right|so|well|guess what)[, ]+)?(?:(?:today|yesterday|this morning|tonight|after a (?:long )?break)[, ]+)?i(?:(?=['’]m shelving)|(?:['’]ve| have)?\s+)(?:(?:finally|just|successfully|also|really)\s+)*"#)
    private static let projectName = try! NSRegularExpression(pattern:
        #"(?:^| )(Project [\p{Lu}\d][\p{L}\d-]*(?: [\p{Lu}\d][\p{L}\d-]*){0,3})$"#)
    // Preserve spaces and case. A title mentioned as the object of work
    // remains unlinked until a matching project start is independently visible.
    private static let bareTitle = try! NSRegularExpression(pattern:
        #"^([\p{Lu}][\p{L}\d-]+(?: [\p{Lu}][\p{L}\d-]+){1,3})(?= by | this |$)"#)
    private static let workTitle = try! NSRegularExpression(pattern:
        #"(?: for | on | in |^)([\p{Lu}][\p{L}\d-]+(?: [\p{Lu}][\p{L}\d-]+){1,3})(?= this | today| again| up again|$)"#)
    private static let rules: [(ProgressKind, NSRegularExpression)] = [
        (.cancelled, #"am shelving|['’]m shelving|cancelled|canceled|abandoned|dropped|called off|gave up on|decided against"#),
        (.attempted, #"tried to|tried|had a go at|attempted|couldn['’]t finish|could not finish|failed to finish"#),
        (.planned, #"scheduled|put a date in (?:my|the) (?:diary|calendar) to|plan to|intend to|want to|need to|hope to|decided to|am going to|will"#),
        (.resumed, #"resumed|picked(?= .+ up again)|returned to|got back to|went back to|picked up again|restarted"#),
        (.learned, #"can (?:read|play|use|speak)(?= .+ now$)|learned|learnt|mastered|figured out"#),
        (.started, #"started|began|kicked off|made a start on"#),
        (.partial, #"(?:now have|got|finished|completed) (?:one|two|three|four|five|six|\d+) of|made (?:some |good )?progress on|got halfway through|(?:finished|completed|wrote|read) (?:half|part|some|most|\d+%|\d+ of)(?: of)?|am halfway through"#),
        (.completed, #"ran(?= .+ without stopping)"#),
        (.activity, #"spent .{1,40} [a-z]+ing|worked on|practiced|practised|continued|studied|went for|trained for|ran|read|wrote|painted|volunteered at"#),
        (.completed, #"managed to (?:finish|complete|deliver|publish|pass|submit|ship)|exported|handed over|sent|graduated|finished|completed|delivered|shipped|passed|won|earned|submitted|published|built|launched|released|received|got my first job|got hired|moved into|signed|fixed"#)
    ].map { ($0, try! NSRegularExpression(pattern: "(?i)^(?:\($1))(?= |$)")) }

    func observations(in text: String) -> [ProgressObservation] {
        guard text.utf8.count <= 16_384,
              Self.veto.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) == nil else { return [] }
        var result = [ProgressObservation]()
        for sentence in text.split(whereSeparator: { ".!\n;".contains($0) }).prefix(64) {
            let line = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.utf8.count <= 512, !line.lowercased().contains(" except ") else { continue }
            // Keep the attempt when the following clause describes failure.
            let hasContrast = line.lowercased().contains(" but ")
            let bounds = NSRange(location: 0, length: line.utf16.count)
            guard let lead = Self.opening.firstMatch(in: line, range: bounds) else { continue }
            var start = 0
            var offset = lead.range.length
            for end in Self.split.matches(in: line, range: bounds).map(\.range) + [NSRange(location: bounds.length, length: 0)] {
                guard end.location - start >= offset else { break }
                let quote = (line as NSString).substring(with: NSRange(location: start, length: end.location-start))
                let body = (quote as NSString).substring(from: offset)
                guard let item = parse(body, quote: quote) else { break }
                guard !hasContrast || item.kind == .attempted else { break }
                result.append(item)
                if result.count >= 12 { return result }
                if item.kind == .planned || item.kind == .attempted || item.kind == .cancelled { break }
                start = NSMaxRange(end)
                offset = (line as NSString).substring(from: start).lowercased().hasPrefix("i ") ? 2 : 0
            }
        }
        return result
    }

    private func parse(_ body: String, quote: String) -> ProgressObservation? {
        let bounds = NSRange(location: 0, length: body.utf16.count)
        let lower = quote.lowercased()
        guard lower.range(of: #"\b(nothing|no|not(?! finish)|almost|partially|partly|nearly|sort of|only imagined|that|before stopping|until i|tomorrow|will have|was going to|and then)\b"#,
                          options: .regularExpression) == nil else { return nil }
        let yesterday = lower.hasPrefix("yesterday") || quote.hasSuffix(" yesterday")
        let today = lower.hasPrefix("today") || quote.hasSuffix(" today")
        guard !yesterday || !today else { return nil }
        let timing = yesterday ? "yesterday" : today ? "today" : "reported"
        for (kind, pattern) in Self.rules {
            guard let match = pattern.firstMatch(in: body, range: bounds) else { continue }
            let verb = (body as NSString).substring(with: match.range).lowercased()
            let rest = (body as NSString).substring(from: match.range.length).trimmingCharacters(in: .whitespaces)
            let target = rest.replacingOccurrences(of: #"(?:^| +)(?:today|yesterday|again|this morning|tonight)$"#,
                                                   with: "", options: .regularExpression)
            guard !target.isEmpty || ["graduated","got hired","got my first job"].contains(verb) else { return nil }
            let name = Self.projectName.firstMatch(in: target, range: NSRange(location: 0, length: target.utf16.count))
            var project: String?
            if let name {
                let prefix = (target as NSString).substring(to: name.range(at: 1).location)
                if (prefix.isEmpty || [" for "," on "," of "," in "," to "].contains(where: prefix.hasSuffix)),
                   !prefix.lowercased().contains("project ") {
                    project = (target as NSString).substring(with: name.range(at: 1))
                }
            }
            if project == nil && !target.lowercased().contains("project ") {
                let title = kind == .started ? Self.bareTitle : Self.workTitle
                if let match = title.firstMatch(in: target, range: NSRange(location: 0, length: target.utf16.count)) {
                    project = (target as NSString).substring(with: match.range(at: 1))
                }
            }
            // An unresolved pronoun cannot identify an accomplishment.
            if kind == .completed && ["it", "this", "that", "them", "everything"].contains(target.lowercased()) { return nil }
            let action = verb == "finished" ? "completed" : verb
            let key = [kind.rawValue, action, target].joined(separator: "|")
            return ProgressObservation(kind: kind, quote: quote, project: project, identity: key,
                                       timing: timing, repeated: lower.hasSuffix(" again") || lower.contains(" another "))
        }
        return nil
    }
}

struct ProgressEvent: Sendable {
    let id: UUID
    let source: UUID
    let kind: ProgressKind
    let quote: String
    let project: String?
    let day: String
    let timing: String
    let confirmed: Bool
}

extension JournalStore {
    /// A relationship exists only while both endpoints remain permitted.
    /// Exact named membership never implies that a project was completed.
    func progressEvents(relatedTo seed: UUID? = nil, limit: Int = 32) throws -> [ProgressEvent] {
        try lock.withLock {
            let filter = seed == nil ? "" : "WHERE project=(SELECT linked_project FROM permitted_progress WHERE memory_id=?) AND memory_id<>?"
            var args: [Value] = seed.map { [.uuid($0), .uuid($0)] } ?? []
            args.append(.integer(Int64(min(100, max(0, limit)))))
            return try rows("""
                SELECT memory_id,entry_id,kind,text,linked_project,event_day,timing,confirmed FROM permitted_progress
                \(filter) ORDER BY event_day DESC,reported DESC,ordinal,memory_id LIMIT ?
                """, args) { row in
                    guard let id = UUID(uuidString: string(row, 0)), let entry = UUID(uuidString: string(row, 1)),
                          let kind = ProgressKind(rawValue: string(row, 2)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
                    return ProgressEvent(id: id, source: entry, kind: kind, quote: string(row, 3),
                        project: sqlite3_column_type(row, 4) == SQLITE_NULL ? nil : string(row, 4),
                        day: string(row, 5), timing: string(row, 6), confirmed: sqlite3_column_int(row, 7) != 0)
                }
        }
    }
}
