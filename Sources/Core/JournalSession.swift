import AppKit
import AVFoundation
import Combine
import Foundation

@MainActor
final class JournalSession: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []
    @Published var query = "" { didSet { if oldValue != query { scheduleRead(delay: true) } } }
    @Published private(set) var canLoadMore = false
    @Published private(set) var captureState = CaptureState.idle
    @Published private(set) var level = 0.0
    @Published private(set) var elapsed: TimeInterval = 0
    @Published var message: String?
    @Published private(set) var processingPaused: Bool
    @Published private(set) var modelURL: URL?
    @Published private(set) var ready = false
    @Published private(set) var opening = false
    @Published private(set) var retentionDays: Int

    @Published private(set) var playingID: UUID?
    private var player: AVAudioPlayer?
    private let playbackDelegate = PlaybackDelegate()
    private let microphone = MicrophoneCapture()
    private let defaults = UserDefaults.standard
    let reviews = ReviewCenter()
    let moods = MoodCenter()
    let reminders = ReminderCenter()
    private var store: JournalStore?
    private var vault: JournalVault?
    private var readTask: Task<Void, Never>?
    private var processing: Task<Void, Never>?
    private var recordTimer: Timer?
    private var retentionTimer: Timer?
    private var recordingID: UUID?
    private var recordingStart: (Date, TimeZone)?
    private var stage: URL?
    private var closedCapture = false
    private var accumulated: TimeInterval = 0
    private var segmentStart: TimeInterval = 0
    private var shuttingDown = false
    private var pendingStoreOperations = 0
    private var readVersion = 0
    private let pageSize = 40

    init() {
        #if HUSHMIND_QA
        let phase = ProcessInfo.processInfo.environment["HUSHMIND_QA_PHASE"]
        if phase == "moodUpgrade" || phase == "moodPictures" {
            UserDefaults.standard.set(true, forKey: "processingPaused")
            UserDefaults.standard.set(17, forKey: "retentionDays")
        }
        if phase == "reviewUpgrade" {
            UserDefaults.standard.set(30, forKey: "retentionDays")
        }
        #endif
        processingPaused = UserDefaults.standard.bool(forKey: "processingPaused")
        retentionDays = UserDefaults.standard.object(forKey: "retentionDays") as? Int ?? 30
        if let path = UserDefaults.standard.string(forKey: "speechModel") {
            modelURL = URL(fileURLWithPath: path)
        } else {
            modelURL = Bundle.main.url(forResource: "ggml-base", withExtension: "bin", subdirectory: "models")
        }
    }

    func open() {
        guard !opening, !ready, !shuttingDown else { return }
        opening = true
        message = nil
        Task {
            do {
                let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                       appropriateFor: nil, create: true)
                var folder = base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.hushmind.journal")
                #if HUSHMIND_QA
                if let path = ProcessInfo.processInfo.environment["HUSHMIND_QA_DIR"] {
                    folder = URL(fileURLWithPath: path).appendingPathComponent("Vault")
                }
                #endif
                let vaultFolder = folder
                let pair = try await Task.detached(priority: .userInitiated) {
                    let vault = try JournalVault(container: vaultFolder)
                    do {
                        #if HUSHMIND_QA
                        let unlockStart = Date()
                        #endif
                        try vault.unlock()
                        #if HUSHMIND_QA
                        let unlockMS = Date().timeIntervalSince(unlockStart) * 1000
                        if let fixture = ProcessInfo.processInfo.environment["HUSHMIND_QA_FIXTURE"] {
                            let database = vault.root.appendingPathComponent("Journal.sqlite3")
                            if !FileManager.default.fileExists(atPath: database.path) {
                                let source = URL(fileURLWithPath: fixture)
                                try FileManager.default.copyItem(at: source, to: database)
                                let audio = source.deletingLastPathComponent().appendingPathComponent("Audio")
                                if FileManager.default.fileExists(atPath: audio.path) {
                                    try FileManager.default.copyItem(at: audio, to: vault.root.appendingPathComponent("Audio"))
                                }
                            }
                        }
                        let storeStart = Date()
                        #endif
                        let store = try JournalStore(root: vault.root)
                        #if HUSHMIND_QA
                        if let qaDir = ProcessInfo.processInfo.environment["HUSHMIND_QA_DIR"],
                           let phase = ProcessInfo.processInfo.environment["HUSHMIND_QA_PHASE"] {
                            let timing = ["unlock_ms": unlockMS, "store_open_ms": Date().timeIntervalSince(storeStart) * 1000]
                            let profile = URL(fileURLWithPath: qaDir).appendingPathComponent(phase + "-profile.json")
                            try JSONEncoder().encode(timing).write(to: profile)
                        }
                        #endif
                        // A quit or crash before Save leaves a protected draft. Keep it audio-only.
                        let staging = vault.root.appendingPathComponent("Staging")
                        for file in try FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: [.fileSizeKey]) {
                            guard file.pathExtension == "wav", let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                                  (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 > 44 else { continue }
                            let created = try file.resourceValues(forKeys: [.creationDateKey]).creationDate ?? Date()
                            try store.saveAudio(id: id, staged: file, transcribe: false, recordedAt: created)
                        }
                        return (vault, store)
                    } catch {
                        try? vault.seal()
                        throw error
                    }
                }.value
                vault = pair.0
                store = pair.1
                moods.attach(pair.1)
                reviews.attach(store: pair.1)
                reminders.attach(store: pair.1)
                ready = true
                refresh()
                prune()
                activateRetentionTimer()
                processPending()
            } catch { report(error) }
            opening = false
        }
    }

    func entry(id: UUID) async -> JournalEntry? {
        guard !shuttingDown, let store else { return nil }
        pendingStoreOperations += 1
        defer { pendingStoreOperations -= 1 }
        do { return try await Task.detached(priority: .userInitiated) { try store.entry(id: id) }.value }
        catch { report(error); return nil }
    }

    func refresh() {
        scheduleRead(delay: false)
        moods.reload()
    }
    func loadMore() { guard canLoadMore else { return }; scheduleRead(delay: false, append: true) }

    private func scheduleRead(delay: Bool, append: Bool = false) {
        readTask?.cancel()
        guard !shuttingDown, let store else { return }
        readVersion += 1
        let version = readVersion, term = query, offset = append ? entries.count : 0, size = pageSize
        if !append { canLoadMore = false }
        readTask = Task {
            if delay { try? await Task.sleep(for: .milliseconds(40)) }
            guard !Task.isCancelled else { return }
            pendingStoreOperations += 1
            defer { pendingStoreOperations -= 1 }
            do {
                let rows = try await Task.detached(priority: .userInitiated) {
                    try store.list(query: term, offset: offset, limit: size + 1)
                }.value
                guard version == readVersion, !Task.isCancelled else { return }
                canLoadMore = rows.count > size
                entries = (append ? entries : []) + Array(rows.prefix(size))
            } catch { if !Task.isCancelled { report(error) } }
        }
    }

    func saveText(_ text: String, id: UUID = UUID()) async -> Bool {
        guard !shuttingDown, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let store else { return false }
        pendingStoreOperations += 1
        defer { pendingStoreOperations -= 1 }
        do {
            try await Task.detached(priority: .userInitiated) { try store.saveText(id: id, text: text) }.value
            refresh()
            return true
        }
        catch { report(error); return false }
    }

    func update(_ entry: JournalEntry, text: String) async -> Bool {
        guard !shuttingDown, let store else { return false }
        pendingStoreOperations += 1
        defer { pendingStoreOperations -= 1 }
        do {
            try await Task.detached(priority: .userInitiated) { try store.update(id: entry.id, text: text) }.value
            refresh()
            return true
        }
        catch { report(error); return false }
    }

    func retry(_ entry: JournalEntry) {
        guard let store else { return }
        do { try store.retry(id: entry.id); message = nil; refresh(); processPending() }
        catch { report(error) }
    }

    func delete(_ entry: JournalEntry) {
        guard !shuttingDown, let store else { return }
        if playingID == entry.id { stopPlayback() }
        pendingStoreOperations += 1
        Task {
            defer { pendingStoreOperations -= 1 }
            do { try await Task.detached { try store.delete(id: entry.id) }.value }
            catch { report(error) }
            refresh()
            await reminders.refresh()
        }
    }

    func togglePlayback(_ entry: JournalEntry) {
        if playingID == entry.id { stopPlayback(); return }
        guard !shuttingDown, let store, captureState == .idle else { return }
        stopPlayback()
        do {
            let audio = try store.recordingURL(id: entry.id)
            let next = try AVAudioPlayer(contentsOf: audio)
            playbackDelegate.ended = { [weak self] in self?.stopPlayback() }
            next.delegate = playbackDelegate
            guard next.play() else { throw JournalStoreError.recordingUnavailable }
            player = next; playingID = entry.id
        } catch { report(error) }
    }

    func stopPlayback() {
        player?.stop(); player = nil; playingID = nil
    }

    func chooseModel(_ url: URL) {
        guard url.isFileURL, FileManager.default.isReadableFile(atPath: url.path) else {
            message = "Choose a readable local Whisper model file."; return
        }
        modelURL = url
        defaults.set(url.path, forKey: "speechModel")
        processPending()
    }

    func setProcessingPaused(_ paused: Bool) {
        processingPaused = paused
        defaults.set(paused, forKey: "processingPaused")
        if paused { processing?.cancel() } else { processPending() }
    }

    func setRetention(_ days: Int) {
        guard days >= -1 else { return }
        retentionDays = days
        defaults.set(days, forKey: "retentionDays")
        prune()
    }

    func clearRecordings() {
        stopPlayback()
        guard !shuttingDown, let store else { return }
        pendingStoreOperations += 1
        Task {
            defer { pendingStoreOperations -= 1 }
            do { try await Task.detached { try store.clearAudio() }.value; processing?.cancel(); refresh() } catch { report(error) }
        }
    }

    private func activateRetentionTimer() {
        retentionTimer?.invalidate()
        guard let next = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.prune(); self?.activateRetentionTimer() }
        }
        timer.tolerance = 120
        RunLoop.main.add(timer, forMode: .common)
        retentionTimer = timer
    }

    private func prune() {
        guard !shuttingDown, retentionDays >= 0, let store else { return }
        let includeAudioOnly = retentionDays > 0
        let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86400)
        pendingStoreOperations += 1
        Task {
            defer { pendingStoreOperations -= 1 }
            do {
                let changed = try await Task.detached(priority: .utility) {
                    try store.pruneAudio(olderThan: cutoff, includeAudioOnly: includeAudioOnly)
                }.value
                if changed { refresh() }
            }
            catch { report(error) }
        }
    }

    private func processPending() {
        guard !shuttingDown, !processingPaused, processing == nil, let store else { return }
        processing = Task {
            defer { processing = nil }
            while !Task.isCancelled && !processingPaused && !shuttingDown {
                guard let modelURL, FileManager.default.isReadableFile(atPath: modelURL.path) else {
                    message = "Choose an installed local Whisper model in Settings to transcribe recordings."
                    break
                }
                do {
                    guard let job = try await Task.detached(priority: .utility, operation: { try store.claim() }).value else { break }
                    refresh()
                    do {
                        try Task.checkCancellation()
                        let transcript = try await LocalSpeech.transcribe(audio: job.audio, model: modelURL)
                        try Task.checkCancellation()
                        try store.complete(job, text: transcript)
                        prune()
                    } catch {
                        if Task.isCancelled { try store.release(job) }
                        else { try store.fail(job); report(error) }
                    }
                    refresh()
                } catch { report(error); break }
            }
            // A swift pause/resume or model change can arrive before cancellation finishes.
            if Task.isCancelled && !processingPaused && !shuttingDown {
                Task { self.processPending() }
            }
        }
    }

    func startRecording() async {
        guard !shuttingDown, captureState == .idle, let vault, ready else { return }
        stopPlayback()
        let id = UUID(), file = vault.root.appendingPathComponent("Staging").appendingPathComponent(id.uuidString + ".wav")
        recordingID = id; stage = file; closedCapture = false
        captureState = .requesting; message = nil
        do {
            try await microphone.start(to: file)
            guard recordingID == id else { microphone.cancel(); return }
            recordingStart = (Date(), .current)
            accumulated = 0; elapsed = 0
            captureState = .recording; startMeter()
        } catch {
            microphone.cancel()
            try? FileManager.default.removeItem(at: file)
            resetCapture()
            report(error)
        }
    }

    func togglePause() {
        if captureState == .recording {
            microphone.pause()
            accumulated += ProcessInfo.processInfo.systemUptime - segmentStart
            elapsed = accumulated; stopMeter(); captureState = .paused
        } else if captureState == .paused && !closedCapture {
            do { try microphone.resume(); captureState = .recording; startMeter() } catch { report(error) }
        }
    }

    func saveRecording(transcribe: Bool) async -> Bool {
        guard [.paused, .recording].contains(captureState), let id = recordingID, let file = stage, let store else { return false }
        captureState = .saving; stopMeter()
        do {
            if !closedCapture { try microphone.finish(); closedCapture = true }
            let (date, zone) = recordingStart ?? (Date(), .current)
            try await Task.detached(priority: .userInitiated) {
                try store.saveAudio(id: id, staged: file, transcribe: transcribe, recordedAt: date, zone: zone)
            }.value
            resetCapture(); refresh(); processPending(); return true
        } catch { captureState = .paused; report(error); return false }
    }

    func cancelRecording() {
        guard captureState != .saving && captureState != .requesting else { return }
        microphone.cancel()
        if let stage { try? FileManager.default.removeItem(at: stage) }
        resetCapture()
    }

    private func startMeter() {
        stopMeter()
        segmentStart = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.captureState == .recording else { return }
                self.level = self.microphone.level
                self.elapsed = self.accumulated + ProcessInfo.processInfo.systemUptime - self.segmentStart
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        recordTimer = timer
    }

    private func stopMeter() { recordTimer?.invalidate(); recordTimer = nil; level = 0 }
    private func resetCapture() {
        stopMeter(); recordingID = nil; recordingStart = nil; stage = nil; closedCapture = false
        elapsed = 0; accumulated = 0; captureState = .idle
    }

    func shutdown() async -> Bool {
        shuttingDown = true
        stopPlayback()
        if captureState == .requesting {
            microphone.cancel()
            resetCapture()
        }
        while opening || captureState == .saving {
            try? await Task.sleep(for: .milliseconds(50))
        }
        if [.recording, .paused].contains(captureState), !(await saveRecording(transcribe: false)) {
            shuttingDown = false; return false
        }
        processing?.cancel(); await processing?.value
        readTask?.cancel(); await readTask?.value
        retentionTimer?.invalidate()
        while pendingStoreOperations > 0 { try? await Task.sleep(for: .milliseconds(15)) }
        await moods.detach()
        await reviews.detach()
        await reminders.prepareToClose()
        store = nil; ready = false
        do {
            if let vault { try await Task.detached { try vault.seal() }.value }
            self.vault = nil; return true
        } catch {
            self.vault = nil; shuttingDown = false
            report(error); open(); return false
        }
    }

    #if HUSHMIND_QA
    // Replace only the microphone input with a finished public-domain WAV.
    func saveFixture(_ url: URL, transcribe: Bool) async throws -> Bool {
        guard let vault, captureState == .idle else { return false }
        stopPlayback()
        let id = UUID(), file = vault.root.appendingPathComponent("Staging").appendingPathComponent(id.uuidString + ".wav")
        try FileManager.default.copyItem(at: url, to: file)
        recordingID = id; stage = file; closedCapture = true; captureState = .paused
        return await saveRecording(transcribe: transcribe)
    }
    #endif

    private func report(_ error: Error) {
        message = (error as? LocalizedError)?.errorDescription ?? "Hushmind couldn’t finish that operation. Please try again."
    }
}

private final class PlaybackDelegate: NSObject, AVAudioPlayerDelegate {
    var ended: (@MainActor () -> Void)?
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in ended?() }
    }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in ended?() }
    }
}
