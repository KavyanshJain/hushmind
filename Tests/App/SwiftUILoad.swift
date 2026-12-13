#if HUSHMIND_QA
import AppKit
import AVFoundation
import Carbon
import Combine
import Darwin

/// Drives native controls inside the release QA app and its isolated encrypted journal.
@MainActor
enum SwiftUILoad {
    static var boundLength = 0
    static var saveState = "idle"

    private struct Search {
        let word: String
        let matches: ([JournalEntry]) -> Bool
    }

    static func run(session: JournalSession, recorder: RecorderPanelController,
                    theme: JournalTheme, wav: URL) async throws -> [String: String] {
        let env = ProcessInfo.processInfo.environment
        let density = env["HUSHMIND_QA_PHASE"] == "densityLoad"
        let withMemory = density || env["HUSHMIND_QA_PHASE"] == "memoryLoad"
        let entries = density ? Int(env["HUSHMIND_QA_ENTRIES"] ?? "") ?? 0 : 50_000
        let records = density ? Int(env["HUSHMIND_QA_MEMORIES"] ?? "") ?? 0 : (withMemory ? 2_000 : 0)
        if withMemory {
            guard let store = session.qaMemoryStore else { throw AppVerification.Failure("No memory store") }
            try await Task.detached(priority: .utility) {
                if density {
                    try DensityFixture.prepare(store, entries: entries)
                    try DensityFixture.populate(store, entries: entries, memories: records)
                    return
                }
                // Preserve the original sparse 50k/2k workload with explicit fixture consent.
                let epoch = try store.memorySettings().epoch
                try store.applyMemory(.permissions(enabled: true, allowHistory: true, epoch: epoch))
                try store.lock.withLock {
                    try store.transaction {
                        try store.execute("""
                            INSERT INTO memory_records(id,epoch,text,created,modified,method,algorithm,confirmed)
                              SELECT id,(SELECT epoch FROM memory_policy),printf('Fieldwork ledger %d',rowid),created,created,'selection',1,1
                              FROM entries WHERE rowid%25=0;
                            INSERT INTO memory_evidence SELECT id,id,1,'text' FROM memory_records;
                            INSERT INTO memory_versions SELECT id,version,'create',created FROM memory_records;
                            """)
                    }
                }
            }.value
        }
        let recording = try AVAudioFile(forReading: wav)
        let duration = Double(recording.length) / recording.processingFormat.sampleRate
        guard abs(duration - 1_800) < 0.01, session.modelURL != nil,
              session.entries.contains(where: { $0.text.contains("journalcase049999") }),
              let journal = NSApp.windows.first(where: { $0.title == "Hushmind Lab" }) else {
            throw AppVerification.Failure("load requires a 30-minute WAV, model and seeded SwiftUI journal")
        }

        NSApp.activate(ignoringOtherApps: true)
        journal.makeKeyAndOrderFront(nil)
        var panel = try await showEditor(session, recorder, theme)
        defer { panel.orderOut(nil) }
        session.setProcessingPaused(false)
        let savedAt = now()
        guard try await session.saveFixture(wav, transcribe: true) else {
            throw AppVerification.Failure("load recording save")
        }
        let voiceSave = ms(since: savedAt)
        // One additional, explicitly selected workload on the same encrypted
        // connection. Ordinary load runs still use the original search mix.
        var memoryWork: Task<Int, Error>?
        if withMemory,
           let store = session.qaMemoryStore {
            memoryWork = Task.detached(priority: .utility) {
                let epoch = try store.memorySettings().epoch
                var count = 0
                while !Task.isCancelled {
                    try store.applyMemory(.create(text: "Fictional fieldwork ledger \(count)",
                                                  sources: [], event: nil, validFrom: nil, validUntil: nil, epoch: epoch))
                    _ = try store.memories(query: "ledger", offset: 0, limit: 24)
                    count += 1
                    if count.isMultiple(of: 20) { try store.rebuildMemoryIndex() }
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { break }
                }
                return count
            }
        }
        defer { memoryWork?.cancel() }
        let start = now()
        let edits = Array(" a walk through the fictional garden.")
        let marker = "qaeditorprobe"
        let searches = [
            Search(word: "backend", matches: { !$0.isEmpty && $0.allSatisfy { $0.text.lowercased().contains("backend") } }),
            Search(word: "cafe cedar", matches: { !$0.isEmpty && $0.allSatisfy { $0.text.contains("café") } }),
            Search(word: "journalcase043217", matches: { $0.count == 1 && $0[0].text.contains("journalcase043217") }),
            Search(word: "", matches: { $0.contains { $0.kind == "voice" } }),
            Search(word: "fictional entry", matches: { !$0.isEmpty && $0.allSatisfy { $0.text.contains("fictional entry") } }),
            Search(word: "zzmissing", matches: { $0.isEmpty }),
            Search(word: "", matches: { $0.contains { $0.kind == "voice" } }),
        ]
        var pending: (query: Search, started: UInt64)?
        var searchTimes = [Double](), scrollTimes = [Double](), typeTimes = [Double](), callbackTimes = [Double]()
        var progress = [String]()
        var next = now(), tick = 0, searchIndex = 0
        var submittedAt: UInt64?
        var typedSave: Double?
        var completed: JournalEntry?
        let results = session.$entries.sink { entries in
            guard let waiting = pending, waiting.query.matches(entries) else { return }
            searchTimes.append(ms(since: waiting.started))
            pending = nil
        }
        defer { results.cancel() }

        while ms(since: start) < 240_000 {
            let current = now()
            let remaining = next > current ? next - current : 0
            if remaining > 0 { try await Task.sleep(nanoseconds: remaining) }
            callbackTimes.append(ms(since: next))
            next = now() + 100_000_000
            tick += 1

            if let voice = session.entries.first(where: { $0.kind == "voice" }) {
                if voice.status != progress.last { progress.append(voice.status) }
                if voice.status == "failed" { throw AppVerification.Failure("load transcription failed") }
                if voice.status == "done" { completed = voice; break }
            }

            if let submittedAt, !panel.isVisible && typedSave == nil {
                typedSave = ms(since: submittedAt)
                panel = try await showEditor(session, recorder, theme)
                next = now() + 100_000_000
            }

            if let editor = editor(in: panel), panel.isVisible, submittedAt == nil || typedSave != nil {
                let typed = typeTimes.isEmpty ? marker + " " : String(edits[tick % edits.count])
                let insertAt = now()
                let previousLength = editor.string.utf8.count
                editor.insertText(typed, replacementRange: editor.selectedRange())
                guard editor.string.utf8.count > previousLength else {
                    throw AppVerification.Failure("native editor did not accept typed text")
                }
                typeTimes.append(ms(since: insertAt))
                if tick >= 25 && submittedAt == nil {
                    let length = editor.string.utf8.count
                    try await AppVerification.until({ boundLength == length && panel.firstResponder === editor }, seconds: 3)
                    submittedAt = now()
                    keyEquivalent("\r", keyCode: UInt16(kVK_Return), in: panel)
                    try await AppVerification.until({ saveState != "idle" }, seconds: 3)
                }
            }

            if tick.isMultiple(of: 2), let scroller = timeline(in: journal) {
                let scrollAt = now()
                let clip = scroller.contentView
                let old = clip.bounds.origin
                let extent = (scroller.documentView?.frame.height ?? 0) - clip.bounds.height
                let target = old.y + 72 < extent ? old.y + 72 : 0
                clip.scroll(to: NSPoint(x: old.x, y: target))
                scroller.reflectScrolledClipView(clip)
                if clip.bounds.origin.y != old.y { scrollTimes.append(ms(since: scrollAt)) }
            }

            if tick.isMultiple(of: 6), pending == nil {
                let query = searches[searchIndex % searches.count]
                searchIndex += 1
                pending = (query, now())
                session.query = query.word
            }
        }

        let completion = ms(since: start)
        memoryWork?.cancel()
        let memoryCycles = try await memoryWork?.value ?? 0
        if memoryWork != nil && memoryCycles == 0 { throw AppVerification.Failure("No concurrent memory activity") }
        guard let completed, completed.original.lowercased().contains("country"),
              !typeTimes.isEmpty, !searchTimes.isEmpty, !scrollTimes.isEmpty else {
            throw AppVerification.Failure("load needs a searchable transcript and successful typing, search and scrolling")
        }
        guard submittedAt != nil, saveState == "committed", typedSave != nil else {
            throw AppVerification.Failure("Save state " + saveState + ", panel closed " + String(typedSave != nil))
        }
        try await verifySearch(session, voiceID: completed.id)
        session.query = ""
        panel.orderOut(nil)
        try await AppVerification.until({ session.entries.count > 1 && session.entries.contains { $0.id == completed.id } })
        var report = [
            "load_fixture_entries": String(entries),
            "load_seed_memories": String(records),
            "load_memory_write_search_cycles": String(memoryCycles),
            "load_index_rebuilds": String(memoryCycles / 20),
            "load_voice_save_with_copy_ms": format(voiceSave),
            "load_completion_observed_s": format(completion / 1000),
            "load_job_status_observed": progress.joined(separator: ","),
            "load_search_ms_p95_including_debounce": format(p95(searchTimes)),
            "load_search_count": String(searchTimes.count),
            "load_typed_insert_ms_p95": format(p95(typeTimes)),
            "load_typed_insert_count": String(typeTimes.count),
            "load_native_scroll_ms_p95": format(p95(scrollTimes)),
            "load_native_scroll_count": String(scrollTimes.count),
            "load_main_wake_ms_p95": format(p95(callbackTimes)),
            "load_main_wake_ms_max": format(callbackTimes.max() ?? 0),
            "load_typed_save_ms_to_panel_closed": typedSave.map(format) ?? "unobserved",
            "load_typed_save_verified": "true",
            "load_filtered_search_verified": "true",
            "load_transcript_bytes": String(completed.original.utf8.count),
        ]
        // Density and repeat trials measure active interaction only.
        if !density && env["HUSHMIND_QA_ACTIVE_ONLY"] != "1" {
            for interval in ["idle", "settled"] {
                let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
                let start = now()
                try await Task.sleep(for: .seconds(15))
                let elapsed = ms(since: start)
                report["load_\(interval)_seconds"] = format(elapsed / 1000)
                report["load_\(interval)_cpu_pct_one_core"] = format(
                    Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu) / (elapsed * 1_000_000) * 100)
            }
        }
        return report
    }

    /// A debounced query initially leaves the previous page on screen.
    /// Each fixture query has exactly one hit and the two hits are distinct.
    static func verifySearch(_ session: JournalSession, voiceID: UUID? = nil) async throws {
        session.query = "country"
        try await AppVerification.until {
            guard session.entries.count == 1, let hit = session.entries.first else { return false }
            return hit.kind == "voice" && hit.status == "done" && hit.original.lowercased().contains("country")
                && (voiceID == nil || voiceID == hit.id)
        }
        session.query = "qaeditorprobe"
        try await AppVerification.until {
            guard session.entries.count == 1, let hit = session.entries.first else { return false }
            return hit.kind == "text" && hit.text.hasPrefix("qaeditorprobe")
        }
    }

    private static func showEditor(_ session: JournalSession, _ recorder: RecorderPanelController,
                                   _ theme: JournalTheme) async throws -> NSWindow {
        recorder.show(session: session, theme: theme)
        guard let panel = NSApp.windows.first(where: { $0.title == "Quick Capture" }) else {
            throw AppVerification.Failure("load could not open Quick Capture")
        }
        panel.displayIfNeeded()
        if editor(in: panel) == nil {
            keyEquivalent("n", keyCode: UInt16(kVK_ANSI_N), in: panel)
        }
        do {
            try await AppVerification.until({ editor(in: panel) != nil }, seconds: 3)
        } catch {
            let height = Int(panel.frame.height)
            let firstResponder = panel.firstResponder.map { String(describing: type(of: $0)) } ?? "none"
            throw AppVerification.Failure("load editor unavailable (panel height \(height), first responder \(firstResponder))")
        }
        if let editor = editor(in: panel) { panel.makeFirstResponder(editor) }
        return panel
    }

    private static func keyEquivalent(_ characters: String, keyCode: UInt16, in window: NSWindow) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                          timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: window.windowNumber, context: nil,
                                          characters: characters, charactersIgnoringModifiers: characters,
                                          isARepeat: false, keyCode: keyCode) else { return }
        if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
    }

    private static func editor(in window: NSWindow) -> NSTextView? {
        if let focused = window.firstResponder as? NSTextView, focused.isEditable, !focused.isFieldEditor {
            return focused
        }
        return views(NSTextView.self, under: window.contentView).first { $0.isEditable && !$0.isFieldEditor }
    }

    private static func timeline(in window: NSWindow) -> NSScrollView? {
        views(NSScrollView.self, under: window.contentView).first {
            ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 80
        }
    }

    private static func views<View: NSView>(_ type: View.Type, under root: NSView?) -> [View] {
        guard let root else { return [] }
        return (root as? View).map { [$0] } ?? root.subviews.flatMap { views(type, under: $0) }
    }

    private static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
    private static func ms(since start: UInt64) -> Double {
        let end = now()
        return Double(end - min(end, start)) / 1_000_000
    }
    private static func format(_ value: Double) -> String { String(format: "%.3f", value) }

    private static func p95(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted[Int(ceil(Double(sorted.count) * 0.95)) - 1]
    }
}
#endif
