#if HUSHMIND_QA
import AppKit
import SwiftUI
import UserNotifications

/// Exercises the native SwiftUI controls in the isolated, real QA app and records its composited windows.
@MainActor enum ReviewPictures {
    static func run(session: JournalSession, theme: JournalTheme, folder: URL) async throws {
        guard let journal = NSApp.windows.first(where: { $0.title == "Hushmind Lab" }) else {
            throw AppVerification.Failure("missing journal window")
        }
        defer { closeSheets(on: journal) }
        NSApp.activate(ignoringOtherApps: true)
        journal.setContentSize(NSSize(width: 1060, height: 760))
        journal.center()
        journal.makeKeyAndOrderFront(nil)
        try await press("journal.writeEntry")
        let sample = "I felt relieved. I finally sent the first set of sketches to the printer.\n\nWe left a blank page in the field guide for the birds we see on Sunday. I need to finish the cover before Friday."
        try await submitAppointment(sample, at: "entry.save")
        try await absent("entry.save")
        try await absent("reminder.save")
        try await AppVerification.until { session.entries.contains { $0.original == sample } }
        guard let entry = session.entries.first(where: { $0.original == sample }) else {
            throw AppVerification.Failure("written fixture missing")
        }
        try await press("journal.quickCapture")
        try await press("capture.write")
        try await submitAppointment("Meeting with Alex at 11am tomorrow.", at: "capture.saveText")
        try await absent("capture.saveText")
        try await absent("reminder.save")
        try await AppVerification.until {
            session.reminders.tasks.contains { $0.entryID == entry.id && $0.dueKind == "before" } &&
            session.reminders.tasks.contains { $0.title.lowercased().contains("alex") && $0.dueKind == "time" }
        }
        try await captureBoth("journal", showing: "journal.entry.\(entry.id)", theme: theme, folder: folder)
        try await press("journal.entry.\(entry.id)")
        try await require("entry.actions")
        try await key(53, text: "\u{1b}", at: "entry.actions")
        try await absent("entry.actions")
        try await press("journal.page.feelings")
        try await require("moods.source")
        try await captureBoth("moodlets", showing: "moods.source", theme: theme, folder: folder)
        guard let mood = session.moods.snapshot?.selected.first(where: { $0.entryID == entry.id && $0.provenance == .selfReported }) else {
            throw AppVerification.Failure("no inferred observation")
        }
        // Capture the ordinary pages before any child sheets animate.
        try await press("journal.page.tasks")
        guard let task = session.reminders.tasks.first(where: { $0.entryID == entry.id }), !task.alert else {
            throw AppVerification.Failure("missing silent task")
        }
        try await captureBoth("tasks", showing: "tasks.source.\(task.id)", theme: theme, folder: folder)
        try await press("journal.page.feelings")
        try await press("moods.edit.\(mood.id)")
        try await pressFeelingControl("feeling.save", in: journal)
        try await AppVerification.until {
            session.moods.snapshot?.selected.contains { $0.id == mood.id && !$0.isInferred } == true
        }
        try await AppVerification.until { journal.attachedSheet == nil }
        try await Task.sleep(for: .milliseconds(500))
        try await press("moods.edit.\(mood.id)")
        try await pressFeelingControl("feeling.remove", in: journal)
        try await AppVerification.until { session.moods.snapshot?.selected.contains(where: { $0.id == mood.id }) == false }
        try await AppVerification.until { journal.attachedSheet == nil }
        guard let store = session.qaMemoryStore,
              try !store.moodRecords(in: MoodRecord.allDates, label: nil, offset: 0, limit: 20).contains(where: { $0.id == mood.id })
              else { throw AppVerification.Failure("removed feeling persisted") }
        try await press("journal.page.tasks")
        try await press("tasks.source.\(task.id)")
        try await require("entry.evidence")
        try await key(53, text: "\u{1b}", at: "entry.actions")
        try await absent("entry.evidence")
        try await press("tasks.reschedule.\(task.id)")
        try await require("reminder.save")
        try await key(53, text: "\u{1b}", at: "reminder.save")
        try await absent("reminder.save")
        try await press("tasks.done.\(task.id)")
        try await AppVerification.until { session.reminders.tasks.first { $0.entryID == entry.id }?.isDone == true }
        try await press("tasks.new")
        try await enter("Keyboard task", at: "reminder.save")
        try await key(36, text: "\r", at: "reminder.save")
        try await absent("reminder.save")
        try await AppVerification.until { session.reminders.tasks.filter { $0.title == "Keyboard task" }.count == 1 }
    }

    // NSApp.postEvent can lose an activating click between two sheets.
    // Invoke the real button through this QA window's accessibility tree.
    private static func pressFeelingControl(_ identifier: String, in journal: NSWindow) async throws {
        try await require(identifier)
        func find(_ item: Any, depth: Int) -> NSObject? {
            guard depth < 40, let node = item as? NSObject else { return nil }
            func attribute(_ name: String) -> AnyObject? {
                let key = NSSelectorFromString(name)
                guard node.responds(to: key) else { return nil }
                return node.perform(key)?.takeUnretainedValue()
            }
            if attribute("accessibilityIdentifier") as? String == identifier,
               node.responds(to: NSSelectorFromString("accessibilityPerformPress")) { return node }
            for child in attribute("accessibilityChildren") as? [Any] ?? [] {
                if let button = find(child, depth: depth + 1) { return button }
            }
            return nil
        }
        var target: NSObject?
        try await AppVerification.until({
            guard let sheet = journal.attachedSheet else { return false }
            target = find(sheet, depth: 0)
            return target != nil
        }, seconds: 4, interval: 0.1)
        guard let button = target else { throw AppVerification.Failure("missing feeling action") }
        let selector = NSSelectorFromString("accessibilityPerformPress")
        typealias Press = @convention(c) (AnyObject, Selector) -> Bool
        let invoke = unsafeBitCast(button.method(for: selector), to: Press.self)
        guard invoke(button, selector) else { throw AppVerification.Failure("feeling button unavailable") }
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
        if ProcessInfo.processInfo.environment["HUSHMIND_QA_PHASE"] == "reviewPictures",
           ProcessInfo.processInfo.environment["HUSHMIND_QA_CONTROLS_ONLY"] == "1" { return }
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
    static let isEnabled = ["automaticCheck", "reviewPictures", "moodPictures", "moodLoad", "memory", "memoryReopen"].contains(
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
            guard let window = $0.window, window.isVisible, !$0.isHiddenOrHasHiddenAncestor, !$0.bounds.isEmpty else { return false }
            // SwiftUI sometimes retains a detached sheet through its exit animation.
            if identifier.hasPrefix("feeling.") { return window.sheetParent?.attachedSheet === window }
            return true
        }
    }
}
#endif
