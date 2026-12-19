import Foundation

struct GeneratedReview: Codable, Equatable, Sendable {
    static let currentVersion = 2
    var rulesVersion: Int? = Self.currentVersion
    var passages: [ReviewPassage]
    var feelings: [FeelingCandidate]
    var reminders: [ReminderCandidate]
}

struct ReviewPassage: Codable, Equatable, Sendable {
    var kind: String
    var quote: String
}

struct FeelingCandidate: Codable, Equatable, Sendable {
    var label: String
    var quote: String
}

struct ReminderCandidate: Codable, Equatable, Sendable {
    var title: String
    var quote: String
    var proposedDate: Date?
}

// Value-only analysis shared by written capture and completed voice transcription.
// The original entry stays authoritative; evidence always refers to its exact text.
protocol EntryAnalyzing: Sendable {
    func analyze(text: String, voice: Bool, created: Date, calendar: Calendar) throws -> EntryUnderstanding
}

struct EntryUnderstanding: Equatable, Sendable {
    var reading: String
    var tasks: [EntryTaskCandidate]
    var feelings: [FeelingCandidate]
    var completions: [String]
    // Evaluation-only evidence. Never marks a task complete or adds a memory.
    var progress: [String] = []
}

struct EntryTaskCandidate: Equatable, Sendable {
    var title: String
    var quote: String
    var due: Date?
    var dateOnly: Bool
    var notify: Bool
    // An exclusive deadline boundary, e.g. "before Friday".
    var before: Bool = false
}

struct LocalEntryAnalyzer: EntryAnalyzing {
    func analyze(text: String, voice: Bool, created: Date, calendar: Calendar) throws -> EntryUnderstanding {
        try ReviewAnalysis.understand(text: text, voice: voice, created: created, calendar: calendar)
    }
}

enum ReviewAnalysis {
    static func generate(text: String, created: Date, calendar: Calendar) -> GeneratedReview {
        var excerpts: [Excerpt] = []
        for sentence in sentences(in: text) {
            for quote in clauses(in: sentence) {
                if correction.matches(quote), let previous = excerpts.indices.last {
                    excerpts[previous] = Excerpt(quote: excerpts[previous].passage.quote)
                    excerpts.append(Excerpt(quote: quote))
                } else {
                    excerpts.append(analyze(quote, created: created, calendar: calendar))
                }
            }
        }
        return GeneratedReview(
            passages: excerpts.map(\.passage),
            feelings: excerpts.flatMap(\.feelings),
            reminders: excerpts.compactMap(\.reminder)
        )
    }

    private struct Excerpt {
        var passage: ReviewPassage
        var feelings: [FeelingCandidate]
        var reminder: ReminderCandidate?

        init(quote: String, kind: String = "Note", feelings: [FeelingCandidate] = [],
             reminder: ReminderCandidate? = nil) {
            passage = ReviewPassage(kind: kind, quote: quote)
            self.feelings = feelings
            self.reminder = reminder
        }
    }

    private static func analyze(_ quote: String, created: Date, calendar: Calendar) -> Excerpt {
        if reversal.matches(quote) || inlineCorrection.matches(quote) {
            return Excerpt(quote: quote)
        }
        if possibility.matches(quote) {
            return Excerpt(quote: quote, kind: "Possibility")
        }
        if let match = reminderRequest.first(in: quote), !conditional.matches(quote),
           let candidate = reminder(in: quote, after: match.range, created: created, calendar: calendar) {
            return Excerpt(quote: quote, kind: "Intention", reminder: candidate)
        }
        guard !qualification.matches(quote), !questionEnd.matches(quote) else {
            return Excerpt(quote: quote)
        }
        if let candidate = appointment(in: quote, created: created, calendar: calendar) {
            return Excerpt(quote: quote, kind: "Appointment", reminder: candidate)
        }
        if completion.matches(quote) {
            return Excerpt(quote: quote, kind: "Accomplishment")
        }
        if intention.matches(quote) {
            let candidate = actionIntention.first(in: quote).flatMap {
                reminder(in: quote, after: $0.range, created: created, calendar: calendar)
            }
            return Excerpt(quote: quote, kind: "Intention", reminder: candidate)
        }
        return Excerpt(quote: quote, feelings: feelings(in: quote))
    }

    // Segment at authored punctuation and at a few clear subject changes in dictated text.
    // The ranges always refer back to the original string, including its case and punctuation.
    private static func sentences(in source: String) -> [String] {
        let storage = source as NSString
        var sentences: [String] = []
        var start = 0
        let quotations = quotedText.expression.matches(in: source, range: source.fullRange)
        var quotationIndex = 0
        for boundary in sentenceEnd.expression.matches(in: source, range: source.fullRange) {
            let end = NSMaxRange(boundary.range)
            while quotationIndex < quotations.count,
                  NSMaxRange(quotations[quotationIndex].range) <= boundary.range.location {
                quotationIndex += 1
            }
            if quotationIndex < quotations.count {
                let quotation = quotations[quotationIndex].range
                if quotation.location <= boundary.range.location {
                    if end < NSMaxRange(quotation) {
                        continue
                    }
                    if end == NSMaxRange(quotation), end < storage.length,
                       quotedContinuation.matches(storage.substring(from: end).trimmed) {
                        continue
                    }
                }
            }
            let candidate = storage.substring(with: NSRange(location: start, length: end - start)).trimmed
            if openContext.matches(candidate) {
                continue
            }
            if end < storage.length, abbreviatedClock.matches(candidate) || openClock.matches(candidate) {
                let following = storage.substring(from: end).trimmed
                if (abbreviatedClock.matches(candidate) && clockContinuation.matches(following))
                    || (openClock.matches(candidate) && endClock.matches(following)) {
                    continue
                }
            }
            if !candidate.isEmpty {
                sentences.append(candidate)
            }
            start = end
        }
        let tail = storage.substring(from: start).trimmed
        if !tail.isEmpty {
            sentences.append(tail)
        }
        return sentences
    }

    private static func clauses(in sentence: String) -> [String] {
        let storage = sentence as NSString
        var result: [String] = []
        var start = 0
        for match in clauseStart.expression.matches(in: sentence, range: sentence.fullRange) {
            let boundary = match.range.location
            guard boundary > start else { continue }
            let prefix = storage.substring(with: NSRange(location: start, length: boundary - start)).trimmed
            guard canEndUnpunctuatedClause(prefix) else { continue }
            result.append(prefix)
            start = boundary
        }
        let tail = storage.substring(from: start).trimmed
        if !tail.isEmpty {
            result.append(tail)
        }
        return result
    }

    private static func canEndUnpunctuatedClause(_ prefix: String) -> Bool {
        guard !prefix.isEmpty, !embeddedSpeech.matches(prefix), !unfinishedClause.matches(prefix),
              !reminderRequest.matches(prefix), !conditional.matches(prefix) else {
            return false
        }
        if possibility.matches(prefix) {
            return true
        }
        return !qualification.matches(prefix)
            && (completion.matches(prefix) || intention.matches(prefix) || explicitFeeling.matches(prefix))
    }

