import Foundation

func contextualChecks() throws {
    try personalJournals()
    let extractor = LocalProgressExtractor()
    for tail in ["Maybe I'll take tomorrow off.", "I didn't go to the gym.", "What a day?", "I feel like I did nothing."] {
        try require(extractor.observations(in: "I submitted my thesis. " + tail).filter { $0.kind == .completed }.count == 1)
    }
    let negatives = [
        "I got my first job interview.", "I passed the bakery on my way home.", "I finished the report next week.",
        "I finished the assignment. No, I only started it.", "I submitted my thesis. Actually, I only submitted the abstract.",
        "I passed the school before my exam.", "I finished the report except the last section.",
        "I said I finished Project Alder.", "I thought I finished Project Alder.", "If I finished the assignment I would celebrate.",
        "I finished the report but I was only joking.", "I wish I graduated.", "She said I finished the report.",
        "I finished the report. No, I didn't.", "I finished the report. Actually I didn't finish the report."
    ]
    for (index,text) in negatives.enumerated() {
        try require(!extractor.observations(in: text).contains { $0.kind == .completed && $0.dispute == nil }, line: 1000+index)
        let ordinary = try LocalEntryAnalyzer().analyze(text: text, voice: false, created: Date(), calendar: .current)
        try require(ordinary.completions.isEmpty, line: 2000+index)
    }
    for text in ["I passed my final driving test.", "I got my first job.", "I graduated yesterday."] {
        try require(extractor.observations(in: text).first?.kind == .completed)
    }
    try require(extractor.observations(in: "I finished half of the report. I haven't finished it yet.").first?.kind == .partial)
    try require(extractor.observations(in: "Finished my draft.").first?.scope == "inferred.component")
    for example in ["My cousin texted. Finished the draft.", "She said: finished the draft.",
                    "If I had the time I finished the draft.", "Finished my draft?"] {
        try require(extractor.observations(in: example).isEmpty)
    }
    print("PASS four unrelated tails, \(negatives.count) negative cases in both pipelines, real qualifications and partial work")
    for title in ["Hushmind","Maple","Maple Studio","Project Maple","project maple"] {
        try fixture { _, store in
            try store.enable()
            let id = try store.write(1, "I started \(title).")
            try store.write(2, "i finished the recorder for \(title.lowercased())", voice: true)
            try store.write(3, "I shipped the beta for \(title.uppercased()).")
            let events = try store.all()
            try require(events.count == 3 && events.filter { $0.outcome == "component" }.count == 2)
            for event in events { try require(store.progressEvents(relatedTo: event.id).count == 2) }
            try store.applyMemory(.exclude(id))
            if !title.lowercased().hasPrefix("project ") {
                try require(store.all().allSatisfy { $0.project == nil })
            }
        }
    }
    print("PASS 15/15 named pairs across five casing and speech histories")
    try fixture { _, store in
        try store.enable()
        let intro = try store.write(1, "I started Moon Garden (aka Sprout).")
        try store.write(2, "I finished the layout for sprout.")
        let linked = try store.all()[0]
        try require(store.progressEvents(relatedTo: linked.id).count == 1)
        try store.applyMemory(.block("Moon"))
        try require(store.progressEvents(relatedTo: linked.id).isEmpty)
        try store.applyMemory(.unblock("Moon"))
        try store.write(3, "I started Sprout.")
        try require(store.progressEvents(relatedTo: linked.id).isEmpty)
        try store.update(id: intro, text: "I started Moon Garden.")
        try store.processAnalysis(store.nextAnalysis()!)
        try require(store.progressEvents(relatedTo: linked.id).count == 1)
        try store.write(4, "I started Moon Garden North.")
        try store.write(5, "I started therapy.")
        try store.write(6, "I finished therapy.")
        try store.write(7, "I finished the report.")
        try store.write(8, "I finished a birthday card for Sprout.")
        try store.write(9, "I returned to Sprout.")
        try store.write(10, "I finished Project Alder draft.")
        try require(store.progressEvents(relatedTo: linked.id).map(\.source).count == 1)
        try require(!store.all().contains { $0.outcome == "project" })
        let before = try store.all().count
        try store.applyMemory(.remove(store.record(linked.id), reason: .forget))
        try require(before > 3 && store.all().isEmpty)
        try store.write(11, "I finished the layout for sprout.")
        try require(store.all().isEmpty)
        print("PASS alias collision, block, edit, six ambiguity probes, broad fallback cleared \(before-1) other tentative reports")
    }
    try fixture { _, store in
        try store.enable()
        let id = try store.write(1, "I completed the blue portfolio.")
        let denial = try store.write(2, "Correction: I didn't finish the blue portfolio.")
        try require(store.all().isEmpty)
        let other = try store.write(3, "I never completed the blue portfolio.")
        try store.delete(id: denial)
        try require(store.all().isEmpty)
        try store.applyMemory(.exclude(other))
        try require(store.all().first?.source == id)
        let record = try store.record(store.all().first!.id)
        try store.applyMemory(.revise(record, text: record.text, edit: .confirm))
        try store.write(4, "I didn't finish the blue portfolio.")
        try require(store.all().first?.confirmed == true)
        print("PASS repeated denial dependencies and confirmation authority")
    }
    try fixture { _, store in
        try store.enable()
        for (n,text) in ["I started Project Pine.", "I learned Rust while working on Pine.",
                         "I finished the importer for Pine.", "I postponed the export for Pine.",
                         "I submitted my university assignment."].enumerated() {
            try store.write(n+1,text)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        func week() throws -> ProgressPeriod {
            try store.progressPeriod(from: start, until: start.addingTimeInterval(7 * 86400), calendar: calendar)
        }
        let period = try week()
        try require(period.achievements.count == 4 && period.openReports.map(\.kind) == [.paused])
        try require(period.confirmedAchievements.isEmpty)
        try store.write(9,"I resumed work on Pine.")
        try store.write(10,"I completed Project Pine.")
        try require(store.all().first?.outcome == "project" && week().achievements.count == 4)
        try store.applyMemory(.permissions(paused: true, epoch: store.memorySettings().epoch))
        try require(week().achievements.isEmpty && week().openReports.isEmpty)
        print("PASS seven-day internal selection, four progress reports, one pause, zero confirmed, bounded dates and pause")
    }
}

private func personalJournals() throws {
    func read(_ words: String, voice: Bool = true) throws -> EntryUnderstanding {
        try LocalEntryAnalyzer().analyze(text: words, voice: voice, created: Date(), calendar: .current)
    }
    for (input, expected) in [
        ("um i walked down to the lake i saw two ducks anyway i went home",
         "I walked down to the lake. I saw two ducks.\n\nAnyway, I went home."),
        ("i finally finished my sketch on another note i met Maya at 5",
         "I finally finished my sketch.\n\nOn another note, I met Maya at 5."),
        ("i went to the park um uh with Sam i saw three dogs",
         "I went to the park with Sam. I saw three dogs.")
    ] {
        try require(read(input).reading == expected)
        try require(read(input, voice: false).reading.lowercased().contains("um") == input.contains("um"))
    }
    let shortThoughts = Array(repeating: "I saw a red fox.", count: 10).joined(separator: " ")
    let grouped = try read(shortThoughts).reading.components(separatedBy: "\n\n")
    try require(grouped.count == 2 && grouped.joined(separator: " ") == shortThoughts)
    let authored = "Maybe June 9, maybe not!\n\nI really, really like iOS."
    try require(read(authored, voice: false).reading == authored)
    for (input, expected) in [
        ("I'm happy for her but honestly a little jealous too.", ["happy","jealous"]),
        ("I thought I'd be nervous, but I was actually calm.", ["calm"]),
        ("I was frustrated this morning but felt much better later.", ["frustrated"]),
        ("My friend was feeling miserable.", []),
        ("I felt sad. Actually, I wasn't sad. I was tired.", ["tired"]),
        ("Finally got that done. What a relief.", ["relieved"])
    ] { try require(read(input).feelings.map(\.label) == expected) }
    let parser = LocalProgressExtractor()
    let aside = String(repeating: "A slow afternoon. ", count: 1050)
    let long = "I started working on Moon Kite (aka Kite). “" + aside
        + "I finished the whole project.” Finally figured out SQLite while building Kite. Got the recorder working for MOON KITE today."
    try require(parser.observations(in: long).map(\.kind) == [.started,.learned,.completed])
    let corrected = "I finished the mural. " + aside + "I learned carving. Actually, I didn't finish the mural."
    try require(parser.observations(in: corrected).filter { $0.dispute == nil }.map(\.kind) == [.learned])
    try require(parser.observations(in: aside + "I finished the artwork. Actually, I didn't finish the artwork.")
        .allSatisfy { $0.dispute != nil })
    try require(parser.observations(in: String(repeating: "slow day ", count: 2100) + "but i fixed the microphone").count == 1)
    try require(parser.observations(in: "Couldn't finish the dashboard but I fixed the recording issue.").map(\.kind) == [.attempted,.completed])
    try require(parser.observations(in: "Portfolio is finally ready.").first?.scope == "inferred.activity")
    try require(parser.observations(in: "For Project Iris, I fixed the login.").first?.project == "Project Iris")
    try fixture { _, store in
        try store.enable()
        try store.write(1, long, voice: true)
        let events = try store.all()
        try require(events.count == 3)
        for event in events { try require(store.progressEvents(relatedTo: event.id).count == 2) }
        try require(events.filter { $0.outcome == "component" }.count == 1)
        try store.write(2, "Finally got the portfolio done.")
        try store.write(3, "Managed to wrap up the portfolio.")
        try require(store.all().count == 4)
        try store.write(4, "I feel like everything is piling up. I felt tired.")
        let moods = try store.moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 10)
        try require(moods.contains { $0.labels == ["overwhelmed"] && $0.provenance == .inferred })
        try require(moods.contains { $0.labels == ["tired"] && $0.provenance == .selfReported })
    }
    print("PASS reading, mood provenance, informal work, long text, linked components and repetition")
}
