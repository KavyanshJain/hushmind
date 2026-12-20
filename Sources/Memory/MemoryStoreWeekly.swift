import Foundation
import SQLite3
import CryptoKit

/// Fingerprints are private. Keep them inside the encrypted journal.
private func weeklyKey(_ value: String) -> String {
    Data(SHA256.hash(data: Data(value.utf8))).base64EncodedString()
}

enum WeeklyEvidence {
    case confirmed, directReport, inferred, markedDone

    // A checkmark has no renderable action, date or project attribution here.
    static func task(_ task: JournalTask) -> Self? { task.isDone ? .markedDone : nil }
}

struct WeeklyHistory: Codable {
    var events = Set<String>()
    var dismissed = Set<String>()
    var subjects = [String: Date]()
    var lastPresentation: Date?

    mutating func recordPresentation(_ selection: WeeklySelection, at date: Date) {
        for item in selection.items {
            events.formUnion(item.keys)
            subjects[item.subject] = date
        }
        lastPresentation = date
    }
}

struct WeeklySelection {
    struct Item {
        let event: ProgressEvent
        let subject: String
        let keys: Set<String>
        let phrase: String
        let priority: Int
    }
    let items: [Item]

    static func evidence(_ event: ProgressEvent) -> WeeklyEvidence {
        if event.confirmed { return .confirmed }
        // A clause may inherit its speaker from an ambiguous fragment. Without
        // explicit confirmation, require attribution on the excerpt itself.
        let personal = event.quote.range(of: #"(?i)^(?:(?:today|yesterday) )?i "#, options: .regularExpression) != nil
        return event.inferred || event.scope == "unknown" || !personal ? .inferred : .directReport
    }

    // Preserve the verb, object and qualifiers. Reject unsupported grammar
    // instead of trying to infer a missing actor, duration or outcome here.
    private static func phrase(_ event: ProgressEvent) -> String? {
        let quote = event.quote
        guard quote.utf8.count <= 96, quote.range(of: #"^[\p{L}\d %\-]+$"#, options: .regularExpression) != nil,
              quote.range(of: #"(?i)\b(if|but|or|and|unless|maybe|not|never|almost|nearly|might|apparently|tomorrow|next|last|ago|before|would|should|could|they|he|she|we|us|me|mine|myself|you|your|our|probably|perhaps|think|guess|wish|pretend|imagine|dream)\b"#, options: .regularExpression) == nil
        else { return nil }
        var body = quote.replacingOccurrences(of: #"(?i)^(?:(?:today|yesterday) )?i (?:finally |just |also )?"#,
                                             with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i) (today|yesterday)$"#, with: "", options: .regularExpression)
        let stems: [String]
        switch event.kind {
        case .completed: stems = ["graduated","delivered","completed","finished","submitted","fixed","shipped",
                                  "built","published","got married","got hired","got promoted","handed in","launched"]
        case .learned: stems = ["learned","learnt","figured out"]
        case .resumed: stems = ["resumed","got back to","returned to","went back to","restarted"]
        case .partial: stems = ["made progress on","got halfway through","finished half","completed half",
                                "finished part","completed part","managed half of","made it halfway through"]
        case .started: stems = ["started","began","made a start on"]
        case .attempted: stems = ["tried to","attempted"]
        default: return nil
        }
        let lower = body.lowercased()
        let result = event.kind == .completed && lower.range(
            of: #"^got [\p{L}\d -]+ (?:done|working|running)$"#, options: .regularExpression) != nil
        guard result || stems.contains(where: { lower.hasPrefix($0 + " ") || (lower == $0 && event.scope == "life") })
        else { return nil }
        body = body.replacingOccurrences(of: #"(?i)\bmy\b"#, with: "your", options: .regularExpression)
        return body.prefix(1).lowercased() + body.dropFirst()
    }

    private static func subject(_ event: ProgressEvent) -> (String, String) {
        // Identity comes from the observation, never the template or memory UUID alone.
        var object = event.identity.split(separator: "|", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        if let project = event.project {
            object = object.replacingOccurrences(of: #"(?i) (?:for|on|in) .+$"#, with: "", options: .regularExpression)
            return ("project:" + projectKey(project), memoryKey(object))
        }
        object = object.replacingOccurrences(of: #"(?i)^(?:the|a|an|my) "#, with: "", options: .regularExpression)
        if object.isEmpty { object = event.identity }
        return ("activity:" + memoryKey(object), "")
    }

    static func pick(_ events: [ProgressEvent], provisional: Bool, history: WeeklyHistory,
                     at now: Date, cooldown: TimeInterval) -> Self? {
        // Keep Foundation's temporary strings scoped to this bounded pass,
        // even on a worker with a long-lived autorelease pool.
        autoreleasepool { rank(events.prefix(100), provisional, history, now, cooldown) }
    }

    private static func rank(_ bounded: ArraySlice<ProgressEvent>, _ provisional: Bool,
                             _ history: WeeklyHistory, _ now: Date, _ cooldown: TimeInterval) -> Self? {
        let held = Set(bounded.filter { [.cancelled,.paused].contains($0.kind) }.map { subject($0).0 })
        var candidates = [Item]()
        for event in bounded {
            guard event.confirmed || (provisional && evidence(event) == .directReport),
                  let phrase = phrase(event) else { continue }
            let (topic, object) = subject(event)
            let subjectKey = weeklyKey(topic)
            guard !held.contains(topic), !history.dismissed.contains(subjectKey),
                  history.subjects[subjectKey].map({ now.timeIntervalSince($0) >= max(0, cooldown) }) ?? true
            else { continue }
            let repeatMarker = phrase.lowercased().hasSuffix(" again") || phrase.lowercased().contains(" another ")
            let suffix = repeatMarker ? "|" + event.day : ""
            let keys: Set<String> = [weeklyKey(event.id.uuidString), weeklyKey(event.identity.lowercased() + suffix),
                weeklyKey([topic, event.kind.rawValue, object].joined(separator: "|") + suffix)]
            guard keys.isDisjoint(with: history.events) else { continue }
            let rank: Int
            switch event.kind {
            case .completed: rank = event.scope == "life" ? 0 : 1
            case .resumed, .learned: rank = 2
            case .partial: rank = 3
            case .started: rank = 4
            case .attempted: rank = 5
            default: continue
            }
            candidates.append(Item(event: event, subject: subjectKey, keys: keys, phrase: phrase, priority: rank))
        }
        let ordered = candidates.sorted { $0.priority < $1.priority }
        guard let first = ordered.first, first.priority < 5 else { return nil }
        let second = ordered.dropFirst().first {
            $0.keys.isDisjoint(with: first.keys) && $0.event.confirmed == first.event.confirmed &&
            ($0.subject != first.subject || ($0.event.kind == .attempted && $0.event.day <= first.event.day))
        }
        return Self(items: [first] + (second.map { [$0] } ?? []))
    }

    var text: String {
        let first = items[0]
        if items.count == 2 {
            let other = items[1]
            if other.event.kind == .attempted {
                return "You \(other.phrase). You also \(first.phrase)."
            }
            let when = items.allSatisfy { $0.event.timing != "reported" } ? " this week" : ""
            return "You \(first.phrase)\(when) and \(other.phrase)."
        }
        let when = first.event.timing == "reported" ? "" : " this week"
        if first.event.kind == .partial { return "A step worth noticing\(when) — you \(first.phrase)." }
        return "You \(first.phrase)\(when)."
    }
}

/// A neutral lock-screen request. No user
/// content or source identifiers.
struct WeeklyNotice {
    let body = "Your weekly check-in is ready in Hushmind."
}

struct WeeklyPolicy {
    var optedIn = false
    var quietStart = 21
    var quietEnd = 9
    var cooldown: TimeInterval = 14 * 86400

    func permits(_ date: Date, calendar: Calendar, history: WeeklyHistory) -> Bool {
        guard optedIn, (0..<24).contains(quietStart), (0..<24).contains(quietEnd),
              quietStart != quietEnd, cooldown.isFinite, cooldown >= 0,
              let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return false }
        if let last = history.lastPresentation,
           last >= week.start || date.timeIntervalSince(last) < 6 * 86400 { return false }
        let hour = calendar.component(.hour, from: date)
        return quietStart > quietEnd ? hour >= quietEnd && hour < quietStart : hour < quietStart || hour >= quietEnd
    }
}

struct WeeklyTicket: Equatable, Codable {
    fileprivate let week: DateInterval
    fileprivate let policy: [Int64]
    fileprivate let evidence: [String]
}

extension JournalStore {
    /// Store lock spans the permission check, period query and final decision.
    /// The ticket holds no wording. No provisional store reads in the Lab UI.
    private func withWeekly<T>(at now: Date, calendar: Calendar, provisional: Bool,
                               history: WeeklyHistory, cooldown: TimeInterval,
                               _ consume: (WeeklyTicket, WeeklySelection) throws -> T?) throws -> T? {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return nil }
        return try lock.withLock {
            try transaction(readOnly: true) {
                guard let policy = try rows("""
                    SELECT epoch,consent_revision,barrier FROM memory_policy WHERE enabled AND NOT paused
                    """, [], { row in (0...2).map { sqlite3_column_int64(row, $0) } }).first else { return nil }
                let events = try readPeriod(from: week.start, until: week.end, calendar: calendar, weekly: true)
                guard let selection = WeeklySelection.pick(events, provisional: provisional, history: history,
                                                           at: now, cooldown: cooldown) else { return nil }
                let refs = selection.items.map {
                    let e = $0.event
                    return weeklyKey("\(e.id)|\(e.source)|\(e.revision)|\(e.confirmed)|\($0.subject)")
                }
                return try consume(WeeklyTicket(week: week, policy: policy, evidence: refs), selection)
            }
        }
    }

    func weeklyCandidate(at date: Date, calendar: Calendar, history: WeeklyHistory,
                         policy: WeeklyPolicy) throws -> WeeklyTicket? {
        guard policy.permits(date, calendar: calendar, history: history) else { return nil }
        return try withWeekly(at: date, calendar: calendar, provisional: false,
                              history: history, cooldown: policy.cooldown) { ticket, _ in ticket }
    }

    #if WEEKLY_TEST || HUSHMIND_QA
    func fictionalWeek(at date: Date, calendar: Calendar, history: WeeklyHistory = WeeklyHistory(),
                       cooldown: TimeInterval = 0) throws -> WeeklySelection? {
        try withWeekly(at: date, calendar: calendar, provisional: true,
                       history: history, cooldown: cooldown) { _, selection in selection }
    }

    func simulateWeekly(_ ticket: WeeklyTicket, at date: Date, calendar: Calendar, history: inout WeeklyHistory,
                        policy: WeeklyPolicy) throws -> WeeklyNotice? {
        guard policy.permits(date, calendar: calendar, history: history) else { return nil }
        return try withWeekly(at: date, calendar: calendar, provisional: false, history: history,
                              cooldown: policy.cooldown) { current, selection in
            guard current == ticket else { return nil }
            history.recordPresentation(selection, at: date)
            return WeeklyNotice()
        }
    }
    #endif
}

#if HUSHMIND_QA || WEEKLY_TEST
/// Closed catalog. No connection to a session, notifications or saved history.
struct FictionalWeek {
    let name: String
    let message: String?

    private init(_ title: String, _ original: String, seen: Bool = false) {
        name = title
        let source = UUID()
        let reports = LocalProgressExtractor().observations(in: original).filter { $0.dispute == nil }.map {
            ProgressEvent(id: UUID(), source: source, kind: $0.kind, quote: $0.quote, project: $0.project,
                day: "2026-01-08", timing: $0.timing, confirmed: false, scope: $0.scope, identity: $0.identity, revision: 1)
        }
        var history = WeeklyHistory()
        let date = Date(timeIntervalSince1970: 1_767_873_600)
        func pick() -> WeeklySelection? {
            WeeklySelection.pick(reports, provisional: true, history: history, at: date, cooldown: 0)
        }
        if seen, let prior = pick() { history.recordPresentation(prior, at: date.addingTimeInterval(-14 * 86400)) }
        message = pick()?.text
    }

    static let examples = [
        Self("Two milestones", "I graduated yesterday. I delivered my first paid project today."),
        Self("Plans put on hold", "I plan to finish the album. I postponed the album."),
        Self("Picking something up again", "I got back to painting after a long break today."),
        Self("A difficult week", "I tried to finish my portfolio. I fixed the rendering issue."),
        Self("Partway through", "I finished half of the illustrations today."),
        Self("Learning", "I learned how to tune my guitar today."),
        Self("Already shared", "I submitted my thesis.", seen: true),
        Self("A correction", "I finished the quilt. Actually I didn't.")
    ]
}
#endif

extension Notification.Name {
    static let journalCommitted = Notification.Name("JournalStore.committed")
}

struct WeeklyOptions: Codable, Equatable {
    var enabled = false
    var reports = false
}

private struct WeeklyLedger: Codable {
    var options = WeeklyOptions()
    var history = WeeklyHistory()
    var token: UUID?
    var selected = [UUID]()
    var ticket: WeeklyTicket?
}

struct WeeklyResult {
    let options: WeeklyOptions
    var token: UUID?
    var send = false
    var deferred = false
    var reflection: String?
}

extension JournalStore {
    private func ledger() throws -> WeeklyLedger {
        guard let value = try rows("SELECT payload FROM weekly_state WHERE id=1", [], { string($0, 0) }).first
        else { return WeeklyLedger() }
        return try JSONDecoder().decode(WeeklyLedger.self, from: Data(value.utf8))
    }

    private func saveLedger(_ state: WeeklyLedger) throws {
        let payload = String(decoding: try JSONEncoder().encode(state), as: UTF8.self)
        try run("INSERT OR REPLACE INTO weekly_state VALUES(1,?)", [.text(payload)])
    }

    func setWeekly(_ options: WeeklyOptions) throws {
        try lock.withLock {
            try transaction {
                var state = try ledger()
                state.options = options
                state.ticket = nil
                state.selected = []
                state.token = nil
                try saveLedger(state)
            }
        }
    }

    // Only a complete, literal first-person sentence may bypass confirmation.
    private func clearReport(_ e: ProgressEvent) throws -> Bool {
        guard WeeklySelection.evidence(e) == .directReport,
              let text = try rows("SELECT text FROM entries WHERE id=? AND length(text)<=16000",
                                  [.uuid(e.source)], { string($0, 0) }).first,
              text.range(of: #"(?i)["“”‘?]|\b(said|says|wrote|told|fiction|pretend|dream|imagine|example|actually|correction|wrong|maybe|if|unless|wish|almost|never|not|unsure|uncertain|perhaps|hypothetical|imagin\w*|dream\w*|suppose|lying|lied|sarcasm|didn['’]t|haven['’]t|kidding|joking|apparently)\b"#,
                         options: .regularExpression) == nil else { return false }
        return text.components(separatedBy: CharacterSet(charactersIn: ".!\n")).contains {
            $0.trimmingCharacters(in: .whitespaces) == e.quote
        }
    }

    // Reserve before enqueue. A crash may skip a week, never retry a possibly delivered alert.
    func weeklyUpdate(at now: Date = Date(), calendar: Calendar = .current, allowed: Bool,
                      opening: UUID? = nil) throws -> WeeklyResult {
        try lock.withLock {
            try transaction(notify: false) {
                var state = try ledger()
                var result = WeeklyResult(options: state.options)
                let policy = WeeklyPolicy(optedIn: state.options.enabled)
                let week = calendar.dateInterval(of: .weekOfYear, for: now)
                let active = state.token != nil && state.ticket?.week == week
                let due = policy.permits(now, calendar: calendar, history: state.history)
                    && week.map { calendar.dateComponents([.day], from: $0.start, to: now).day ?? 0 >= 4 } == true
                if allowed, state.options.enabled, let week, active || (due && opening == nil),
                   let consent = try rows("""
                       SELECT epoch,consent_revision,barrier FROM memory_policy WHERE enabled AND NOT paused
                       """, [], { row in (0...2).map { sqlite3_column_int64(row, $0) } }).first {
                    // A pending analysis might dispute the selected event. Defer
                    // new delivery and withhold text until the queue commits.
                    let pending = try !rows("SELECT 1 FROM entry_analysis_jobs LIMIT 1", [], { _ in true }).isEmpty
                    if pending && !active { return result }
                    let events = try readPeriod(from: week.start, until: week.end, calendar: calendar, weekly: true)
                    let eligible = try events.filter { e in
                        if [.paused,.cancelled].contains(e.kind) { return true }
                        if active && !state.selected.contains(e.id) { return false }
                        guard let created = try rows("SELECT created FROM entries WHERE id=?", [.uuid(e.source)],
                            { Date(timeIntervalSince1970: sqlite3_column_double($0, 0)) }).first,
                            created <= now else { return false }
                        guard [.completed,.learned,.resumed,.partial].contains(e.kind),
                              e.quote.range(of: #"(?i)\b(it|that|something|stuff|things|nothing|everything|them|this|somehow|sort of|allegedly|supposedly)\b"#,
                                            options: .regularExpression) == nil else { return false }
                        if e.confirmed { return true }
                        guard state.options.reports else { return false }
                        return try clearReport(e)
                    }
                    let selection = WeeklySelection.pick(eligible, provisional: state.options.reports,
                        history: active ? WeeklyHistory() : state.history, at: now, cooldown: policy.cooldown)
                    if events.count < 100, let selection {
                        let refs = selection.items.map {
                            let e = $0.event
                            return weeklyKey("\(e.id)|\(e.source)|\(e.revision)|\(e.confirmed)|\($0.subject)|\(e.quote)")
                        }
                        let ticket = WeeklyTicket(week: week, policy: consent, evidence: refs)
                        if active, state.ticket == ticket {
                            result.token = state.token
                            result.deferred = pending
                            if !pending && opening == state.token { result.reflection = selection.text }
                            return result
                        }
                        if !active {
                            state.selected = selection.items.map { $0.event.id }
                            state.ticket = ticket
                            state.token = UUID()
                            state.history.recordPresentation(selection, at: now)
                            try saveLedger(state)
                            result.token = state.token
                            result.send = true
                            return result
                        }
                    }
                }
                if state.token != nil {
                    state.token = nil
                    state.ticket = nil
                    state.selected = []
                    try saveLedger(state)
                }
                return result
            }
        }
    }
}