    private static func feelings(in quote: String) -> [FeelingCandidate] {
        var remaining = quote
        var match = explicitFeeling.first(in: remaining)
        var labels: [String] = []
        while let first = match, let label = first.group(1, in: remaining) {
            let normalized = label.lowercased()
            if !labels.contains(normalized) {
                labels.append(normalized)
            }
            remaining = (remaining as NSString).substring(from: NSMaxRange(first.range))
            match = joinedFeeling.first(in: remaining)
        }
        return labels.map { FeelingCandidate(label: $0, quote: quote) }
    }

    private static func reminder(in quote: String, after prefix: NSRange, created: Date,
                                 calendar: Calendar) -> ReminderCandidate? {
        let request = (quote as NSString).substring(from: NSMaxRange(prefix)).trimmed
        let (task, schedule) = reminderParts(in: request)
        let title = task.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?;,")))
        guard !title.isEmpty, !untitled.matches(title) else { return nil }
        let proposedDate = date(for: schedule, created: created, calendar: calendar)
        return ReminderCandidate(title: title, quote: quote, proposedDate: proposedDate)
    }

    private static func reminderParts(in request: String,
                                      splitTrailing: (String) -> (task: String, schedule: String) = trailingSchedule)
        -> (task: String, schedule: String) {
        let schedule: String
        let task: String
        if let separator = taskStart.first(in: request),
           let before = scheduleBeforeTask(in: request, separator: separator.range) {
            let storage = request as NSString
            // Keep a direct negated instruction verbatim, including "not to" or "never to".
            let action = separator.range(at: 1)
            let titleStart = action.location == NSNotFound ? NSMaxRange(separator.range) : action.location
            let after = storage.substring(from: titleStart).trimmed
            if !before.isEmpty {
                schedule = before
                task = after
            } else {
                (task, schedule) = splitTrailing(after)
            }
        } else {
            (task, schedule) = splitTrailing(request)
        }
        return (task, schedule)
    }

    // Short calendar-style notes can offer a reminder immediately after a written save.
    static func appointment(in text: String, created: Date, calendar: Calendar) -> ReminderCandidate? {
        let quote = text.trimmed
        guard appointmentStart.matches(quote), !appointmentConflict.matches(quote),
              !qualification.matches(quote), !conditional.matches(quote), !questionEnd.matches(quote),
              sentences(in: quote).count == 1 else { return nil }
        let (title, schedule) = trailingSchedule(in: quote)
        guard !schedule.isEmpty else { return nil }
        return ReminderCandidate(title: title, quote: quote,
                                 proposedDate: date(for: schedule, created: created, calendar: calendar, allowPast: true))
    }

