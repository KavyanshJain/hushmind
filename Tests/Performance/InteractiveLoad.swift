import AppKit
import Darwin
import Foundation

@main
struct InteractiveLoad {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 5, let duration = Double(arguments[4]), duration > 0 else {
            print("usage: HushmindLoad <fixture-root> <recording-wav> <model-bin> <recording-seconds>")
            exit(2)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            do {
                let driver = try LoadDriver(root: URL(fileURLWithPath: arguments[1], isDirectory: true))
                try await driver.run(recording: URL(fileURLWithPath: arguments[2]),
                                     model: URL(fileURLWithPath: arguments[3]),
                                     duration: duration)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Load benchmark failed: \(error)\n".utf8))
                exit(1)
            }
        }
        app.run()
    }
}

@MainActor
private final class LoadDriver: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let store: JournalStore
    private let root: URL
    private let window: NSWindow
    private let editor = NSTextView()
    private let timeline = NSTableView()
    private let scroll = NSScrollView()
    private let field = NSSearchField()
    private let status = NSTextField(labelWithString: "Hushmind performance fixture")
    private let storageQueue = DispatchQueue(label: "hushmind.benchmark.storage", qos: .userInitiated)
    private let queryMix = ["backend", "cafe cedar", "aaj badiya", "astron", "fictional entry",
                            "river draft", "journalcase043217", "zzmissing"]
    private var entries: [JournalEntry] = []
    private var ticks = 0
    private var typedCharacters = 0
    private var scrolls = 0
    private var pending = 0
    private var acceptingWork = false
    private var failure: Error?
    private var mainDispatch = [Double]()
    private var typing = [Double]()
    private var scrolling = [Double]()
    private var search = [Double]()
    private var searchToApply = [Double]()
    private var save = [Double]()

    init(root: URL) throws {
        self.root = root
        store = try JournalStore(root: root)
        window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 660, height: 480),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        configureControls()
    }

    private func configureControls() {
        window.title = "Hushmind · 30-minute Performance Fixture"
        guard let content = window.contentView else { return }
        field.frame = NSRect(x: 24, y: 430, width: 610, height: 29)
        field.placeholderString = "Search the fictional journal"
        field.target = self
        field.action = #selector(searchChanged)
        content.addSubview(field)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        column.width = 600
        timeline.addTableColumn(column)
        timeline.headerView = nil
        timeline.delegate = self
        timeline.dataSource = self
        timeline.rowHeight = 28
        scroll.frame = NSRect(x: 24, y: 136, width: 610, height: 279)
        scroll.documentView = timeline
        scroll.hasVerticalScroller = true
        content.addSubview(scroll)

        editor.frame = NSRect(x: 24, y: 48, width: 610, height: 70)
        editor.isRichText = false
        editor.allowsUndo = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        content.addSubview(editor)
        status.frame = NSRect(x: 24, y: 18, width: 610, height: 20)
        content.addSubview(status)
        window.makeFirstResponder(editor)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("journal-entry")
        let cell = (tableView.makeView(withIdentifier: id, owner: self) as? NSTextField)
            ?? NSTextField(labelWithString: "")
        cell.identifier = id
        cell.lineBreakMode = .byTruncatingTail
        cell.stringValue = entries[row].text
        return cell
    }

    func run(recording: URL, model: URL, duration: Double) async throws {
        entries = try store.list(query: "", offset: 0, limit: 50)
        guard entries.count == 50 else { throw BenchmarkError("fixture is missing the initial timeline") }
        timeline.reloadData()
        window.orderFrontRegardless()

        let id = UUID()
        let staging = root.appendingPathComponent("Staging").appendingPathComponent(id.uuidString + ".wav")
        try FileManager.default.copyItem(at: recording, to: staging)
        let saveStart = DispatchTime.now()
        try await Task.detached(priority: .userInitiated) { [store] in
            try store.saveAudio(id: id, staged: staging, transcribe: true)
        }.value
        let audioSaveMS = Self.elapsedMS(saveStart)
        guard let job = try store.claim(), job.id == id else { throw BenchmarkError("recording was not queued") }

        let monitor = SampleCollector()
        let meter = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "hushmind.benchmark.meter",
                                                                       qos: .utility))
        meter.schedule(deadline: .now(), repeating: .milliseconds(250), leeway: .milliseconds(25))
        meter.setEventHandler { @Sendable in monitor.sample() }

        let clock = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "hushmind.benchmark.clock",
                                                                        qos: .userInteractive))
        clock.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(1))
        clock.setEventHandler { @Sendable [weak self] in
            let queued = DispatchTime.now()
            DispatchQueue.main.async { [weak self] in self?.tick(queued: queued) }
        }
        acceptingWork = true
        let start = DispatchTime.now()
        let activeStart = ProcessMeter.usage(getpid())
        meter.resume()
        clock.resume()
        let transcript: String
        do {
            transcript = try await LocalSpeech.transcribe(audio: job.audio, model: model)
        } catch {
            clock.cancel()
            meter.cancel()
            throw error
        }
        let speechMS = Self.elapsedMS(start)
        acceptingWork = false
        clock.cancel()
        meter.cancel()
        while pending > 0 { try await Task.sleep(for: .milliseconds(20)) }
        if let failure { throw failure }

        try store.complete(job, text: transcript)
        let finished = try store.list(query: "", offset: 0, limit: save.count + 2).first { $0.id == id }
        guard finished?.status == "done", finished?.original == transcript, !transcript.isEmpty else {
            throw BenchmarkError("finished transcript was not durably indexed")
        }
        guard try store.list(query: "country", offset: 0, limit: 50).contains(where: { $0.id == id }) else {
            throw BenchmarkError("fixture transcript did not match the expected spoken word")
        }
        status.stringValue = "Transcribed. Measuring idle CPU…"
        let activeEnd = ProcessMeter.usage(getpid())
        let samples = monitor.finalize()
        samples.network?.report()

        let idleStart = DispatchTime.now()
        let idleCPUStart = ProcessMeter.usage(getpid())?.cpuNS
        try await Task.sleep(for: .seconds(15))
        let idleCPUEnd = ProcessMeter.usage(getpid())?.cpuNS
        let idleSeconds = Self.elapsedMS(idleStart) / 1_000
        let seconds = speechMS / 1_000

        print("Speech input: \(Self.format(duration)) s")
        print("Durable voice save: \(Self.format(audioSaveMS)) ms")
        print("Transcription: \(Self.format(seconds)) s wall, \(Self.format(duration / seconds))× real time")
        print("Persisted searchable transcript: \(transcript.utf8.count) bytes")
        print("Typing: \(typedCharacters) characters; scrolls: \(scrolls); typed saves: \(save.count); searches: \(search.count)")
        printStats("Main dispatch latency", mainDispatch)
        printStats("Native text insertion", typing)
        printStats("Native scrolling", scrolling)
        printStats("Durable typed save with queue wait", save)
        printStats("SQLite search with lock wait", search)
        printStats("Search event to refreshed AppKit timeline", searchToApply)
        print("Meter: \(samples.samples) samples, \(samples.childSamples) with speech helper")
        print("Peak simultaneous RSS, app + child: \(Self.format(Double(samples.peakRSS) / 1_048_576)) MiB")
        print("Peak simultaneous physical footprint, app + child: \(Self.format(Double(samples.peakFootprint) / 1_048_576)) MiB")
        if let activeStart, let activeEnd {
            let appEnergy = activeEnd.energyNJ - min(activeEnd.energyNJ, activeStart.energyNJ)
            let childEnergy = samples.children.values.reduce(0) { $0 + $1.energyNJ }
            let appCPU = activeEnd.cpuNS - min(activeEnd.cpuNS, activeStart.cpuNS)
            let childCPU = samples.children.values.reduce(0) { $0 + $1.cpuNS }
            print("Process energy: \(Self.format(Double(appEnergy) / 1e9)) J app, \(Self.format(Double(childEnergy) / 1e9)) J sampled helper")
            print("Process CPU time: \(Self.format(Double(appCPU) / 1e9)) s app, \(Self.format(Double(childCPU) / 1e9)) s sampled helper")
        }
        print("Peak observed IPv4/IPv6 sockets: \(samples.maxIPSockets); FD inspection failures: \(samples.socketReadFailures)")
        if let idleCPUStart, let idleCPUEnd {
            let cpuPercent = Double(idleCPUEnd - idleCPUStart) / (idleSeconds * 1e9) * 100
            print("Idle app CPU after completion: \(Self.format(cpuPercent))% of one core over \(Self.format(idleSeconds)) s")
        }
    }

    private func tick(queued: DispatchTime) {
        guard acceptingWork else { return }
        mainDispatch.append(Self.elapsedMS(queued))
        ticks += 1

        let startTyping = DispatchTime.now()
        let sentence = Array("fictional journal test ")
        editor.insertText(String(sentence[ticks % sentence.count]), replacementRange: NSRange(location: NSNotFound, length: 0))
        typedCharacters += 1
        typing.append(Self.elapsedMS(startTyping))

        if ticks.isMultiple(of: 2), !entries.isEmpty {
            let startScrolling = DispatchTime.now()
            timeline.scrollRowToVisible((ticks * 7) % entries.count)
            scrolling.append(Self.elapsedMS(startScrolling))
            scrolls += 1
        }

        if ticks.isMultiple(of: 5) {
            field.stringValue = queryMix[(ticks / 5 - 1) % queryMix.count]
            NSApplication.shared.sendAction(#selector(searchChanged), to: self, from: field)
        }

        if ticks.isMultiple(of: 10) {
            let id = UUID()
            let captured = editor.string
            guard !captured.isEmpty else {
                failure = BenchmarkError("native editor did not retain typed characters")
                return
            }
            let body = "Fictional note \(ticks): " + captured
            editor.string = ""
            let start = DispatchTime.now()
            let journal = store
            pending += 1
            storageQueue.async { [weak self] in
                let result = Result { try journal.saveText(id: id, text: body) }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.pending -= 1
                    switch result {
                    case .success: self.save.append(Self.elapsedMS(start))
                    case let .failure(error): self.failure = error
                    }
                }
            }
        }
    }

    @objc private func searchChanged() {
        let query = field.stringValue
        let start = DispatchTime.now()
        let journal = store
        pending += 1
        storageQueue.async { [weak self] in
            let lookup = DispatchTime.now()
            let result = Result { try journal.list(query: query, offset: 0, limit: 50) }
            let searchDuration = Self.elapsedMS(lookup)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pending -= 1
                switch result {
                case let .success(rows):
                    self.search.append(searchDuration)
                    self.entries = rows
                    self.timeline.reloadData()
                    self.searchToApply.append(Self.elapsedMS(start))
                    self.status.stringValue = "Typing, scrolling and searching during local transcription"
                case let .failure(error):
                    self.failure = error
                }
            }
        }
    }

    nonisolated private static func elapsedMS(_ start: DispatchTime) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
    }

    private static func format(_ value: Double) -> String { String(format: "%.3f", value) }

    private func printStats(_ label: String, _ observed: [Double]) {
        let sorted = observed.sorted()
        guard let maximum = sorted.last else { print("\(label): no samples"); return }
        let p95 = sorted[Int(ceil(Double(sorted.count) * 0.95)) - 1]
        print("\(label): n=\(sorted.count), p95 \(Self.format(p95)) ms, max \(Self.format(maximum)) ms")
    }
}

private final class SampleCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var meter = ProcessMeter()
    private var done = false

    func sample() {
        lock.withLock {
            if !done { meter.sample() }
        }
    }

    func finalize() -> ProcessMeter {
        lock.withLock {
            done = true
            return meter
        }
    }
}

private struct BenchmarkError: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}
