#if HUSHMIND_QA
import AppKit
import SwiftUI

@MainActor
final class QAMemoryEffects: ObservableObject {
    static let shared = QAMemoryEffects()
    @Published var reduced = false
}

struct QAMemoryEffectsModifier: ViewModifier {
    @ObservedObject private var effects = QAMemoryEffects.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .environment(\._accessibilityReduceMotion, effects.reduced || reduceMotion)
            .environment(\._accessibilityReduceTransparency, effects.reduced || reduceTransparency)
    }
}

@MainActor
enum MemoryAcceptance {
    static func run(session: JournalSession, theme: JournalTheme, folder: URL) async throws {
        guard let journal = NSApp.windows.first(where: { $0.title == LabIdentity.displayName }),
              let store = session.qaMemoryStore else { throw AppVerification.Failure("Lab window or fixture vault unavailable") }
        let memory = session.memory
        let passage = "Fictional evidence marker. I leave the blue ferry pass in the left pocket."
        let linked = "The blue ferry pass goes in the left pocket."
        let corrected = "Blue ferry pass is in the outer pocket."
        let manual = "The spare locker key is at the library desk."
        let entryID = UUID()
        guard await session.saveText(passage, id: entryID) else { throw AppVerification.Failure("Could not create fictional evidence") }
        journal.setContentSize(NSSize(width: 1040, height: 690))
        NSApp.activate(ignoringOtherApps: true)
        journal.center()
        journal.makeKeyAndOrderFront(nil)
        defer { ReviewPictures.closeSheets(on: journal) }

        try await ReviewPictures.press("journal.page.memory")
        try await AppVerification.until { memory.settings != nil && !memory.loading }

        try await ReviewPictures.key(46, text: "M", at: "memory.new", flags: [.command, .shift])
        try await ReviewPictures.require("memory.save")
        try await input(linked, at: "memory.text", during: "new linked memory")
        try await ReviewPictures.press("memory.chooseEvidence")
        try await input("Fictional evidence marker", at: "memory.evidenceSearch", during: "evidence selection")
        try await ReviewPictures.press("memory.pick.\(entryID)")
        try await ReviewPictures.require("memory.picked.\(entryID)")
        try await ReviewPictures.press("memory.useSelected")
        try await ReviewPictures.require("memory.save")
        try await ReviewPictures.key(36, text: "\r", at: "memory.save", flags: .command)
        try await ReviewPictures.absent("memory.save")
        try await AppVerification.until {
            memory.items.contains { $0.text == linked && $0.sources.map(\.id) == [entryID] }
        }
        try await ReviewPictures.press("memory.source.\(entryID)")
        try await ReviewPictures.require("entry.evidence")
        try await ReviewPictures.key(53, text: "\u{1b}", at: "entry.review")
        try await ReviewPictures.absent("entry.evidence")

        try await ReviewPictures.press("memory.edit")
        try await input(corrected, at: "memory.text", during: "memory edit", replace: true)
        try await ReviewPictures.press("memory.save")
        try await AppVerification.until { memory.items.contains { $0.text == corrected } }
        try await ReviewPictures.absent("memory.save")

        try await ReviewPictures.press("memory.new")
        try await input(manual, at: "memory.text", during: "new manual memory")
        try await ReviewPictures.press("memory.save")
        try await AppVerification.until { memory.items.contains { $0.text == manual && $0.sources.isEmpty } }
        try await ReviewPictures.absent("memory.save")

        try await ReviewPictures.key(3, text: "f", at: "memory.search", flags: .command)
        try await input("blue ferry", at: "memory.search", during: "Command-F search", keyboardOnly: true)
        try await AppVerification.until {
            memory.query == "blue ferry" && memory.items.map(\.text) == [corrected]
        }
        try await ReviewPictures.captureBoth("memory-evidence", showing: "memory.detail", theme: theme, folder: folder)
        try await ReviewPictures.key(53, text: "\u{1b}", at: "memory.search")
        try await AppVerification.until { memory.query.isEmpty && memory.items.count >= 2 }

        QAMemoryEffects.shared.reduced = true
        try await ReviewPictures.require("memory.reduced")
        try await ReviewPictures.captureBoth("memory-accessibility", showing: "memory.reduced", theme: theme, folder: folder)
        QAMemoryEffects.shared.reduced = false

        try await ReviewPictures.press("memory.privacy")
        try await ReviewPictures.require("memory.pause")
        let paused = try store.memorySettings().paused
        try await ReviewPictures.press("memory.pause", x: 0.02)
        try await AppVerification.until { memory.settings?.paused == !paused }
        try await ReviewPictures.captureBoth("memory-privacy", showing: "memory.privacyHeading", theme: theme, folder: folder)
        let oldEpoch = try store.memorySettings().epoch
        try await ReviewPictures.press("memory.reset")
        try await ReviewPictures.press("memory.cancelReset")
        try await ReviewPictures.absent("memory.cancelReset")
        try AcceptanceReview.check(try store.memorySettings().epoch == oldEpoch, "Reset cancellation")
        try await ReviewPictures.press("memory.reset")
        try await ReviewPictures.press("memory.confirmReset")
        try await AppVerification.until { (memory.settings?.epoch ?? oldEpoch) > oldEpoch && memory.items.isEmpty }
        try await ReviewPictures.require("memory.privacyDone")
        try await ReviewPictures.key(53, text: "\u{1b}", at: "memory.privacyDone")
        try await ReviewPictures.absent("memory.privacyDone")

        session.query = "Fictional evidence marker"
        try await AppVerification.until { session.entries.contains { $0.id == entryID && $0.text == passage } }
        guard try !store.memorySources(query: "Fictional evidence marker", offset: 0, limit: 2).contains(where: { $0.id == entryID }) else {
            throw AppVerification.Failure("Reset exposed older evidence to Memory")
        }
    }

    private static func input(_ text: String, at identifier: String, during phase: String,
                              replace: Bool = false, keyboardOnly: Bool = false) async throws {
        do {
            try await ReviewPictures.require(identifier)
            if !keyboardOnly { try await ReviewPictures.press(identifier) }
            try await AppVerification.until { ReviewControlAnchor.target(identifier)?.window?.firstResponder is NSTextView }
            if replace, let editor = ReviewControlAnchor.target(identifier)?.window?.firstResponder as? NSTextView {
                editor.selectAll(nil)
            }
            try await ReviewPictures.enter(text, at: identifier)
        } catch {
            throw AppVerification.Failure("Text input unavailable during " + phase + " (" + identifier + "): " + String(describing: error))
        }
    }
}
#endif
