#if HUSHMIND_QA
import AppKit
import SwiftUI

struct QAMoodEffects: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if ProcessInfo.processInfo.environment["HUSHMIND_VISUAL_MODE"] == "accessibility" {
            content
                .environment(\._accessibilityReduceMotion, true)
                .environment(\._accessibilityReduceTransparency, true)
        } else {
            content
        }
    }
}

extension MoodAcceptance {
    static func pictures(session: JournalSession, theme: JournalTheme, folder: URL) async throws -> [String: String] {
        let moods = session.moods
        guard let window = NSApp.windows.first(where: { $0.title == "Hushmind Lab" }) else {
            throw AppVerification.Failure("journal window missing")
        }
        defer { ReviewPictures.closeSheets(on: window) }
        // Inspect only our fictional QA window, without requesting system accessibility control.
        func inspect(_ name: String, requiring expected: String) throws {
            var lines = [String]()
            func visit(_ item: Any, depth: Int) {
                guard depth < 40, lines.count < 2000, let node = item as? NSObject else { return }
                func attribute(_ name: String) -> AnyObject? {
                    let key = NSSelectorFromString(name)
                    guard node.responds(to: key) else { return nil }
                    return node.perform(key)?.takeUnretainedValue()
                }
                let text = ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"]
                    .compactMap { attribute($0) as? String }.joined(separator: " ")
                if !text.isEmpty { lines.append(text) }
                for child in attribute("accessibilityChildren") as? [Any] ?? [] { visit(child, depth: depth + 1) }
            }
            visit(window.attachedSheet ?? window, depth: 0)
            try lines.joined(separator: "\n").write(to: folder.appendingPathComponent(name + ".txt"),
                                                   atomically: true, encoding: .utf8)
            try AcceptanceReview.check(lines.contains { name == "insightsLogAX" ? $0 == expected : $0.contains(expected) }, "Missing accessibility value in " + name)
        }
        let calendar = Calendar.current
        let labels = [["Calm"], ["Curious", "Hopeful"], ["Energised"], ["Relieved", "Calm"],
                      ["Scattered"], ["Grateful"], ["Hopeful"], ["Tired", "Calm"]]
        let notes = ["A slow walk beside the river.", "Tried a different route home.", "Morning swim.",
                     "The last page is finished.", "A busy afternoon.", "Lunch with Maya.", "A new sketchbook.", ""]
        for index in 1...100 where ![4, 7, 9, 14, 19, 20, 21, 26, 31, 40, 41, 42, 57, 61, 70, 81].contains(index) {
            let day = calendar.date(byAdding: .day, value: -index, to: Date())!
            let date = calendar.date(bySettingHour: 7 + index % 15, minute: index % 60, second: 0, of: day)!
            let key = index % labels.count
            let record = MoodRecord(date: date, labels: labels[key], intensity: index % 5 + 1, note: notes[key])
            try AcceptanceReview.check(await moods.save(record), "seed observations")
            if index.isMultiple(of: 3) {
                let second = MoodRecord(date: date.addingTimeInterval(1900), labels: ["Curious"])
                try AcceptanceReview.check(await moods.save(second), "second observation")
            }
        }
        moods.goToday()
        NSApp.activate(ignoringOtherApps: true)
        window.setContentSize(NSSize(width: 1160, height: 800))
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await ReviewPictures.press("journal.page.feelings")
        let opened = ProcessInfo.processInfo.systemUptime
        try await AppVerification.until({ moods.snapshot != nil && ReviewControlAnchor.target("moods.previous") != nil }, interval: 0.002)
        window.displayIfNeeded()
        let initial = (ProcessInfo.processInfo.systemUptime - opened) * 1000
        try await ReviewPictures.press("moods.previous")
        try await AppVerification.until { !calendar.isDate(moods.request.selectedDay, equalTo: Date(), toGranularity: .month) }
        try await ReviewPictures.press("moods.next")
        try await AppVerification.until { calendar.isDate(moods.request.selectedDay, equalTo: Date(), toGranularity: .month) }
        try await ReviewPictures.press("moods.today")
        try await ReviewPictures.press("moods.source")
        try await ReviewPictures.require("entry.actions")
        try await ReviewPictures.key(53, text: "\u{1b}", at: "entry.actions")
        try await ReviewPictures.absent("entry.actions")
        try await ReviewPictures.press("moods.log")
        try await ReviewPictures.press("moods.label.Calm")
        try await ReviewPictures.press("moods.label.Hopeful")
        try await ReviewPictures.press("moods.customLabel")
        try await ReviewPictures.enter("Unhurried", at: "moods.customLabel")
        try await ReviewPictures.press("moods.addLabel")
        try await Task.sleep(for: .milliseconds(260))
        try await ReviewPictures.press("moods.note")
        try await Task.sleep(for: .milliseconds(230))
        try await ReviewPictures.enter("Walked to the weekend book market.", at: "moods.note")
        try await ReviewPictures.press("moods.chooseEntry")
        try await ReviewPictures.press("moods.selectEntry.\(source.uuidString)")
        try await ReviewPictures.absent("moods.entrySearch")
        try await ReviewPictures.captureBoth("log", showing: "moods.save", theme: theme, folder: folder)
        try inspect("editorAX", requiring: "Optional intensity")
        try await ReviewPictures.press("moods.save")
        try await ReviewPictures.absent("moods.save")
        try await AppVerification.until { moods.snapshot?.selected.contains(where: { $0.isManual && $0.labels.count == 3 && $0.entryID == source && $0.note.hasPrefix("Walked") }) == true }
        guard let created = moods.snapshot?.selected.first(where: { $0.isManual }) else {
            throw AppVerification.Failure("manual log missing from day")
        }
        try await ReviewPictures.press("moods.edit.\(created.id.uuidString)")
        try await ReviewPictures.press("moods.label.Hopeful")
        try await AppVerification.until { (try? inspect("editAX", requiring: "Save Changes")) != nil }
        try await ReviewPictures.key(36, text: "\r", at: "moods.save", flags: [.command])
        try await ReviewPictures.absent("moods.save")
        try await AppVerification.until { moods.snapshot?.selected.contains(where: { $0.id == created.id && $0.date == created.date && $0.labels.count == 2 }) == true }
        try await ReviewPictures.captureBoth("dashboard", showing: "moods.log", theme: theme, folder: folder)
        try await AppVerification.until({
            (try? inspect("dashboardAX", requiring: "Today, 2 observations")) != nil
        }, seconds: 3, interval: 0.2)
        try await ReviewPictures.press("moods.history")
        try await ReviewPictures.require("moods.moreHistory")
        try await ReviewPictures.absent("moods.allHistory")
        try inspect("historyAX", requiring: "All dates")
        try await ReviewPictures.captureBoth("history", showing: "moods.moreHistory", theme: theme, folder: folder)
        try await ReviewPictures.press("moods.moreHistory")
        try await AppVerification.until { (try? inspect("secondPageAX", requiring: "Page 2")) != nil }
        try await ReviewPictures.press("moods.previousHistory")
        try await ReviewPictures.press("moods.closeHistory")
        try await ReviewPictures.absent("moods.closeHistory")
        try await ReviewPictures.press("moods.previous")
        try await ReviewPictures.press("moods.log")
        try await ReviewPictures.captureBoth("backdate", showing: "moods.save", theme: theme, folder: folder)
        try inspect("pastAX", requiring: "Log Mood for")
        try await ReviewPictures.key(53, text: "\u{1b}", at: "moods.save")
        try await ReviewPictures.absent("moods.save")
        try await ReviewPictures.press("moods.today")
        try await ReviewPictures.press("moods.calendarMode")
        try await ReviewPictures.press("moods.day.3")
        try await AppVerification.until { calendar.component(.day, from: moods.request.selectedDay) == 3 }
        try await ReviewPictures.captureBoth("calendar", showing: "moods.previous", theme: theme, folder: folder)
        try await ReviewPictures.press("moods.charts")
        try await ReviewPictures.require("moods.range.week")
        try await ReviewPictures.key(46, text: "M", at: "moods.log", flags: [.command, .shift])
        try await ReviewPictures.require("moods.save")
        try await AppVerification.until { (try? inspect("insightsLogAX", requiring: "Log Mood")) != nil }
        try await ReviewPictures.key(53, text: "\u{1b}", at: "moods.save")
        try await ReviewPictures.absent("moods.save")
        try await ReviewPictures.press("moods.range.week")
        try await AppVerification.until { moods.range == .week && moods.displayedRequest == moods.request }
        try await ReviewPictures.press("moods.range.month")
        try await AppVerification.until { moods.range == .month && moods.displayedRequest == moods.request }
        try await ReviewPictures.press("moods.range.custom")
        try await ReviewPictures.press("moods.applyRange")
        try await ReviewPictures.absent("moods.applyRange")
        try await AppVerification.until { moods.range == .custom && moods.displayedRequest == moods.request }
        try await ReviewPictures.press("moods.range.month")
        try await ReviewPictures.captureBoth("charts", showing: "moods.charts", theme: theme, folder: folder)
        try inspect("chartAX", requiring: "Explore intervals")
        try await ReviewPictures.require("moods.timeOfDay")
        if let target = ReviewControlAnchor.target("moods.timeOfDay") {
            target.scrollToVisible(target.bounds)
        }
        try await ReviewPictures.captureBoth("patterns", showing: "moods.timeOfDay", theme: theme, folder: folder)
        try await ReviewPictures.press("moods.frequencies", x: 0.25, y: 0.92)
        try await ReviewPictures.require("moods.closeHistory")
        try await AppVerification.until { (try? inspect("filteredAX", requiring: "All History")) != nil }
        try await ReviewPictures.press("moods.allHistory")
        try await ReviewPictures.absent("moods.allHistory")
        try await ReviewPictures.require("moods.moreHistory")
        try await ReviewPictures.press("moods.closeHistory")
        try await ReviewPictures.absent("moods.closeHistory")
        try await ReviewPictures.press("moods.trend", x: 0.54, y: 0.32)
        try await ReviewPictures.require("moods.closeHistory")
        try await ReviewPictures.press("moods.closeHistory")
        try await ReviewPictures.absent("moods.closeHistory")
        try await ReviewPictures.require("moods.exploreIntervals")
        try await ReviewPictures.press("moods.exploreIntervals", x: 6 / max(7, ReviewControlAnchor.target("moods.exploreIntervals")?.bounds.width ?? 7))
        try await ReviewPictures.require("moods.interval.0")
        try await ReviewPictures.press("moods.interval.0")
        try await ReviewPictures.require("moods.allHistory")
        try await ReviewPictures.press("moods.closeHistory")
        try await ReviewPictures.absent("moods.closeHistory")

        window.setContentSize(NSSize(width: 730, height: 510))
        try await WindowPictures.capture(window, at: folder.appendingPathComponent("compact-charts.png"))
        try await ReviewPictures.press("moods.calendar")
        try await WindowPictures.capture(window, at: folder.appendingPathComponent("compact-calendar.png"))
        session.setProcessingPaused(false)
        session.setRetention(30)
        _ = await session.reminders.clearJournalReminder()
        for task in session.reminders.tasks { await session.reminders.done(task.id) }
        return ["moodlets_click_to_display_ms": String(format: "%.1f", initial), "moodlets_ui": "passed"]
    }
}
#endif