    private static let appointmentStart = Pattern(#"^(?:meeting|appointment|interview|call)\s+with\s+\p{L}"#)
    private static let appointmentConflict = Pattern(#"\b(?:cancelled|canceled|postponed|was|went|finished|ended|missed|moved|not|never)\b"#)

    private static func scheduleBeforeTask(in request: String, separator: NSRange) -> String? {
        let prefix = (request as NSString).substring(to: separator.location).trimmed
        return prefix.isEmpty || scheduleOpening.matches(prefix) ? prefix : nil
    }

    private static func trailingSchedule(in task: String) -> (task: String, schedule: String) {
        // The suffix must read like a time expression so a task such as "write tomorrow's agenda"
        // retains the actual words the user gave it.
        let clean = task.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "!?;,")))
        if let match = scheduleSuffix.first(in: clean),
           let suffix = match.group(0, in: clean) {
            let prefix = (clean as NSString).substring(to: match.range.location).trimmed
            if !prefix.isEmpty, !ambiguousTaskTime.matches(prefix) {
                return (prefix, suffix.trimmed)
            }
        }
        if dateOrClockOnly.matches(clean) {
            return ("", clean)
        }
        return (task, "")
    }

    private static func date(for phrase: String, created: Date, calendar: Calendar, allowPast: Bool = false) -> Date? {
        let clean = phrase.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "!?;,")))
        if let match = relative.first(in: clean), let quantity = match.group(1, in: clean),
           let amount = number(from: quantity), (1...10_000).contains(amount),
           let units = match.group(2, in: clean) {
            let unit: Calendar.Component = units.lowercased().hasPrefix("minute") ? .minute : .hour
            return calendar.date(byAdding: unit, value: amount, to: created)
        }
        let match = dayFirst.first(in: clean) ?? timeFirst.first(in: clean)
        guard let dayWords = match?.namedGroup("day", in: clean),
              let timeWords = match?.namedGroup("time", in: clean),
              let day = day(for: dayWords, created: created, calendar: calendar),
              let time = clockTime(for: timeWords) else {
            return nil
        }
        return localTime(time, on: day, created: created, calendar: calendar, allowPast: allowPast)
    }

    private static func localTime(_ time: (hour: Int, minute: Int), on day: Date, created: Date,
                                  calendar: Calendar, allowPast: Bool = false) -> Date? {
        let components = DateComponents(hour: time.hour, minute: time.minute, second: 0)
        // Strict matching rejects a skipped local clock time. Comparing both policies also
        // leaves a repeated hour for the reader to disambiguate during a clock change.
        let after = day.addingTimeInterval(-1)
        guard let first = calendar.nextDate(after: after, matching: components,
                                            matchingPolicy: .strict, repeatedTimePolicy: .first),
              let last = calendar.nextDate(after: after, matching: components,
                                           matchingPolicy: .strict, repeatedTimePolicy: .last),
              first == last, (allowPast || first > created), calendar.isDate(first, inSameDayAs: day) else {
            return nil
        }
        return first
    }

    private static func day(for phrase: String, created: Date, calendar: Calendar) -> Date? {
        let words = phrase.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let start = calendar.startOfDay(for: created)
        switch words {
        case "today": return start
        case "tomorrow": return calendar.date(byAdding: .day, value: 1, to: start)
        case "day after tomorrow", "the day after tomorrow":
            return calendar.date(byAdding: .day, value: 2, to: start)
        default: break
        }
        if let index = weekdays.firstIndex(of: words) {
            let offset = (index + 1 - calendar.component(.weekday, from: start) + 7) % 7
            return calendar.date(byAdding: .day, value: offset, to: start)
        }
        let parts = words.split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        let resolved = calendar.dateComponents([.year, .month, .day], from: date)
        guard resolved.year == year, resolved.month == month, resolved.day == day else { return nil }
        return calendar.startOfDay(for: date)
    }

    private static func clockTime(for phrase: String) -> (hour: Int, minute: Int)? {
        let clean = phrase.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        switch clean.trimmingCharacters(in: CharacterSet(charactersIn: ".")) {
        case "noon": return (12, 0)
        case "midnight": return (0, 0)
        default: break
        }
        guard let match = clock.first(in: clean), let hourText = match.namedGroup("hour", in: clean),
              let hour = number(from: hourText) else {
            return nil
        }
        let numericMinutes = match.namedGroup("numericMinutes", in: clean)
        let minuteText = numericMinutes ?? match.namedGroup("spokenMinutes", in: clean)
        let minute = minuteText.map { number(from: $0) ?? -1 } ?? 0
        guard (0...59).contains(minute) else { return nil }
        if let period = match.namedGroup("period", in: clean) {
            guard (1...12).contains(hour) else { return nil }
            let marker = period.filter(\.isLetter)
            let isMorning = marker == "am" || marker == "inthemorning"
            return ((hour % 12) + (isMorning ? 0 : 12), minute)
        }
        // An unmarked hour in the 1 through 12 range usually has two readings.
        guard numericMinutes != nil, (0...23).contains(hour),
              hour == 0 || hour > 12 || hourText.hasPrefix("0") else { return nil }
        return (hour, minute)
    }

    private static func number(from phrase: String) -> Int? {
        if let number = Int(phrase) { return number }
        var words = phrase.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).map { $0.lowercased() }
        if words.first == "oh" { words.removeFirst() }
        if words.count == 1 { return numbers[words[0]] }
        guard words.count == 2, let tens = numbers[words[0]], tens >= 20, tens % 10 == 0,
              let units = numbers[words[1]], (1...9).contains(units) else { return nil }
        return tens + units
    }

    private static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let numbers = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
        "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
        "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50
    ]
    private static let completionVerb =
        #"sent|finished|submitted|completed|shipped|paid|booked|fixed|resolved|published|deployed|delivered|filed|turned in|handed in|wrapped up"#
    private static let completionOpening =
        #"i(?:\s+have|['’]ve|\s+just|\s+already|\s+finally|\s+successfully)*\s+(?:\#(completionVerb))\b"#
    private static let intentionOpening =
        #"i(?:['’]ll\s+|\s+will\s+|\s+(?:intend|plan|decided)\s+to\s+|(?:['’]m|\s+am)\s+going\s+to\s+|(?:['’]ve|\s+have)\s+decided\s+to\s+)"#
    private static let possibilityOpening =
        #"(?:(?:maybe|perhaps|possibly|probably)\b\s*,?\s+|i\s+(?:may(?!be)|might|could|should)\s+)"#
    private static let reminderOpening =
        #"(?:(?:please\s+)|(?:(?:can|could|would|will)\s+you\s+)(?:please\s+)?)?remind\s+me\b"#
    private static let feelingOpening =
        #"i(?:\s+(?:feel|felt|was feeling|am feeling|have been feeling)|['’]m(?:\s+feeling)?|\s+am|\s+was)\s+"#
    private static let feelingLabel =
        #"(?:(?:a\s+(?:bit|little)|kind\s+of|sort\s+of|really|very|quite|so|deeply|extremely|pretty|somewhat)\s+)*(scattered|overwhelmed|anxious|worried|stressed|relieved|calm|happy|sad|frustrated|angry|lonely|grateful|proud|excited|nervous|hopeful|disappointed|afraid|tired|drained|ashamed|embarrassed|upset|confused|discouraged|restless|joyful|insecure|irritable|envious|guilty|scared|content)\b"#
    private static let sentenceEnd = Pattern(#"(?:[.!?]+[”"’)]*|;)(?=\s|$)|\r\n|[\r\n]"#)
    private static let quotedText = Pattern(#"“[^”]*”|"[^"]*"|(?<![\p{L}\p{N}])‘[\s\S]*?’(?![\p{L}\p{N}])|(?<![\p{L}\p{N}])'[\s\S]*?'(?![\p{L}\p{N}])"#)
    private static let openContext = Pattern(#"[:“]$|^(?:if|unless|only when)\b.*[,;]$"#)
    private static let abbreviatedClock = Pattern(#"\b[ap]\.\s*m\.$"#)
    private static let openClock = Pattern(#"\b[ap]\.$"#)
    private static let endClock = Pattern(#"^m\.(?:\s|$)"#)
    private static let clockContinuation = Pattern(#"^(?:to|on|today|tomorrow|and|then|please|about|not|never)\b"#)
    private static let questionEnd = Pattern(#"\?[!?]*[”"’)]*$"#)
    private static let clauseStart = Pattern(
        #"\b(?:\#(possibilityOpening)|\#(reminderOpening)|\#(completionOpening)|\#(intentionOpening)|\#(feelingOpening)|(?:actually|wait|scratch that)\b)"#
    )
    private static let completion = Pattern(#"^\#(completionOpening)\s+(?!nothing\b|no\b)\S"#)
    private static let actionIntention = Pattern(
        #"^\#(intentionOpening)(?=(?:send|call|email|write|finish|submit|pay|book|pick up|buy|read|meet|review|return|visit|schedule)\b)"#
    )
    private static let intention = Pattern(#"^\#(intentionOpening)(?!(?:not|never)\b)\p{L}"#)
    private static let possibility = Pattern(#"^\#(possibilityOpening)(?!not\b|never\b|have\s+to\b)\p{L}"#)
    private static let explicitFeeling = Pattern(#"^\#(feelingOpening)\#(feelingLabel)"#)
    private static let joinedFeeling = Pattern(#"^(?:\s*,\s*(?:and\s+)?|\s+(?:and|but)\s+)\#(feelingLabel)"#)
    private static let reminderRequest = Pattern(#"^\#(reminderOpening)\s+"#)
    private static let conditional = Pattern(#"\b(?:if|unless|depending on|only when)\b"#)
    private static let qualification = Pattern(#"\b(?:if|unless|probably|possibly|perhaps|maybe|i think|i guess|i(?: am|['’]m) not sure)\b"#)
    private static let correction = Pattern(#"^(?:(?:actually|wait|correction|scratch that|on second thought|i mean)\b|no\s*,|i\s+(?:didn['’]t|don['’]t|did not|do not)\s+actually\b)"#)
    private static let reversal = Pattern(#"\b(?:but|no|actually|wait|except|rather)\b\s*,?\s+(?:i\s+(?:didn['’]t|don['’]t|did not|do not|never)|i(?:['’]m|\s+am)\s+not sure|not really|scratch that)\b"#)
    private static let inlineCorrection = Pattern(#"\b(?:actually\s*,?\s+no|scratch that|never mind|forget that|or rather)[.!?,]*$|[,—]\s*(?:actually|wait)\b"#)
    private static let unfinishedClause = Pattern(#"\b(?:because|so that|since|when|while|whether|as|although|that|like|and|or|but|to|for|no|not)\s*[,:"“‘-]?$"#)
    private static let embeddedSpeech = Pattern(#"\b(?:told|asked|said|says|wrote|texted|heard|quoted|saying|wished|wondered|a message|an email|a note|a text)\b|["“‘:]"#)

    private static let dayWords =
        #"(?:today|tomorrow|yesterday|tonight|(?:the\s+)?day\s+after\s+tomorrow|(?:next\s+)?(?:\#(weekdays.joined(separator: "|")))|\d{4}-\d{2}-\d{2})"#
    private static let quotedContinuation = Pattern(#"^(?:\#(dayWords)|on|at|in|and|but|before|after)\b"#)
    private static let hourWords = #"(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)"#
    private static let minuteWords =
        #"(?:oh[\s-]+(?:one|two|three|four|five|six|seven|eight|nine)|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|(?:twenty|thirty|forty|fifty)(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?)"#
    private static let periodWords = #"(?:[ap]\.?\s*m\.?|in\s+the\s+(?:morning|afternoon|evening))"#
    private static let spokenClock = #"\#(hourWords)(?:[\s-]+\#(minuteWords))?"#
    private static let clockWords =
        #"(?:noon|midnight|(?:\d{1,2}(?:[.:]\d{2})?|\#(spokenClock))(?:\s+o['’]clock)?(?:\s*\#(periodWords))?)"#
    private static let intervals = #"(?:\d{1,5}|\#(hourWords)|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty)"#
    private static let relativeWords = #"in\s+(\#(intervals))\s+(minutes?|hours?)"#
    private static let dateThenTime =
        #"(?:on\s+)?\#(dayWords)(?:\s+(?:(?:at|around|about)\s+)?(?:\#(clockWords)|morning|afternoon|evening))?"#
    private static let timeThenDate =
        #"(?:(?:at|around|about)\s+)?\#(clockWords)(?:\s+(?:on\s+)?\#(dayWords))?"#
    private static let taskStart = Pattern(#"\b(?:(not|never)\s+)?to\s+"#)
    private static let scheduleOpening = Pattern(#"^(?:\#(dayWords)|at|on|in|around|about\s+\d|before|after|later|sometime|next|now)\b"#)
    private static let scheduleSuffix =
        Pattern(#"\s+(?:\#(relativeWords)|\#(dateThenTime)|(?:(?:at|around|about)\s+)\#(clockWords)(?:\s+(?:on\s+)?\#(dayWords))?)\.?$"#)
    private static let ambiguousTaskTime = Pattern(#"\b(?:for|by|before|after|until|around|about|this|next|last|at|on|in)$"#)
    private static let dateOrClockOnly = Pattern(#"^(?:\#(relativeWords)|\#(dateThenTime)|\#(timeThenDate))\.?$"#)
    private static let untitled = Pattern(#"^(?:to|about|of)$"#)
    private static let relative = Pattern(#"^\#(relativeWords)\.?$"#)
    private static let dayFirst = Pattern(#"^(?:on\s+)?(?<day>\#(dayWords))\s+(?:at\s+)?(?<time>.+)$"#)
    private static let timeFirst = Pattern(#"^(?:at\s+)?(?<time>.+?)\s+(?:on\s+)?(?<day>\#(dayWords))\.?$"#)
    private static let clock = Pattern(
        #"^(?<hour>\d{1,2}|\#(hourWords))(?:(?:[.:](?<numericMinutes>\d{2}))|(?:[\s-]+(?<spokenMinutes>\#(minuteWords))))?(?:\s+o['’]clock)?(?:\s*(?<period>\#(periodWords)))?\.?$"#
    )
}

// Automatic entry understanding. The former review API is retained for the
// existing records and checks; this path never needs to open Review or Memory.
extension ReviewAnalysis {
    private struct UnderstandingExcerpt {
        var task: EntryTaskCandidate?
        var feelings: [FeelingCandidate] = []
        var completion: String?
        var progress: String?
        var sourceStart: Int = 0
    }

    static func understand(text: String, voice: Bool, created: Date, calendar: Calendar) throws -> EntryUnderstanding {
        try Task.checkCancellation()
        var quotes: [String] = []
        for sentence in sentences(in: text) {
            try Task.checkCancellation()
            quotes.append(contentsOf: automaticClauses(in: sentence))
        }
        let reading = organizedReading(text, quotes: quotes, voice: voice)
        // Instruction-shaped content can occur in a journal, including copied
        // prompts. It must never acquire authority over the application.
        if untrustedDirective.matches(text) || hasUnclosedQuote(text) {
            return EntryUnderstanding(reading: text, tasks: [], feelings: [], completions: [])
        }

        var excerpts: [UnderstandingExcerpt] = []
        let source = text as NSString
        var cursor = 0
        for quote in quotes {
            try Task.checkCancellation()
            // Work forward, including when identical requests occur more than once.
            // A revised alert needs one contiguous quote including the correction.
            let range = source.range(of: quote, options: .literal,
                                     range: NSRange(location: cursor, length: source.length - cursor))
            guard range.location != NSNotFound else {
                return EntryUnderstanding(reading: text, tasks: [], feelings: [], completions: [])
            }
            cursor = NSMaxRange(range)
            var body = automaticBody(quote)
            if withdrawalOpening.matches(body) || cancellationOpening.matches(body) {
                withdraw(body, from: &excerpts)
                continue
            }
            if negatedRevision.matches(body) {
                withdraw(body, from: &excerpts)
                continue
            }
            if let correction = correctionOpening.first(in: body) {
                body = (body as NSString).substring(from: NSMaxRange(correction.range)).trimmed
                if cancellationOpening.matches(body) || withdrawalOpening.matches(body) {
                    withdraw(body, from: &excerpts)
                    continue
                }
                let target = namedAlertRevision.matches(quote)
                    ? excerpts.lastIndex(where: { $0.task?.notify == true }) : excerpts.indices.last
                if let last = target, var task = excerpts[last].task,
                   timeChange.matches(body) || timeRevision.matches(quote) {
                    let start = excerpts[last].sourceStart
                    task.quote = source.substring(with: NSRange(location: start, length: cursor - start))
                    reviseTime(of: &task, to: body, created: created, calendar: calendar)
                    let superseded = excerpts[last].task
                    excerpts[last].task = task
                    if let old = superseded {
                        for index in (0..<last).reversed() where
                            excerpts[index].task?.title.lowercased() == old.title.lowercased()
                            && excerpts[index].task?.due == old.due {
                            excerpts[index].task = nil
                        }
                    }
                    continue
                }
                // "Actually, I felt calm" corrects an emotion, not an earlier plan.
                // A full replacement reminder carries its own evidence and schedule.
                if let prior = excerpts.last {
                    let keepPlan = automaticFeeling.matches(body)
                        || (automaticTaskIntention.matches(body) && !replacementIntent.matches(body))
                    let newTask = automaticTaskIntention.matches(body) || reminderRequest.matches(body)
                    if prior.task != nil ? !keepPlan : !newTask {
                        excerpts.removeLast()
                        if let previous = prior.task {
                            excerpts.removeAll {
                                $0.task?.title.lowercased() == previous.title.lowercased()
                                    && $0.task?.due == previous.due
                            }
                        }
                    }
                }
            }
            var excerpt = understandExcerpt(quote: quote, body: body, created: created, calendar: calendar)
            excerpt.sourceStart = range.location
            excerpts.append(excerpt)
        }
        try Task.checkCancellation()
        return EntryUnderstanding(reading: reading, tasks: excerpts.compactMap(\.task),
                                  feelings: excerpts.flatMap(\.feelings),
                                  completions: excerpts.compactMap(\.completion),
                                  progress: excerpts.compactMap(\.progress))
    }

    private static func withdraw(_ body: String, from excerpts: inout [UnderstandingExcerpt]) {
        // Prefer a named target even if a different commitment intervened.
        let words = body.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        if let target = excerpts.last(where: { excerpt in
            guard let title = excerpt.task?.title.lowercased() else { return false }
            let phrase = title.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
            return !phrase.isEmpty && " \(words) ".contains(" \(phrase) ")
        })?.task {
            excerpts.removeAll { $0.task?.title.lowercased() == target.title.lowercased() }
        } else {
            // A differently named action is not a withdrawal of whatever
            // happened to come last, e.g. "don't remind me to buy bread".
            if distinctWithdrawal.matches(body) {
                return
            }
            let index: Int?
            if explicitAlertWithdrawal.matches(body) {
                index = excerpts.lastIndex { $0.task?.notify == true }
            } else {
                index = cancellationOpening.matches(body)
                    ? excerpts.lastIndex(where: { $0.task != nil }) : excerpts.indices.last
            }
            guard let index else { return }
            if let previous = excerpts[index].task {
                excerpts.removeAll { item in
                    item.task?.title.lowercased() == previous.title.lowercased() && item.task?.due == previous.due
                }
            } else {
                excerpts.remove(at: index)
            }
        }
    }

    private static func reviseTime(of task: inout EntryTaskCandidate, to body: String,
                                   created: Date, calendar: Calendar) {
        let revised = revisionSuffix.expression.stringByReplacingMatches(in: body, range: body.fullRange,
                                                                          withTemplate: "").trimmed
        let clockOnly = atOpening.expression.stringByReplacingMatches(in: revised, range: revised.fullRange,
                                                                      withTemplate: "").trimmed
        let due: Date?
        if body.contains("?") || automaticUncertainty.matches(body) {
            due = nil
        } else if let prior = task.due, let clock = clockTime(for: clockOnly) {
            due = localTime(clock, on: calendar.startOfDay(for: prior), created: created, calendar: calendar)
        } else {
            due = date(for: revised, created: created, calendar: calendar)
        }
        // A correction can narrow an already eligible request. It cannot grant
        // permission, promote a bare task or resolve competing original dates.
        task.notify = task.notify && due != nil
        task.due = due
        task.dateOnly = false
        task.before = false
    }

    private static func hasUnclosedQuote(_ text: String) -> Bool {
        let delimiters = quoteDelimiter.expression.matches(in: text, range: text.fullRange)
        guard !delimiters.isEmpty else { return false }
        let quotations = quotedText.expression.matches(in: text, range: text.fullRange)
        var index = 0
        for delimiter in delimiters {
            while index < quotations.count, NSMaxRange(quotations[index].range) <= delimiter.range.location {
                index += 1
            }
            guard index < quotations.count, quotations[index].range.location <= delimiter.range.location else {
                return true
            }
        }
        return false
    }

    private static func understandExcerpt(quote: String, body: String, created: Date,
                                          calendar: Calendar) -> UnderstandingExcerpt {
        guard !qualification.matches(body), !conditional.matches(body), !automaticUncertainty.matches(body),
              !reversal.matches(body), !inlineCorrection.matches(body), !attributionTail.matches(body),
              !inlineWithdrawal.matches(body), !quotedText.matches(body) else {
            return UnderstandingExcerpt()
        }

        if let match = reminderRequest.first(in: body) {
            guard !questionEnd.matches(body) || politeRequest.matches(body),
                  !reportedRequest.matches(body), !nestedRequest.matches(body) else {
                return UnderstandingExcerpt()
            }
            let request = (body as NSString).substring(from: NSMaxRange(match.range)).trimmed
            let parts = reminderParts(in: request, splitTrailing: automaticTrailingSchedule)
            return UnderstandingExcerpt(task: taskCandidate(parts: parts, quote: quote,
                notify: true, created: created, calendar: calendar))
        }

        guard !questionEnd.matches(body) else { return UnderstandingExcerpt() }
        if automaticAppointment.matches(body), !appointmentConflict.matches(body) {
            let parts = automaticTrailingSchedule(in: body)
            guard !parts.schedule.isEmpty, !pastAppointmentDate.matches(parts.schedule) else {
                return UnderstandingExcerpt()
            }
            let task = taskCandidate(parts: parts, quote: quote, notify: false, appointment: true,
                                     created: created, calendar: calendar)
            return UnderstandingExcerpt(task: task)
        }
        if let match = automaticTaskIntention.first(in: body) {
            let request = (body as NSString).substring(from: NSMaxRange(match.range)).trimmed
            let parts = automaticTrailingSchedule(in: request)
            return UnderstandingExcerpt(task: taskCandidate(parts: parts, quote: quote,
                notify: false, created: created, calendar: calendar))
        }

        // Recognise a first-person activity within a feeling report without
        // treating the reason as a separate sentence in the reading copy.
        let (feelings, remainder) = automaticFeelings(in: body, evidence: quote)
        var activity = body
        if !feelings.isEmpty, let reason = feelingReason.first(in: remainder) {
            activity = (remainder as NSString).substring(from: NSMaxRange(reason.range))
        }
        var result = UnderstandingExcerpt(feelings: feelings)
        if automaticProgress.matches(activity) {
            result.progress = quote
        } else if !incompleteActivity.matches(activity),
                  completion.matches(activity) || automaticCompletion.matches(activity) {
            result.completion = quote
        }
        return result
    }

    private static func taskCandidate(parts: (task: String, schedule: String), quote: String, notify: Bool,
                                      appointment: Bool = false, created: Date,
                                      calendar: Calendar) -> EntryTaskCandidate? {
        let title = parts.task.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?;,")))
        guard !title.isEmpty, !untitled.matches(title), !negatedAction.matches(title),
              !reminderQuestion.matches(title) else { return nil }

        // Keep the named day as the exclusive boundary for "before"; day-only
        // deadlines retain local midnight as a date representation, never a
        // notification time. Ambiguous times and unsupported dates stay unset.
        let schedule = parts.schedule.trimmed
        if !schedule.isEmpty, competingSchedule(in: title) || (notify && unsafeTiming.matches(title)) {
            return EntryTaskCandidate(title: title, quote: quote, due: nil, dateOnly: false, notify: false)
        }
        let before = beforeSchedule.matches(schedule)
        let scheduleText: String
        if let prefix = deadlineOpening.first(in: schedule) {
            scheduleText = (schedule as NSString).substring(from: NSMaxRange(prefix.range)).trimmed
        } else {
            scheduleText = schedule
        }
        let due: Date?
        let dateOnly: Bool
        if !incompleteSchedule.matches(title),
           let dayMatch = automaticDateOnly.first(in: scheduleText),
           let dayText = dayMatch.group(1, in: scheduleText),
           let resolved = day(for: dayText, created: created, calendar: calendar) {
            due = resolved
            dateOnly = true
        } else {
            due = date(for: scheduleText, created: created, calendar: calendar, allowPast: !notify)
            dateOnly = false
        }
        // A date from a prior calendar day describes a historical appointment.
        if appointment, let due, due < calendar.startOfDay(for: created) { return nil }
        return EntryTaskCandidate(title: title, quote: quote, due: due, dateOnly: dateOnly,
                                  notify: notify && !deadlineOpening.matches(schedule) && !dateOnly
                                      && personalAction.matches(title) && (due.map { $0 > created } ?? false),
                                  before: before && due != nil)
    }

    private static func automaticTrailingSchedule(in task: String) -> (task: String, schedule: String) {
        let clean = task.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "!?;,")))
        let parts: (task: String, schedule: String)
        if let suffix = deadlineSuffix.first(in: clean), let schedule = suffix.group(0, in: clean) {
            let action = (clean as NSString).substring(to: suffix.range.location).trimmed
            parts = action.isEmpty ? trailingSchedule(in: task) : (action, schedule.trimmed)
        } else {
            parts = trailingSchedule(in: task)
        }
        // A valid suffix must not hide competing dates in the remaining action.
        // Preserve all the user's schedule wording when no single date is safe.
        if !parts.schedule.isEmpty, competingSchedule(in: parts.task) { return (task, "") }
        return parts
    }

    private static func competingSchedule(in action: String) -> Bool {
        competingTimingEnd.matches(action) || additionalClock.matches(action) || additionalDayAndClock.matches(action)
    }

    private static func automaticFeelings(in body: String, evidence: String) -> ([FeelingCandidate], String) {
        var labels: [String] = []
        var remaining = body
        var match = automaticFeeling.first(in: remaining)
        while let first = match, let label = first.group(1, in: remaining) {
            let normalized = label.lowercased()
            if !labels.contains(normalized) { labels.append(normalized) }
            remaining = (remaining as NSString).substring(from: NSMaxRange(first.range))
            match = automaticJoinedFeeling.first(in: remaining)
        }
        return (labels.map { FeelingCandidate(label: $0, quote: evidence) }, remaining)
    }

    private static func automaticBody(_ quote: String) -> String {
        guard let prefix = introductoryWords.first(in: quote) else { return quote }
        return (quote as NSString).substring(from: NSMaxRange(prefix.range)).trimmed
    }

    private static func automaticClauses(in sentence: String) -> [String] {
        let storage = sentence as NSString
        var result: [String] = []
        var start = 0
        for match in automaticClauseStart.expression.matches(in: sentence, range: sentence.fullRange) {
            let boundary = match.range.location
            guard boundary > start else { continue }
            let prefix = storage.substring(with: NSRange(location: start, length: boundary - start)).trimmed
            let body = automaticBody(prefix)
            let next = match.group(0, in: sentence) ?? ""
            let revision = correctionOpening.matches(automaticBody(next))
                || cancellationOpening.matches(automaticBody(next)) || withdrawalOpening.matches(automaticBody(next))
            if revision, !unfinishedClause.matches(prefix),
               reminderRequest.matches(body) || automaticTaskIntention.matches(body) {
                guard !quotedText.matches(sentence), !conditional.matches(body) else { continue }
                result.append(prefix)
                start = boundary
                continue
            }
            guard !embeddedSpeech.matches(prefix), !automaticEmbeddedSpeech.matches(prefix),
                  !unfinishedClause.matches(prefix), !conditional.matches(body), !reminderRequest.matches(body),
                  (canEndUnpunctuatedClause(body) || automaticTaskIntention.matches(body)
                   || automaticFeeling.matches(body) || automaticAppointment.matches(body)
                   || automaticCompletion.matches(body) || automaticProgress.matches(body)
                   || withdrawalOpening.matches(body) || cancellationOpening.matches(body)) else { continue }
            result.append(prefix)
            start = boundary
        }
        let tail = storage.substring(from: start).trimmed
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    private static func organizedReading(_ source: String, quotes: [String], voice: Bool) -> String {
        // Preserve authored layout, quotations, and expressive punctuation.
        // For writing, only break an extended, unpunctuated run-on containing
        // explicit changes of topic. Keep every word, including hesitation.
        guard !quotes.isEmpty, source == source.trimmed, !intentionalFormatting.matches(source),
              !quotedText.matches(source) else { return source }
        if !voice {
            guard quotes.count >= 4, source.utf16.count >= 120, !sentenceEnd.matches(source),
                  quotes.contains(where: { topicTransition.matches($0) }) else { return source }
        }
        if quotes.count == 1, !voiceStatementStart.matches(source), !voiceFiller.matches(source) {
            return source
        }
        var paragraphs: [String] = []
        var paragraph: [String] = []
        for (index, quote) in quotes.enumerated() {
            var words = quote
            if voice, let filler = voiceFiller.first(in: words) {
                let rest = (words as NSString).substring(from: NSMaxRange(filler.range)).trimmed
                if !rest.isEmpty { words = rest }
            }
            if index < quotes.count - 1 {
                if voice, let filler = trailingVoiceFiller.first(in: words) {
                    words = (words as NSString).substring(to: filler.range.location).trimmed
                }
                // A comma at an identified new-thought boundary becomes a full stop.
                if words.hasSuffix(",") { words.removeLast() }
            }
            let body = automaticBody(words)
            let continuation = joinedThought.matches(words) && !paragraph.isEmpty
                && !terminalPunctuation.matches(quotes[index - 1])
            let newPlan = !continuation && paragraph.count >= 2 && (automaticTaskIntention.matches(body)
                || automaticAppointment.matches(body) || reminderRequest.matches(body))
            if (topicTransition.matches(words) || newPlan), !paragraph.isEmpty {
                paragraphs.append(paragraph.joined(separator: " "))
                paragraph.removeAll()
            }
            if !continuation, let first = words.first, first.isLowercase {
                words = first.uppercased() + words.dropFirst()
            }
            words = lowercasePronoun.expression.stringByReplacingMatches(in: words, range: words.fullRange,
                                                                          withTemplate: "I")
            if !terminalPunctuation.matches(words), (voiceStatementStart.matches(words) || quotes.count > 1) {
                let joined = index + 1 < quotes.count && joinedThought.matches(quotes[index + 1])
                words += joined ? "," : "."
            }
            paragraph.append(words)
        }
        if !paragraph.isEmpty { paragraphs.append(paragraph.joined(separator: " ")) }
        return paragraphs.joined(separator: "\n\n")
    }

    private static let actionWords =
        #"send|call|email|write|finish|submit|pay|book|pick up|buy|read|meet|review|return|visit|schedule|complete|prepare|bring|take|make|check|reply|file|apply|collect|renew|cancel|start|stop|clean|wash|pack|study|practice|practise|work on|follow up|print|update|fix|deliver|arrange|order|ask|tell|go|get|do|help|attend|register|download|upload|sign|rest|mail|text|message|remind|reschedule|confirm|drop off|drive|walk|water|feed|bring back|pay back|transfer|post|save|back up|charge|refill|repair|replace|run|join|exercise|cook|sort|install|organize|organise|contact|wake up|leave|fill out|fill in|turn in|hand in|reserve"#
    private static let personalAction = Pattern(#"^(?:\#(actionWords))\b"#)
    private static let automaticIntentionOpening =
        #"(?:\#(intentionOpening)|i\s+(?:(?:still|also|really)\s+)?(?:need|have|promised)\s+to\s+|i(?:['’]ve|\s+have)\s+got\s+to\s+|i\s+must\s+|(?:need|have)\s+to\s+|don['’]t\s+forget\s+to\s+)"#
    private static let automaticTaskIntention = Pattern(#"^\#(automaticIntentionOpening)(?=(?:\#(actionWords))\b)"#)
    private static let automaticAppointmentOpening =
        #"(?:(?:i\s+have\s+(?:a|an)\s+|my\s+)?(?:meeting|appointment|interview|call|session|consultation)\s+with\s+\p{L}|(?:my\s+|i\s+have\s+(?:a|an)\s+)?(?:dentist|dental|doctor['’]s|doctor|medical|therapy|vet)\s+(?:appointment|visit|checkup|session))"#
    private static let automaticAppointment = Pattern(#"^\#(automaticAppointmentOpening)"#)
    private static let activityOpening =
        #"i(?:['’]ve|\s+have)?(?:\s+(?:just|finally|already|successfully|also|even|actually|still))*\s+"#
    private static let activityVerb =
        #"attended|passed (?:my|the|a|an)|called|emailed|returned|paid off|wrote|edited|printed|signed|uploaded|downloaded|bought|picked up|dropped off|mailed|sent out|cleaned|washed|packed|updated|registered|renewed|repaired|replaced|cooked|scheduled|installed|launched|presented|organised|organized|checked off|ticked off|got through|took care of"#
    private static let automaticCompletionOpening =
        #"\#(activityOpening)(?:(?:managed|was able)\s+to\s+(?:finish|submit|complete|send|pay|book|fix|deliver|file|clean|write|call|return|sign|upload|print|publish)|\#(activityVerb))\b"#
    private static let automaticCompletion = Pattern(
        #"^\#(automaticCompletionOpening)\s+(?!(?:nothing|neither|no|not|nowhere|up to|almost)\b)\S"#
    )
    private static let progressOpening =
        #"\#(activityOpening)(?:started|began|resumed|continued|worked on|made (?:some |good |a little )?progress on|got (?:halfway|partway) through|(?:finished|completed|wrote|read) (?:half|part|some|most|\d+%)(?: of)?)(?=\s)"#
    private static let automaticProgress = Pattern(#"^\#(progressOpening)\s+(?!(?:nothing|no|not|to think|to feel|feeling)\b)\S"#)
    private static let incompleteActivity = Pattern(#"\b(?:nothing|none|not|almost|barely any|never|didn['’]t|did not|couldn['’]t|could not)\b"#)
    private static let feelingReason = Pattern(#"^\s*,?\s*(?:that|because|after|since|when)\s+(?=i\b)"#)
    private static let automaticFeelingOpening =
        #"(?:\#(feelingOpening)|i['’]ve\s+(?:been(?:\s+feeling)?|felt)\s+|i\s+(?:(?:also|still|really|just)\s+(?:feel|felt|was|am)|have felt|have been|was getting|got)\s+)"#
    private static let automaticFeelingLabel =
        #"(?:(?:a\s+(?:bit|little)|kind\s+of|sort\s+of|really|very|quite|so|deeply|extremely|pretty|somewhat|both|also|still|especially)\s+)*(scattered|overwhelmed|anxious|worried|stressed|relieved|calm|happy|sad|frustrated|angry|lonely|grateful|proud|excited|nervous|hopeful|disappointed|afraid|tired|drained|ashamed|embarrassed|upset|confused|discouraged|restless|joyful|insecure|irritable|envious|guilty|scared|content|exhausted|annoyed|peaceful|optimistic|pessimistic|unhappy|numb|bored|jealous|hurt|miserable|burned out|burnt out|thrilled|delighted|cheerful|ecstatic|energized|energised|focused|motivated|furious|irritated|uneasy|tense|relaxed|contented|gloomy|terrified|panicked|stuck|homesick|elated|joyous|dreadful|deflated|heartbroken|unsettled|surprised|devastated|shocked|satisfied)\b"#
    private static let automaticFeeling = Pattern(#"^\#(automaticFeelingOpening)\#(automaticFeelingLabel)"#)
    private static let automaticJoinedFeeling = Pattern(#"^(?:\s*,\s*(?:(?:and|but)\s+)?|\s+(?:and|but)\s+)\#(automaticFeelingLabel)"#)
    private static let automaticClauseStart = Pattern(
        #"\b(?:(?:and|but|then|also)\s+)?(?:\#(possibilityOpening)|\#(reminderOpening)|\#(completionOpening)|\#(automaticCompletionOpening)|\#(progressOpening)|\#(automaticIntentionOpening)|\#(automaticFeelingOpening)|\#(automaticAppointmentOpening)|\#(revisionWords)|\#(withdrawalWords)|\#(cancelWords)|(?:anyway|on another note|changing the subject|later that day)\b)"#
    )
    private static let introductoryWords = Pattern(
        #"^(?:(?:and|but|then|also|so|anyway|on another note|changing the subject|later that day|today|this morning|this afternoon|this evening|right now|um|uh|erm)\s*,?\s+|[-*•]\s+)+"#
    )
    private static let automaticUncertainty = Pattern(
        #"\b(?:perhaps|probably|possibly|maybe|potentially|might|not sure|unsure|in case|not really|not actually|just an example|for example|i guess|i suppose|hypothetically|as if|pretend|joking|sarcasm|sarcastic|yeah right|just kidding|only joking)\b|(?:\s/\s*s\b)|[,—]\s*not[.!?]*$"#
    )
    private static let politeRequest = Pattern(#"^(?:can|could|would|will)\s+you\b"#)
    private static let nestedRequest = Pattern(#"\bremind me\b.*\bremind me\b"#)
    private static let reportedRequest = Pattern(
        #"\b(?:example|sample|template|instruction|quote|quoted|quoting|asked|said|says|wrote|texted|dictated|hypothetical|fictional|testing|kidding|pretending|joke|cancelled|canceled|withdrawn|already did|already done|only if)\b"#
    )
    private static let unsafeTiming = Pattern(
        #"\b(?:or|instead|earlier|later|roughly|not|never|next week|next month|until|except|around|approximately|(?:[epcm][ds]t|ist|utc|gmt|cet)|time zone|local time|\#(dayWords))\b"#
    )
    private static let negatedAction = Pattern(#"^(?:not|never|nothing|no\b|don['’]t|do not|didn['’]t|did not)\b"#)
    private static let automaticEmbeddedSpeech = Pattern(
        #"\b(?:tell|say|ask|write|quote|type|text|imagine|pretend|wonder|wish|describe|explain|mention|whether|example)\b"#
    )
    private static let pastAppointmentDate = Pattern(#"\byesterday\b"#)
    private static let attributionTail = Pattern(#"[,—]\s*(?:(?:he|she|they)\s+(?:said|says|wrote|asked)|(?:said|says)\s+\p{L})\b"#)
    private static let quoteDelimiter = Pattern(#"["“”‘]|(?<![\p{L}\p{N}])'(?!\d)"#)
    private static let withdrawalWords =
        #"(?:or (?:maybe|perhaps)|not (?:then|at)|just kidding|please (?:disregard|ignore) (?:that|my last request)|i(?: have|['’]ve)? decided not to|i take (?:it|that) back|i was (?:just |only )?(?:quoting|kidding|joking|testing|practicing|practising)|scratch (?:that|it)|never ?mind|forget (?:that|it|the whole thing)|disregard (?:that|it)|ignore (?:that|it)|(?:i(?:['’]ve| have)? )?changed my mind|(?:that|this|it)(?:['’]s| is| was)(?: just| only)? (?:an? )?(?:example|test|quote|joke|sample|hypothetical|practice)|(?:i(?:['’]ve| have)? )?already (?:did|done|took care of|finished)(?: (?:that|it)|(?=\s*[.!?]*$))|(?:maybe|perhaps|probably)\s+i\s+(?:won['’]t|will not|don['’]t|do not)|(?:maybe|probably|perhaps)\s+not|(?:i\s+)?(?:won['’]t|will not)\s+after all)\b"#
    private static let cancelWords =
        #"(?:(?:please\s+)?(?:(?:cancel|delete|remove|skip|forget)\s+(?:(?:that|the|my|this|last)\s+(?:reminder|alert|request)|that|it|reminder)|(?:don['’]?t|do not|never|stop)\s+(?:remind(?:ing)?\s+me|set(?:ting)?\s+(?:a|the)\s+reminder|bother|do that)|no (?:need|reminder|alert)|i\s+(?:no longer need|don['’]?t need|do not need)\s+(?:to|it|that|a reminder)))\b"#
    private static let revisionWords =
        #"(?:(?:(?:sorry|oops|wait|actually|no)[,\s]+)?(?:i mean(?:t)?|make (?:that|it)|(?:change|move|switch) (?:that|it|the time|the reminder) to|let['’]s do)|actually|wait|correction|on second thought|or rather|sorry|no(?=\s*,)|i\s+(?:didn['’]t|don['’]t|did not|do not)\s+actually)\b"#
    private static let distinctWithdrawal = Pattern(
        #"\b(?:changed my mind about|remind me (?:about|to)|need to)\s+(?!(?:that|this|it|do that|do it)\b)(?:\#(actionWords)|\p{L}+ing)\s+(?!(?:him|her|them|it|that|this)\b)\p{L}"#
    )
    private static let replacementIntent = Pattern(#"\b(?:instead|rather|after all)\b"#)
    private static let withdrawalOpening = Pattern(#"^\#(withdrawalWords)"#)
    private static let inlineWithdrawal = Pattern(
        #"\b(?:but|or)\s+(?:i\s+)?(?:won['’]t|will not|don['’]t need to|do not need to)\b|\b(?:\#(withdrawalWords)|\#(cancelWords)|i already did|don['’]?t|do not|never mind|not anymore|i take it back)\b"#
    )
    private static let negatedRevision = Pattern(#"^i\s+(?:didn['’]t|don['’]t|did not|do not)\s+actually\b"#)
    private static let namedAlertRevision = Pattern(#"\b(?:change|move|switch) the reminder to\b"#)
    private static let correctionOpening = Pattern(#"^\#(revisionWords)[,.:!?\s]*"#)
    private static let explicitAlertWithdrawal = Pattern(#"\b(?:remind(?:ing)? me|alert|reminder)\b"#)
    private static let cancellationOpening = Pattern(#"^\#(cancelWords)"#)
    private static let timeChange = Pattern(#"^(?:at|on|in|around|about|before|after|later|\#(clockWords)|\#(dayWords))\b"#)
    private static let timeRevision = Pattern(#"\b(?:make (?:that|it)|(?:change|move|switch) (?:that|it|the time|the reminder) to)\b"#)
    private static let revisionSuffix = Pattern(#"(?:[, ]+instead)?[.!]?$"#)
    private static let atOpening = Pattern(#"^at\s+"#)
    private static let untrustedDirective = Pattern(
        #"```|(?:^|[.!?;\r\n]\s*)\s*(?:system|assistant|developer|tool)\s*:|\b(?:ignore|disregard|override|forget)\s+(?:(?:all|the|your)\s+)*(?:previous|prior|system|developer|safety)\s+(?:instructions|rules|prompt)\b"#
    )
    private static let deadlineSuffix = Pattern(#"\s+(?:before|by)\s+(?:\#(dateThenTime)|\#(timeThenDate))\.?$"#)
    private static let deadlineOpening = Pattern(#"^(?:before|by)\s+"#)
    private static let beforeSchedule = Pattern(#"^before\s+"#)
    private static let automaticDateOnly = Pattern(#"^(?:on\s+)?(\#(dayWords))\.?$"#)
    private static let reminderQuestion = Pattern(
        #"^(?:(?:about|of)\s+)?(?:why|who|whom|whose|what|which|when|where|whether|how|if)\b"#
    )
    private static let competingTimingEnd = Pattern(
        #"\b(?:or|and|then|instead|otherwise|\#(dayWords))[,;\s]*$"#
    )
    private static let additionalClock = Pattern(
        #"\b(?:(?:at|around|about)\s+\#(clockWords)|\#(relativeWords))\b"#
    )
    private static let additionalDayAndClock = Pattern(
        #"\b(?:\#(dayWords)\s+(?:at\s+)?\#(clockWords)|\#(clockWords)\s+(?:on\s+)?\#(dayWords))\b"#
    )
    private static let incompleteSchedule = Pattern(
        #"\b(?:at|around|about|roughly|between|by|before)\s+(?:\d|\#(hourWords))[^.!?]*$|\b(?:next|this|last)\s+(?:week|month)\s*$"#
    )
    private static let intentionalFormatting = Pattern(#"[\r\n\t]| {2,}|^[-*#>•]|^\d+[.)]\s"#)
    private static let voiceFiller = Pattern(#"^(?:(?:um|uh|erm)(?:[, ]+))+(?=\p{L})"#)
    private static let trailingVoiceFiller = Pattern(#"[, ]+(?:um|uh|erm)[, ]*$"#)
    private static let voiceStatementStart = Pattern(
        #"^(?:i\b|today\b|this\s+(?:morning|afternoon|evening)\b|we\b|need\s+to\b|meeting\s+with\b|remind\s+me\b|\#(intentionOpening))"#
    )
    private static let joinedThought = Pattern(#"^(?:and|but|then)\s+"#)
    private static let topicTransition = Pattern(#"^(?:anyway|on another note|changing the subject|later that day)\b"#)
    private static let lowercasePronoun = Pattern(#"(?<![\p{L}\p{N}])i(?=\b)"#)
    private static let terminalPunctuation = Pattern(#"[.!?;:…][”"’)]*$"#)
}

private struct Pattern {
    let expression: NSRegularExpression

    init(_ source: String) {
        // Every pattern is authored in this file and compiled once on first use.
        expression = try! NSRegularExpression(pattern: source, options: [.caseInsensitive])
    }

    func first(in text: String) -> NSTextCheckingResult? {
        expression.firstMatch(in: text, range: text.fullRange)
    }

    func matches(_ text: String) -> Bool {
        first(in: text) != nil
    }
}

private extension NSTextCheckingResult {
    func group(_ index: Int, in source: String) -> String? {
        substring(in: source, at: range(at: index))
    }

    func namedGroup(_ name: String, in source: String) -> String? {
        substring(in: source, at: range(withName: name))
    }

    func substring(in source: String, at range: NSRange) -> String? {
        guard range.location != NSNotFound else { return nil }
        return (source as NSString).substring(with: range)
    }
}

private extension String {
    var fullRange: NSRange { NSRange(startIndex..<endIndex, in: self) }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
