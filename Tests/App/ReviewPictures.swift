#if HUSHMIND_QA
import AppKit
import SwiftUI
import UserNotifications

/// Exercises the native SwiftUI controls in the isolated, real QA app and records its composited windows.
@MainActor enum ReviewPictures {
    static func run(session: JournalSession, theme: JournalTheme, folder: URL) async throws {
        let sample = "I felt relieved. Remind me to buy blue masking tape."
        guard await session.saveText(sample), let journal = NSApp.windows.first(where: { $0.title == "Hushmind Lab" }) else {
            throw AppVerification.Failure("review pictures fixture was not ready")
        }
        defer { closeSheets(on: journal) }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .provisional])
        NSApp.activate(ignoringOtherApps: true)
        journal.center()
        journal.makeKeyAndOrderFront(nil)
        session.query = "blue masking tape"
        try await AppVerification.until { session.entries.map(\.text) == [sample] }
        guard let entry = session.entries.first else { throw AppVerification.Failure("pictures entry missing") }
        try await press("journal.reviewEntry.\(entry.id)")
        try await press("review.exclusion")
        try await AppVerification.until { session.reviews.review?.excluded == true }
        try await press("review.exclusion")
        try await AppVerification.until { session.reviews.review?.excluded == false }
        try await press("review.generate")
        try await AppVerification.until { session.reviews.review?.generated != nil }
        try await captureBoth("review", showing: "review.close", theme: theme, folder: folder)
        try await press("review.setReminder")
        try await require("reminder.ambiguous")
        try await captureBoth("reminder-confirm", showing: "reminder.save", theme: theme, folder: folder)
        try await key(36, text: "\r", at: "reminder.save")
        try await AppVerification.until { session.reminders.tasks.contains { $0.entryID == entry.id } }
        try await absent("reminder.save")
        try await press("review.acceptFeeling")
        try await AppVerification.until { session.reviews.review?.feelings.first?.state == "confirmed" }
        try await key(53, text: "\u{1b}", at: "review.close")
        try await absent("review.close")
        try await press("journal.entry.\(entry.id)")
        try await require("entry.review")
        try await key(15, text: "R", at: "entry.review", flags: [.command, .shift])
        try await require("review.close")
        try await key(53, text: "\u{1b}", at: "review.close")
        try await absent("review.close")
        try await key(53, text: "\u{1b}", at: "entry.review")
        try await absent("entry.review")
        try await press("journal.page.feelings")
        try await require("moods.source")
        try await captureBoth("feelings", showing: "moods.source", theme: theme, folder: folder)
        try await press("journal.page.tasks")
        guard let task = session.reminders.tasks.first(where: { $0.entryID == entry.id }) else {
            throw AppVerification.Failure("confirmed task missing")
        }
        try await captureBoth("tasks", showing: "tasks.source.\(task.id)", theme: theme, folder: folder)
        try await press("tasks.source.\(task.id)")
        try await require("entry.evidence")
        try await key(53, text: "\u{1b}", at: "entry.review")
        try await absent("entry.evidence")
        try await press("tasks.reschedule.\(task.id)")
        try await require("reminder.save")
        try await key(53, text: "\u{1b}", at: "reminder.save")
        try await absent("reminder.save")
        try await press("tasks.snooze.\(task.id)")
        try await AppVerification.until {
            guard let task = session.reminders.tasks.first(where: { $0.entryID == entry.id }) else { return false }
            return abs(task.due.timeIntervalSinceNow - 600) < 15
        }
        try await press("tasks.done.\(task.id)")
        try await AppVerification.until { session.reminders.tasks.first { $0.entryID == entry.id }?.isDone == true }
        try await press("tasks.new")
        try await require("reminder.save")
        try await enter("Manual fictional task", at: "reminder.save")
        try await captureBoth("manual-task", showing: "reminder.save", theme: theme, folder: folder)
        try await press("reminder.save")
        try await AppVerification.until { session.reminders.tasks.contains { $0.title == "Manual fictional task" && $0.entryID == nil } }
        try await absent("reminder.save")
        try await press("tasks.new")
        try await enter("Keyboard task", at: "reminder.save")
        try await AppVerification.until {
            (ReviewControlAnchor.target("reminder.save")?.window?.firstResponder as? NSTextView)?.string == "Keyboard task"
        }
        try await key(36, text: "\r", at: "reminder.save")
        try await absent("reminder.save")
        try AcceptanceReview.check(session.reminders.tasks.filter { $0.title == "Keyboard task" }.count == 1,
                                   "Return should create exactly one manual task")
        try await press("journal.writeEntry")
        try await submitAppointment("meeting with alex at 11am tomorrow", at: "entry.save")
        try await require("reminder.save")
        try await captureBoth("appointment", showing: "reminder.save", theme: theme, folder: folder)
        try await key(36, text: "\r", at: "reminder.save")
        try await AppVerification.until { session.reminders.tasks.contains { $0.title == "meeting with alex" && $0.entryID != nil } }
        try await absent("entry.save")
        let taskCount = session.reminders.tasks.count
        try await press("journal.quickCapture")
        try await press("capture.write")
        try await submitAppointment("meeting with alex at 11am today", at: "capture.saveText")
        try await require("reminder.save")
        try await key(53, text: "\u{1b}", at: "reminder.save")
        try await absent("reminder.save")
        try AcceptanceReview.check(session.reminders.tasks.count == taskCount, "Cancel scheduled a task")
        session.query = "alex"
        try await AppVerification.until { session.entries.count == 2 }
        try await press("journal.settings")
        try await require("settings.dailyTime")
        try await captureBoth("notifications", showing: "settings.dailyTime", theme: theme, folder: folder)
        try await press("settings.saveDailyReminder")
        try await AppVerification.until { session.reminders.journalTime?.hour == 20 }
        try await press("settings.clearDailyReminder")
        try await AppVerification.until { session.reminders.journalTime == nil }
    }

    private static func submitAppointment(_ text: String, at identifier: String) async throws {
        try await require(identifier)
        try await AppVerification.until {
            guard let window = ReviewControlAnchor.target(identifier)?.window,
                  let editor = window.firstResponder as? NSTextView else { return false }
            return window.attachedSheet == nil && !editor.isFieldEditor && editor.isEditable && editor.string.isEmpty
        }
        try await enter(text, at: identifier)
        try await AppVerification.until {
            (ReviewControlAnchor.target(identifier)?.window?.firstResponder as? NSTextView)?.string == text
        }
        try await key(36, text: "\r", at: identifier, flags: .command)
    }

    static func captureBoth(_ name: String, showing identifier: String, theme: JournalTheme, folder: URL) async throws {
        try await require(identifier)
        for appearance in [JournalAppearance.light, .dark] {
            theme.appearance = appearance
            theme.accent = appearance == .light ? .iris : .moss
            guard let window = ReviewControlAnchor.target(identifier)?.window else { throw AppVerification.Failure("no window for " + name) }
            let url = folder.appendingPathComponent(name + "-" + appearance.rawValue + ".png")
            var parent = window
            while let sheetParent = parent.sheetParent { parent = sheetParent }
            // Repeated Memory control checks do not need additional screen streams.
            if ProcessInfo.processInfo.environment["HUSHMIND_QA_CONTROLS_ONLY"] == "1",
               name.hasPrefix("memory-") {
                parent.displayIfNeeded()
                try await require(identifier)
            } else {
                try await WindowPictures.capture(parent, at: url)
            }
        }
    }

    static func closeSheets(on window: NSWindow) {
        if let sheet = window.attachedSheet {
            closeSheets(on: sheet)
            window.endSheet(sheet)
        }
    }

    static func enter(_ text: String, at identifier: String) async throws {
        try await AppVerification.until {
            ReviewControlAnchor.target(identifier)?.window?.firstResponder is NSTextView
        }
        guard let editor = ReviewControlAnchor.target(identifier)?.window?.firstResponder as? NSTextView else {
            throw AppVerification.Failure("Text input unavailable")
        }
        editor.insertText(text, replacementRange: editor.selectedRange())
    }

    static var lastControl = "none"
    static func require(_ identifier: String) async throws {
        // Never include a UUID or field value in the diagnostics.
        lastControl = identifier.split(separator: ".").prefix(2).joined(separator: ".")
        do { try await AppVerification.until({ ReviewControlAnchor.target(identifier) != nil }, seconds: 4) }
        catch { throw AppVerification.Failure("control unavailable: " + identifier) }
    }

    static func absent(_ identifier: String) async throws {
        do { try await AppVerification.until({ ReviewControlAnchor.target(identifier) == nil }, seconds: 4) }
        catch { throw AppVerification.Failure("control remained open: " + identifier) }
    }

    static func press(_ identifier: String, x: CGFloat = 0.5, y: CGFloat = 0.5) async throws {
        try await require(identifier)
        ReviewControlAnchor.target(identifier)?.scrollToVisible(ReviewControlAnchor.target(identifier)?.bounds ?? .zero)
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        // Wait for the scroll, layout and sheet transition before posting local input.
        var lastFrame: CGRect?
        var stable = 0
        try await AppVerification.until({
            guard let view = ReviewControlAnchor.target(identifier), let window = view.window,
                  window.isVisible, window.attachedSheet == nil else { return false }
            window.contentView?.layoutSubtreeIfNeeded()
            let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
            stable = frame == lastFrame && !view.visibleRect.isEmpty ? stable + 1 : 0
            lastFrame = frame
            let point = CGPoint(x: view.bounds.minX + x * view.bounds.width, y: view.bounds.minY + y * view.bounds.height)
            return stable >= (window.isSheet ? 9 : 4) && view.visibleRect.contains(point)
        }, seconds: 5, interval: 0.025)
        guard let target = ReviewControlAnchor.target(identifier), let window = target.window else {
            throw AppVerification.Failure("control lost its window: " + identifier)
        }
        let bounds = target.convert(target.bounds, to: nil)
        let location = NSPoint(x: bounds.minX + x * bounds.width, y: bounds.minY + y * bounds.height)
        for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ) else { throw AppVerification.Failure("could not send a mouse event") }
            NSApp.postEvent(event, atStart: false)
        }
    }

    static func key(_ code: UInt16, text: String, at identifier: String, flags: NSEvent.ModifierFlags = []) async throws {
        // Wait for sheet placement to settle. Sending to the owning window
        // keeps local QA events within the fixture even if macOS changes focus.
        try await require(identifier)
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        if let target = ReviewControlAnchor.target(identifier)?.window, !target.isKeyWindow && !target.isSheet {
            target.makeKeyAndOrderFront(nil)
        }
        var previous: CGRect?
        var stable = 0
        try await AppVerification.until({
            guard let window = ReviewControlAnchor.target(identifier)?.window,
                  window.isVisible, window.attachedSheet == nil, window.isSheet || window.isKeyWindow else { return false }
            window.displayIfNeeded()
            stable = previous == window.frame ? stable + 1 : 0
            previous = window.frame
            return stable >= 4
        }, seconds: 5, interval: 0.025)
        guard let window = ReviewControlAnchor.target(identifier)?.window,
              let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: text,
                charactersIgnoringModifiers: text.lowercased(), isARepeat: false, keyCode: code
              ) else { throw AppVerification.Failure("could not send a key event at " + identifier) }
        if flags.contains(.command), window.performKeyEquivalent(with: event) { return }
        window.sendEvent(event)
    }
}

/// Locates test controls for local AppKit event delivery without global accessibility permission.
struct ReviewControlAnchor: NSViewRepresentable {
    let identifier: String
    static let isEnabled = ["reviewPictures", "moodPictures", "moodLoad", "memory", "memoryReopen"].contains(
        ProcessInfo.processInfo.environment["HUSHMIND_QA_PHASE"] ?? ""
    )
    private static var views: [String: NSHashTable<NSView>] = [:]

    private final class Marker: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> NSView {
        let view = Marker()
        let group = Self.views[identifier, default: .weakObjects()]
        group.add(view)
        Self.views[identifier] = group
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func target(_ identifier: String) -> NSView? {
        views[identifier]?.allObjects.first {
            $0.window?.isVisible == true && !$0.isHiddenOrHasHiddenAncestor && !$0.bounds.isEmpty
        }
    }
}
#endif