#if HUSHMIND_QA
extension MoodAcceptance {
    static func measure(session: JournalSession) async throws -> [String: String] {
        guard let window = NSApp.windows.first(where: { $0.title == "Hushmind Lab" }) else {
            throw AppVerification.Failure("journal window missing")
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        let moods = session.moods
        let anchor = Calendar.current.date(from: DateComponents(year: 2025, month: 12, day: 10))!
        moods.setCustomRange(from: Calendar.current.date(byAdding: .day, value: -29, to: anchor)!, through: anchor)
        try await ReviewPictures.press("journal.page.feelings")
        let start = ProcessInfo.processInfo.systemUptime
        try await AppVerification.until({ moods.snapshot != nil && ReviewControlAnchor.target("moods.previous") != nil }, interval: 0.002)
        window.displayIfNeeded()
        let initial = (ProcessInfo.processInfo.systemUptime - start) * 1000
        // Exercise older months in the populated portion of the multiyear fixture.
        var elapsed: [Double] = []
        var observations = 0
        let first = Calendar.current.date(from: DateComponents(year: 2025, month: 11, day: 8))!
        for index in 0..<48 {
            let day = Calendar.current.date(byAdding: .month, value: -index, to: first)!
            let began = ProcessInfo.processInfo.systemUptime
            moods.selectDay(day)
            try await AppVerification.until({ moods.displayedRequest == moods.request }, interval: 0.001)
            window.displayIfNeeded()
            elapsed.append((ProcessInfo.processInfo.systemUptime - began) * 1000)
            observations += moods.snapshot?.month.values.reduce(0) { $0 + $1.observations } ?? 0
        }
        try AcceptanceReview.check(observations > 1000, "calendar benchmark fixture missing")
        try await Task.sleep(for: .seconds(4))
        let idleStart = ProcessInfo.processInfo.systemUptime
        let cpuStart = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
        try await Task.sleep(for: .seconds(10))
        let cpu = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpuStart) / 1e9
        return ["moodlets_initial_ms": String(format: "%.2f", initial),
                "moodlets_months": String(elapsed.count),
                "moodlets_observations": String(observations),
                "moodlets_month_p95_ms": String(format: "%.2f", elapsed.sorted()[Int(ceil(Double(elapsed.count) * 0.95)) - 1]),
                "moodlets_idle_cpu_percent": String(format: "%.3f", cpu * 100 / (ProcessInfo.processInfo.systemUptime - idleStart))]
    }
}
#endif
