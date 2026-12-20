import Foundation
import SQLite3

enum ProgressKind: String, Sendable {
    case started, activity, planned, learned, partial, attempted, paused, completed, resumed, cancelled
}

struct ProgressObservation: Sendable {
    let kind: ProgressKind
    let quote: String
    let project: String?
    let identity: String
    let timing: String
    let repeated: Bool
    var alias: String? = nil
    var scope = "unknown"
    var dispute: String? = nil
    var introduction = false
}

protocol ProgressExtracting: Sendable {
    func observations(in text: String) -> [ProgressObservation]
}

func projectKey(_ title: String) -> String {
    let words = title.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: \.isWhitespace)
    return (words.first == "project" ? words.dropFirst() : words[...]).joined(separator: " ")
}

/// A narrow grammar over the saved words. No proposals from the reading copy
/// or an alternate analyzer. Abstain across ambiguous speakers or retractions.
struct LocalProgressExtractor: ProgressExtracting {
    private static let veto = try! NSRegularExpression(pattern:
        #"(?i)["“”?]|\b(if|fiction|character|script|example|dialogue|story|wish|dream\w*|imagin\w*|pretend\w*|hypothetical\w*|would|could have|might|maybe|probably|almost|nearly|joking|joke|kidding|in my head|correction|scratch that|take that back|i lied|turns out|on second thought|i was wrong|i meant|just a dream|didn['’]t|did not|never|wasn['’]t|haven['’]t|not really|not yet|just kidding|said|told|wrote that|remember|recap|as i mentioned|looking back)\b"#)
    private static let opening = try! NSRegularExpression(pattern:
        #"(?i)^(?:(?:um|uh|oh|right|so|well|guess what)[, ]+)?(?:(?:today|yesterday|this morning|tonight|after a (?:long )?break|at work|after work|this evening)[, ]+)?i(?:(?=['’]m (?:shelving|putting|taking|going)|['’]ll )|(?:['’]ve| have)?\s+)(?:(?:finally|just|successfully|also|really|only|still|even|did)\s+)*"#)
    private static let nonliteral = try! NSRegularExpression(pattern:
        #"(?i)\b(?:if|unless|would|could have|should have|as if|told|says?|said|quoted?|wrote that|character|script|fiction|story|dialogue|suppose|wish\w*|hop(?:e|ed|ing)|thought|think|guess that|pretend\w*|dream\w*|imagin\w*|in my head|in my mind|jok\w*|kidding|not sure|unsure|uncertain|supposed|what if|example|remember(?:ed)?|looking back|recap|as i mentioned)\b"#)
    // Subjectless diary fragments have weaker attribution. Keep the excerpt
    // tentative and never select it as a direct self-report.
    private static let diary = try! NSRegularExpression(pattern:
        #"(?i)^(?:(?:finally|just|also|today|yesterday|then|and|well|so|still|at last|changed my mind)[, ]+)*(?=(?:starting|started|began|finished|completed|shipped|submitted|delivered|learned|learnt|resumed|returned to|tried|worked on|taking a break from|back at it with|going to|plan is to|paused|postponed|gave up on|stopped working on|got halfway through|spent|practiced|practised|made progress on)\b)"#)
    private static let attribution = try! NSRegularExpression(pattern:
        #"(?i)\b(?:he|she|they|says?|said|writes?|wrote|texted|reports?|reported|told|asked|friend|cousin|sister|brother|wife|husband|mom|dad|example|character|quote|fiction|story)\b"#)
    private static let sentences = try! NSRegularExpression(pattern: #"[^.!?;\n]+[?]?"#)
    private static let boundaries = try! NSRegularExpression(pattern:
        #"(?i)(?:,\s*|\s+(?:(?:and|but|then|so|and then)\s+)?)(?=(?:i(?:['’]ve|['’]m)?\s+(?:finally |also |just |only )?(?:didn['’]t|haven['’]t|started|began|worked|finished|graduated|completed|delivered|passed|learned|learnt|submitted|sent|shipped|paused|resumed|tried|made|got|felt|was|am|think|plan|need|want)\b|maybe\b|actually[ ,]|no,|scratch that|i was wrong))|\s+and\s+(?=(?:graduated|completed|delivered|finished|learned|passed|submitted|published|shipped|started|resumed|won)\b)"#)
    private static let denial = try! NSRegularExpression(pattern:
        #"(?i)^(?:(?:actually|correction|no|turns out|wait)[,: ]+)?i (?:really |actually )?(?:didn['’]t|did not|never|haven['’]t|have not) (?:actually |really |yet )?(finish(?:ed)?|complete[d]?|submit(?:ted)?|ship(?:ped)?|deliver(?:ed)?) (.+)$"#)
    private static let aliasForm = try! NSRegularExpression(pattern:
        #"(?i)^(.+?)(?:,? (?:also known as|aka|which i call|short for) | \((?:aka )?)([\p{L}\d-]+(?: [\p{L}\d-]+){0,2})\)?$"#)
    private static let generic = Set("""
        a an the my this it that work working school home project projects job class course training practice running
        reading writing painting gym cooking lunch dinner walking learning coding exercise homework report thesis
        assignment routine today yesterday tomorrow again something everything music book app garden test study research
        yoga beta recorder export feature resume testing coffee town city park office studio library hospital college
        university therapy meditation language classes lessons shopping breakfast errands chores packing meeting
        volunteering sleep journaling studying piano guitar cycling driving travel medicine treatment rehab swimming
        jogging tasks football art
        """.split(whereSeparator: \.isWhitespace).map(String.init))
    private static let qualifier = try! NSRegularExpression(pattern:
        #"(?i)\s+(?:this (?:morning|afternoon|evening)|last night|separately from|until|till|for (?:a|the|two|three|four) (?:day|week|month)|next weekend|today|yesterday|tonight|again|up again|by (?:making|creating|setting|building|writing)|with (?:a|the)|to the printer|after (?:a|the)|next (?:week|month)|but|and i|are done|finished|with some|with the|because)\b.*$"#)
    private static let connector = try! NSRegularExpression(pattern: #"(?i)(?:^|\s+)(?:for|on|in|of)\s+"#)

    private func title(_ target: String, kind: ProgressKind, verb: String) -> (String?, String?, Bool, Bool) {
        var value = target
        var alias: String?
        if kind == .started, let match = Self.aliasForm.firstMatch(in: target, range: NSRange(location: 0, length: target.utf16.count)) {
            value = (target as NSString).substring(with: match.range(at: 1))
            alias = (target as NSString).substring(with: match.range(at: 2))
        }
        let range = NSRange(location: 0, length: value.utf16.count)
        value = Self.qualifier.stringByReplacingMatches(in: value, range: range, withTemplate: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        if kind == .planned {
            value = value.replacingOccurrences(of: #"(?i)^(?:test|launch|finish|resume|release|complete|build) "#,
                                               with: "", options: .regularExpression)
        }
        if verb.hasPrefix("picked") && value.hasSuffix(" up") { value.removeLast(3) }
        if kind == .started && value.lowercased().hasPrefix("project ") {
            value = String(value.prefix { !",—:(".contains($0) }).trimmingCharacters(in: .whitespaces)
        }
        if kind == .paused, let marker = value.range(of: " on hold", options: .caseInsensitive) {
            value = String(value[..<marker.lowerBound])
        }
        let joins = Self.connector.matches(in: value, range: NSRange(location: 0, length: value.utf16.count))
        let prefix = joins.last.map { (value as NSString).substring(to: $0.range.location) } ?? ""
        if let last = joins.last { value = (value as NSString).substring(from: NSMaxRange(last.range)) }
        let direct = joins.isEmpty
        value = value.replacingOccurrences(of: #"(?i)^(?:working on |work on |(?:a |my |the )?(?:new )?project (?:called |named ))"#, with: "", options: .regularExpression)
        let explicit = value.lowercased().hasPrefix("project ")
        let key = projectKey(value)
        let words = key.split(separator: " ").map(String.init)
        guard !words.isEmpty, words.count <= 4, key.count <= 64,
              !words.contains(where: { ["and","or","for","from","at","with","in","on","to","by","is","was","my","the","a","an","it","of"].contains($0) }),
              words.allSatisfy({ $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }),
              !prefix.lowercased().contains("project "),
              !["draft","module","feature","component","prototype","chapter","section","page","part","milestone","layout"].contains(words.last!),
              !words.first!.hasSuffix("ing") || explicit,
              explicit || (!Self.generic.contains(key) && !Self.generic.contains(words.first!) &&
                           !words.last!.hasSuffix("ing")) else { return (nil,nil,false,false) }
        if !explicit {
            if direct && kind == .learned { return (nil,nil,false,false) }
            // Recipients, destinations and companions are not project evidence.
            if ["called","met","visited","returned to","went back to","moved into","sent","delivered","signed","passed","graduated"].contains(verb) && direct { return (nil,nil,false,false) }
            if !direct && prefix.lowercased().range(of: #"\b(gift|flowers|birthday|cake|letter|email|lunch|dinner|card|message|present|ride|coffee|trip|train|walk|friend|sister|brother|client|meeting)\b"#, options: .regularExpression) != nil { return (nil,nil,false,false) }
            if !direct && kind == .started && !verb.contains("first") && prefix.lowercased() != "working" { return (nil,nil,false,false) }
        }
        if let raw = alias, Self.generic.contains(projectKey(raw)) || projectKey(raw) == key || projectKey(raw).isEmpty { alias = nil }
        return (value, alias, explicit || kind == .started, direct)
    }

    private static let rules: [(ProgressKind, NSRegularExpression)] = [
        (.paused, #"(?:am |['’]m )?(?:putting(?= .+ on hold)|taking a break from)|paused|postponed|put off|took a break from|put on hold|shelved|stopped working on"#),
        (.cancelled, #"am shelving|['’]m shelving|cancelled|canceled|abandoned|dropped|called off|gave up on|decided against"#),
        (.attempted, #"tried to|tried|had a go at|attempted|couldn['’]t finish|could not finish|failed to finish"#),
        (.planned, #"['’]ll|(?:['’]m )?going to|plan is to|scheduled|put a date in (?:my|the) (?:diary|calendar) to|plan to|intend to|want to|need to|hope to|decided to|am going to|will"#),
        (.resumed, #"back at it with|resumed|picked(?= .+ up again)|returned to|got back to|went back to|picked up again|restarted"#),
        (.learned, #"can (?:read|play|use|speak)(?= .+ now$)|learned|learnt|taught myself|mastered|figured out"#),
        (.started, #"starting|started|began|kicked off|made a start on|set up|made (?:my|the) first (?:working )?(?:folder|repository|workspace)"#),
        (.partial, #"(?:now have|got|finished|completed) (?:one|two|three|four|five|six|\d+) of|made (?:some |good )?progress on|got halfway through|(?:finished|completed|wrote|read) (?:half|part|some|most|\d+%|\d+ of)(?: of)?|am halfway through|got halfway into|managed half of|made it halfway through"#),
        (.completed, #"ran(?= .+ without stopping)"#),
        (.activity, #"spent .{1,40} [a-z]+ing|worked on|practiced|practised|continued|studied|went for|trained for|ran|read|wrote|painted|volunteered at"#),
        (.completed, #"managed to (?:finish|complete|deliver|publish|pass|submit|ship)|wrapped up|handed in|released|published|turned in|exported|handed over|sent|graduated|finished|completed|delivered|shipped|passed|won|earned|submitted|published|built|launched|released|received|got my first job|got hired|got my (?:driver['’]s |driving )?licen[cs]e|got promoted|got married|got certified|moved into|signed|fixed"#)
    ].map { ($0, try! NSRegularExpression(pattern: "(?i)^(?:\($1))(?= |$)")) }

    func observations(in text: String) -> [ProgressObservation] {
        guard text.utf8.count <= 16_384 else { return [] }
        var result = [ProgressObservation]()
        var quoted = false, reportedSpeech = false, priorAttribution = false
        for match in Self.sentences.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).prefix(64) {
            let line = (text as NSString).substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            let wasQuoted = quoted || reportedSpeech
            let ambiguousSpeaker = priorAttribution
            priorAttribution = Self.attribution.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)) != nil
            reportedSpeech = line.hasSuffix(":") || line.lowercased().hasSuffix(" said")
            let marks = line.filter { "\"“”".contains($0) }.count
            if marks % 2 == 1 { quoted.toggle() }
            guard !wasQuoted, marks == 0, !line.hasSuffix("?"), !line.isEmpty, line.utf8.count <= 2048 else { continue }
            if Self.nonliteral.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)) != nil {
                if ReviewAnalysis.retractsReport(line), !result.isEmpty { result.removeLast() }
                continue
            }
            if ReviewAnalysis.retractsReport(line), let last = result.last, last.dispute == nil {
                if !(ReviewAnalysis.deniesOnlyCompletion(line) && [.partial,.started,.activity].contains(last.kind)) {
                    result.removeLast()
                }
                if !line.lowercased().hasPrefix("i ") && Self.denial.firstMatch(in: line,
                    range: NSRange(location: 0, length: line.utf16.count)) == nil { continue }
            }
            let range = NSRange(location: 0, length: line.utf16.count)
            let isDenial = Self.denial.firstMatch(in: line, range: range) != nil
            let edges = (isDenial ? [] : Self.boundaries.matches(in: line, range: range).map(\.range)) + [NSRange(location: range.length, length: 0)]
            var start = 0, coordinated = false
            for edge in edges {
                let fragment = (line as NSString).substring(with: NSRange(location: start, length: edge.location-start))
                let quote = fragment.trimmingCharacters(in: CharacterSet(charactersIn: " ,\t"))
                let inherits = coordinated
                coordinated = false
                let conjunction = (line as NSString).substring(with: edge).trimmingCharacters(in: .whitespaces).lowercased()
                start = NSMaxRange(edge)
                if quote.isEmpty { continue }
                let bounds = NSRange(location: 0, length: quote.utf16.count)
                if quote != line && (ReviewAnalysis.retractsReport(quote) || ["no","actually","wait"].contains(quote.lowercased())) {
                    if let previous = result.last, previous.dispute == nil,
                       !(ReviewAnalysis.deniesOnlyCompletion(quote) && [.partial,.started,.activity].contains(previous.kind)) {
                        result.removeLast()
                    }
                    if !isDenial && (quote.lowercased().hasPrefix("actually") || quote.lowercased().hasPrefix("no,")) { continue }
                }
                if let negative = Self.denial.firstMatch(in: quote, range: bounds) {
                    let token = (quote as NSString).substring(with: negative.range(at: 1)).lowercased()
                    let action = token.hasPrefix("submit") ? "submitted" : token.hasPrefix("ship") ? "shipped" :
                        token.hasPrefix("deliver") ? "delivered" : "completed"
                    let object = (quote as NSString).substring(with: negative.range(at: 2))
                    let identity = "completed|" + action + "|" + object
                    result.removeAll { $0.identity.lowercased() == identity.lowercased() }
                    if object.count > 2, !ReviewAnalysis.unsafeCompletion(object) {
                        result.append(ProgressObservation(kind: .attempted, quote: quote, project: nil, identity: identity,
                            timing: "reported", repeated: false, dispute: identity))
                    }
                    continue
                }
                let lead = Self.opening.firstMatch(in: quote, range: bounds)
                let diary = ambiguousSpeaker || priorAttribution || inherits ? nil : Self.diary.firstMatch(in: quote, range: bounds)
                let body = (quote as NSString).substring(from: lead?.range.length ?? diary?.range.length ?? 0)
                if lead == nil && !inherits && diary == nil {
                    // A first-person fragment inside another speaker's report or
                    // a condition must not acquire independent authority.
                    if Self.veto.firstMatch(in: quote, range: bounds) != nil || quote.hasSuffix(":") { break }
                    continue
                }
                if Self.veto.firstMatch(in: quote, range: bounds) != nil { continue }
                guard var item = parse(body, quote: quote) else { continue }
                if diary != nil { item.scope = "inferred." + item.scope }
                if ![.attempted,.partial,.activity,.started].contains(item.kind) && quote.lowercased().contains(" but ") { continue }
                if result.count < 12 { result.append(item) }
                coordinated = conjunction == "and" && ![.attempted,.planned,.cancelled,.paused].contains(item.kind)
            }
        }
        return Array(result.prefix(12))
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
            guard !target.isEmpty || ReviewAnalysis.isLifeMilestone("I " + body) else { return nil }
            if kind == .completed && ReviewAnalysis.unsafeCompletion(quote) { return nil }
            if verb.hasPrefix("got ") && kind == .completed && !ReviewAnalysis.isLifeMilestone("I " + body) { return nil }
            let (project, alias, introduced, direct) = title(rest, kind: kind, verb: verb)
            let scope: String
            if kind == .paused { scope = "paused" }
            else if kind != .completed { scope = "activity" }
            else if ReviewAnalysis.isLifeMilestone("I " + body) { scope = "life" }
            else if project != nil && direct && ["finished","completed","wrapped up"].contains(verb) { scope = "whole" }
            else { scope = "component" }
            // An unresolved pronoun cannot identify an accomplishment.
            if kind == .completed && ["it", "this", "that", "them", "everything"].contains(target.lowercased()) { return nil }
            let action = verb == "finished" ? "completed" : verb
            let key = [kind.rawValue, action, target].joined(separator: "|")
            return ProgressObservation(kind: kind, quote: quote, project: project, identity: key,
                                       timing: timing, repeated: lower.hasSuffix(" again") || lower.contains(" another "),
                                       alias: alias, scope: scope, introduction: introduced)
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
    let scope: String
    let identity: String
    let revision: Int64

    var inferred: Bool { scope.hasPrefix("inferred.") }

    var outcome: String {
        guard kind == .completed else { return kind.rawValue }
        if scope == "life" { return "life" }
        if project != nil { return scope == "whole" ? "project" : "component" }
        return "achievement"
    }
}

struct ProgressPeriod: Sendable {
    let achievements: [ProgressEvent]
    let openReports: [ProgressEvent]
    // Internal only. No automatic observation can authorize future delivery.
    var confirmedAchievements: [ProgressEvent] { achievements.filter(\.confirmed) }
}

extension JournalStore {
    private struct Membership {
        let key: String
        let title: String
    }

    /// Resolve only exact keys or a unique explicit alias. A competing direct
    /// title or another owner makes an alias ambiguous. No transitive lookup.
    private func membership(_ key: String) throws -> Membership? {
        let direct = try rows("""
            SELECT project FROM allowed_progress WHERE introduced=1 AND project_key=?
            LIMIT 1
            """, [.text(key)], { string($0, 0) }).first
        let aliases = try rows("""
            SELECT project_key,project FROM allowed_progress WHERE introduced=1 AND alias_key=? LIMIT 9
            """, [.text(key)], { Membership(key: string($0, 0), title: string($0, 1)) })
        if let direct { return aliases.isEmpty ? Membership(key: key, title: direct) : nil }
        guard let owner = aliases.first, aliases.count <= 8,
              aliases.allSatisfy({ $0.key == owner.key }),
              try rows("SELECT 1 FROM allowed_progress WHERE alias_key=? LIMIT 1",
                       [.text(owner.key)], { _ in true }).isEmpty else { return nil }
        return owner
    }

    func progressEvents(relatedTo seed: UUID? = nil, limit: Int = 32) throws -> [ProgressEvent] {
        try lock.withLock {
            try transaction(readOnly: true) { try readProgress(seed: seed, limit: limit) }
        }
    }

    /// Report windows use saved local days, never infer an event date from
    /// absence. Open reports are observations, not a current task status.
    func progressPeriod(from start: Date, until end: Date, calendar: Calendar) throws -> ProgressPeriod {
        let events = try lock.withLock {
            try transaction(readOnly: true) { try readPeriod(from: start, until: end, calendar: calendar) }
        }
        let eligible = events.filter { !$0.inferred || $0.confirmed }
        return ProgressPeriod(achievements: eligible.filter { [.completed,.learned,.started,.resumed,.partial].contains($0.kind) },
                              openReports: eligible.filter { [.attempted,.planned,.paused].contains($0.kind) })
    }

    // Caller holds the store lock and snapshot, including any policy checks.
    func readPeriod(from start: Date, until end: Date, calendar: Calendar, weekly: Bool = false) throws -> [ProgressEvent] {
        guard end > start, end.timeIntervalSince(start) <= 32 * 86400 else { throw MemoryStoreError.invalid }
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        func day(_ date: Date) -> String {
            String(format: "%04d-%02d-%02d", local.component(.year, from: date),
                   local.component(.month, from: date), local.component(.day, from: date))
        }
        return try readProgress(seed: nil, limit: 100, days: (day(start),day(end)), weekly: weekly)
    }

    private func readProgress(seed: UUID?, limit: Int, days: (String,String)? = nil, weekly: Bool = false) throws -> [ProgressEvent] {
        var filter = "", args: [Value] = []
        if let seed {
            guard let pair = try rows("SELECT project_key,linked_project FROM permitted_progress WHERE memory_id=?",
                                      [.uuid(seed)], { (string($0, 0),string($0, 1)) }).first else { return [] }
            if pair.0.isEmpty {
                guard !pair.1.isEmpty else { return [] }
                filter = "WHERE project_key IS NULL AND linked_project=? AND memory_id<>?"
                args = [.text(pair.1),.uuid(seed)]
            } else {
                guard let owner = try membership(pair.0) else { return [] }
                let aliases = try rows("""
                    SELECT alias_key FROM allowed_progress WHERE introduced=1 AND project_key=?
                    AND alias_key IS NOT NULL LIMIT 8
                    """, [.text(owner.key)], { string($0, 0) })
                var keys = [owner.key]
                for alias in Set(aliases) where try membership(alias)?.key == owner.key { keys.append(alias) }
                filter = "WHERE project_key IN (" + keys.map { _ in "?" }.joined(separator: ",") + ") AND memory_id<>?"
                args = keys.map(Value.text) + [.uuid(seed)]
            }
        } else if let days {
            filter = "WHERE event_day>=? AND event_day<?"
            args = [.text(days.0),.text(days.1)]
            if weekly {
                // Even a confirmed observation with a subsequent dispute stays quiet.
                filter += " AND NOT EXISTS (SELECT 1 FROM progress_disputes d WHERE d.memory_id=permitted_progress.memory_id)"
            }
        }
        args.append(.integer(Int64(min(100, max(0, limit)))))
        var names = [String:String]()
        return try rows("""
            SELECT memory_id,entry_id,kind,text,linked_project,event_day,timing,confirmed,project_key,scope,identity_key,revision
            FROM permitted_progress \(filter) ORDER BY event_day DESC,reported DESC,ordinal,memory_id LIMIT ?
            """, args) { row in
                guard let id = UUID(uuidString: string(row, 0)), let entry = UUID(uuidString: string(row, 1)),
                      let kind = ProgressKind(rawValue: string(row, 2)) else { throw JournalStoreError.database(SQLITE_CORRUPT) }
                let key = string(row, 8), scope = string(row, 9)
                if !key.isEmpty && names[key] == nil { names[key] = try membership(key)?.title ?? "" }
                let title = names[key] ?? string(row, 4)
                return ProgressEvent(id: id, source: entry, kind: scope.hasSuffix("paused") ? .paused : kind, quote: string(row, 3),
                    project: title.isEmpty ? nil : title, day: string(row, 5), timing: string(row, 6),
                    confirmed: sqlite3_column_int(row, 7) != 0, scope: scope, identity: string(row, 10),
                    revision: sqlite3_column_int64(row, 11))
            }
    }
}
