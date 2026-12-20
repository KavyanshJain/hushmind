import Foundation
import SQLite3

// Single-writer mock transport. Persist a simulated claim before returning
// the neutral envelope. A corrupt existing ledger throws rather than retrying.
private struct MockOutbox {
    let file: URL

    func present(_ ticket: WeeklyTicket, from store: JournalStore, at date: Date) throws -> WeeklyNotice? {
        var prior = try FileManager.default.fileExists(atPath: file.path)
            ? JSONDecoder().decode(WeeklyHistory.self, from: Data(contentsOf: file)) : WeeklyHistory()
        guard let notice = try store.simulateWeekly(ticket, at: date, calendar: utc, history: &prior, policy: optIn)
        else { return nil }
        try JSONEncoder().encode(prior).write(to: file, options: .atomic)
        return notice
    }
}

func novelty() throws {
    try fixture { store, root in
        try store.enable()
        try store.report(5, "I started Project Juniper.")
        try store.report(6, "I finished the cover for Project Juniper.")
        try store.confirm()
        var ledger = WeeklyHistory()
        let noon = day(10)
        let ticket = try store.candidate()!
        try check(store.candidate(10, ledger, WeeklyPolicy()) == nil)
        try check(store.preview()!.items.count == 1 && store.preview()!.items.first?.event.confirmed == true)
        for hour in [0,8,21,23] {
            try check(store.simulateWeekly(ticket, at: noon.addingTimeInterval(Double(hour - 12)*3600),
                                           calendar: utc, history: &ledger, policy: optIn) == nil)
        }
        try check(ledger.events.isEmpty)
        let file = root.appendingPathComponent("fictional-simulation.json")
        let notice = try MockOutbox(file: file).present(ticket, from: store, at: noon)
        try check(notice?.body == "Your weekly check-in is ready in Hushmind.")
        let data = try Data(contentsOf: file)
        try check(!String(decoding: data, as: UTF8.self).contains("Juniper"))
        print("Simulation history bytes for one presentation \(data.count)")
        let reopened = try JournalStore(root: root)
        try check(MockOutbox(file: file).present(ticket, from: reopened, at: noon) == nil)
        var restored = try JSONDecoder().decode(WeeklyHistory.self, from: Data(contentsOf: file))
        try check(reopened.simulateWeekly(ticket, at: noon, calendar: utc, history: &restored, policy: optIn) == nil)
        try check(reopened.candidate(10, restored) == nil && reopened.candidate(17, restored) == nil)
        var noCooldown = optIn
        noCooldown.cooldown = 0
        try reopened.report(13, "I shipped the cover for Juniper.")
        try reopened.confirm()
        try check(reopened.candidate(17, restored, noCooldown) == nil)
        try reopened.report(14, "I finished the index for Juniper.")
        try reopened.confirm()
        try check(reopened.candidate(17, restored) == nil)
        try check(reopened.candidate(17, restored, noCooldown) != nil)
        let subject = try reopened.preview(17)!.items[0].subject
        try check(restored.subjects[subject] != nil)
        restored.dismissed.insert(subject)
        try check(reopened.candidate(17, restored, noCooldown) == nil)
        restored.dismissed.removeAll()
        try reopened.report(20, "I completed the binding for Juniper.")
        try reopened.confirm()
        try check(reopened.candidate(24, restored) != nil)
        try check(reopened.simulateWeekly(ticket, at: day(24), calendar: utc, history: &restored, policy: optIn) == nil)
    }
    try fixture { store, _ in
        try store.enable()
        try store.report(6, "I finished the trail.")
        var history = WeeklyHistory()
        history.recordPresentation(try store.preview()!, at: day(10))
        try store.report(13, "I completed the trail.")
        try check(store.fictionalWeek(at: day(17), calendar: utc, history: history) == nil)
        try store.report(14, "I finished the trail again.")
        try check(store.fictionalWeek(at: day(17), calendar: utc, history: history)?.text == "You finished the trail again.")
        try store.report(15, "I learned to kayak.")
        let new = try store.preview(17)!
        try check(new.items.count == 2)
        history.recordPresentation(new, at: day(17))
        try store.report(20, "I learned to kayak.")
        try check(store.fictionalWeek(at: day(24), calendar: utc, history: history) == nil)
    }
    print("PASS opt-in, quiet hours, neutral text, reopened simulation, week cap, cooldown, dismissal, repeated and new developments")
}

func measure() throws {
    try fixture { store, _ in
        try store.enable()
        func pages() throws -> Int64 { try store.rows("PRAGMA page_count", [], { sqlite3_column_int64($0, 0) }).first! }
        func time(_ operation: () throws -> Void) rethrows -> Double {
            let start = DispatchTime.now().uptimeNanoseconds
            try operation()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        }
        func report(_ label: String, _ values: [Double]) {
            let sorted = values.sorted()
            print(String(format: "%@ n=%d median=%.3f ms p95=%.3f ms", label, values.count,
                         sorted[values.count/2], sorted[Int(ceil(Double(values.count)*0.95))-1]))
        }
        var writes = [Double](), queries = [Double](), scans = [Double]()
        for i in 0..<110 {
            writes.append(try time { try store.report(6, "I finished panel \(i) for Project Indigo.") })
        }
        let before = try pages()
        let baseline = ProcessMeter.usage(getpid())!.footprint
        var high = baseline
        for _ in 0..<60 {
            scans.append(try time { try check(store.progressPeriod(from: day(5), until: day(12), calendar: utc).achievements.count == 100) })
            queries.append(try time { try check(store.preview()?.items.count == 1) })
            high = max(high, ProcessMeter.usage(getpid())!.footprint)
        }
        try check(pages() == before)
        report("Fictional save + inline analysis", writes)
        report("Existing period", scans)
        report("Weekly including selection", queries)
        print("SQLite page delta 0, sampled process footprint increase \(high-baseline) bytes")
    }
}
