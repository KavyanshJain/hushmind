import AppKit
import Carbon
import SwiftUI

@MainActor
final class RecorderPanelController: ObservableObject {
    private var panel: CapturePanel?
    private var shortcut: RecorderShortcut?
    var hasShortcut: Bool { shortcut != nil }

    func installShortcut(session: JournalSession, theme: JournalTheme) {
        guard shortcut == nil else { return }
        shortcut = RecorderShortcut { [weak self, weak session, weak theme] in
            guard let self, let session, let theme else { return }
            if self.panel?.isKeyWindow == true {
                self.panel?.orderOut(nil)
            } else {
                self.show(session: session, theme: theme)
            }
        }
        if shortcut == nil {
            session.message = "Control–Option–Space is in use. Open Quick Capture from the Hushmind menu bar item."
        }
    }

    func show(session: JournalSession, theme: JournalTheme) {
        if let panel {
            if !panel.isVisible { place(panel) }
            panel.makeKeyAndOrderFront(nil)
            return
        }

        let panel = CapturePanel(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 184),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Quick Capture"
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("Hushmind Lab Quick Capture")

        let content = RecorderView(
            hide: { [weak panel] in panel?.orderOut(nil) },
            resize: { [weak self] size in self?.resize(size) },
            announceSaved: { [weak panel] in
                guard let panel else { return }
                NSAccessibility.post(
                    element: panel, notification: .announcementRequested,
                    userInfo: [.announcement: "Saved to your journal", .priority: NSAccessibilityPriorityLevel.high.rawValue]
                )
            }
        )
        .environmentObject(session)
        .environmentObject(session.reminders)
        .environmentObject(theme)
        #if HUSHMIND_VISUAL_QA
        let host = NSHostingView(rootView: content.visualAccessibilityPreview)
        #else
        let host = NSHostingView(rootView: content)
        #endif
        host.sizingOptions = []
        panel.contentView = host
        self.panel = panel
        place(panel)
        panel.makeKeyAndOrderFront(nil)
    }

    private func place(_ panel: NSPanel) {
        let position = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(position) }) ?? NSScreen.main else {
            panel.center()
            return
        }
        let visible = screen.visibleFrame
        panel.setFrameTopLeftPoint(
            NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.midY + min(180, visible.height / 4))
        )
    }

    private func resize(_ size: CGSize) {
        guard let panel, panel.frame.size != size else { return }
        let current = panel.frame
        let x = current.midX - size.width / 2
        let y = current.maxY - size.height
        if let screen = panel.screen?.visibleFrame {
            let fittedX = min(max(x, screen.minX), max(screen.maxX - size.width, screen.minX))
            let fittedY = min(max(y, screen.minY), max(screen.maxY - size.height, screen.minY))
            panel.setFrame(NSRect(origin: NSPoint(x: fittedX, y: fittedY), size: size), display: true)
        } else {
            panel.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: true)
        }
    }
}

private final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class RecorderShortcut {
    private static let signature: OSType = 0x48555348
    private var eventHandler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private let action: @MainActor @Sendable () -> Void

    init?(action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(target, { _, event, context in
            var key = EventHotKeyID()
            guard let event, let context,
                  GetEventParameter(
                      event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                      nil, MemoryLayout<EventHotKeyID>.size, nil, &key
                  ) == noErr,
                  key.signature == RecorderShortcut.signature, key.id == 1 else {
                return OSStatus(eventNotHandledErr)
            }
            let action = Unmanaged<RecorderShortcut>.fromOpaque(context).takeUnretainedValue().action
            Task { @MainActor in action() }
            return noErr
        }, 1, &type, context, &eventHandler)
        guard installed == noErr else { return nil }

        let key = EventHotKeyID(signature: Self.signature, id: 1)
        guard RegisterEventHotKey(
            UInt32(kVK_Space), UInt32(controlKey | optionKey), key, target, 0, &hotKey
        ) == noErr else { return nil }
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}

struct JournalMenu: View {
    let openJournal: () -> Void
    let openRecorder: () -> Void

    var body: some View {
        Button("Quick Capture…", systemImage: "waveform", action: openRecorder)
        Button("Open Journal", systemImage: "book", action: openJournal)
        Divider()
        #if HUSHMIND_LAB
        Button("Quit Hushmind Lab") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
        #else
        Button("Quit Hushmind") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
        #endif
    }
}

struct RecorderView: View {
    let hide: () -> Void
    let resize: (CGSize) -> Void
    let announceSaved: () -> Void

    @EnvironmentObject private var session: JournalSession
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var draftFocused: Bool
    @State private var writing = false
    #if HUSHMIND_LAB
    @State private var draftID = UUID()
    @State private var capture: MemoryCapture?
    #endif
    @State private var draft = ""
    @State private var error: String?
    @State private var saving = false
    @State private var appointment: SavedAppointment?
    @State private var discarding = false
    @State private var samples = Array(repeating: 0.0, count: 48)

    private var palette: JournalPalette { theme.palette(scheme) }
    private var active: Bool { session.captureState != .idle }
    private var pauseAvailable: Bool { session.captureState == .recording || session.captureState == .paused }
    private var canWrite: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var captureHeight: CGFloat {
        if writing { return error == nil ? 320 : 374 }
        if active { return error == nil ? 265 : 318 }
        return error == nil ? 184 : 262
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            heading
            if writing {
                textCapture
            } else if active {
                voiceCapture
            } else {
                readyControls
            }
            if let error { errorNotice(error) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(palette.ink)
        .recorderGlass(palette, radius: 26, reduceTransparency: reduceTransparency)
        .shadow(color: .black.opacity(reduceTransparency ? 0.10 : 0.22), radius: 15, y: 7)
        .padding(18)
        .frame(width: 430, height: captureHeight)
        .tint(theme.accent.color(in: scheme))
        .preferredColorScheme(theme.colorScheme)
        .savedAppointmentSheet($appointment, onDismiss: hide)
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: captureHeight)
        .onAppear { resize(CGSize(width: 430, height: captureHeight)) }
        .onChange(of: captureHeight) { _, height in resize(CGSize(width: 430, height: height)) }
        .onChange(of: session.level) { _, level in
            guard session.captureState == .recording else { return }
            samples.removeFirst()
            samples.append(max(0, min(1, level)))
        }
        .onExitCommand { hide() }
        .alert("Discard this recording?", isPresented: $discarding) {
            Button("Keep Recording", role: .cancel) { }
            Button("Discard Recording", role: .destructive) {
                session.cancelRecording()
                samples = Array(repeating: 0, count: samples.count)
                error = nil
                hide()
            }
        } message: {
            Text("This recording has not been saved.")
        }
    }

    private var heading: some View {
        HStack(spacing: 11) {
            JournalMark(color: palette.accent)
                .frame(width: 30, height: 30)
                .background(palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 0) {
                Text(writing ? "Write a thought" : "Quick Capture")
                    .font(.system(size: 21, weight: .regular, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Text(writing ? "Hushmind Lab · Save with ⌘Return" : "Hushmind Lab")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.ink)
            }
            Spacer()
            Button(action: hide) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 25, height: 25)
                    .background(palette.ink.opacity(0.07), in: Circle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(palette.ink)
            .accessibilityLabel(active ? "Hide recorder" : "Close Quick Capture")
            .help(active ? "Hide recorder. Recording continues." : "Close Quick Capture")
        }
    }

    private var readyControls: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Button("Record", systemImage: "mic.fill", action: start)
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!session.ready)
                    .help("Start recording")
                    .accessibilityIdentifier("capture.record")
                Button("Write", systemImage: "square.and.pencil") {
                    error = nil
                    #if HUSHMIND_LAB
                    if draft.isEmpty {
                        let id = UUID()
                        draftID = id
                        capture = nil
                        Task {
                            let initial = await session.beginCapture(id)
                            if id == draftID && draft.isEmpty { capture = initial }
                        }
                    }
                    #endif
                    writing = true
                    draftFocused = true
                }
                .buttonStyle(JournalGlassButtonStyle(palette: palette))
                .keyboardShortcut("n")
                .disabled(!session.ready)
                .journalControl("capture.write")
            }
            .controlSize(.large)
            Text(session.ready ? "A voice note or a few words." : "Opening your journal…")
                .font(.system(size: 12))
                .foregroundStyle(palette.ink)
        }
    }

    private var textCapture: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12).fill(palette.paper)
                if draft.isEmpty {
                    Text("What’s on your mind?")
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $draft)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(7)
                    .focused($draftFocused)
                    .disabled(saving)
                    .accessibilityLabel("Journal entry")
                    .accessibilityIdentifier("capture.editor")
                    #if HUSHMIND_QA
                    .onChange(of: draft) { SwiftUILoad.boundLength = draft.utf8.count }
                    #endif
            }
            .font(.system(size: 15, design: .serif))
            .frame(height: 133)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.rule).allowsHitTesting(false))
            HStack {
                Button("Back") {
                    writing = false
                    error = nil
                }
                .buttonStyle(JournalGlassButtonStyle(palette: palette))
                .help("Return to recording options. Your draft stays here.")
                .disabled(saving)
                Spacer()
                Button(saving ? "Saving…" : "Save Entry", systemImage: "checkmark", action: saveText)
                .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(!canWrite || saving)
                .journalControl("capture.saveText")
            }
        }
    }

    private var voiceCapture: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(spacing: 8) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(session.captureState == .recording ? palette.record : palette.muted)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(recordingLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("capture.state")
                    Spacer()
                    Text(session.elapsed >= 3_600
                         ? Duration.seconds(session.elapsed).formatted(.time(pattern: .hourMinuteSecond))
                         : Duration.seconds(session.elapsed).formatted(.time(pattern: .minuteSecond)))
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .accessibilityLabel("Elapsed time")
                }
                LiveStrip(samples: samples, palette: palette, active: session.captureState == .recording)
                    .frame(height: 27)
                    .accessibilityHidden(true)
            }
            .padding(10)
            .background(palette.paper.opacity(reduceTransparency ? 1 : 0.72), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(palette.rule.opacity(0.72)).allowsHitTesting(false))

            HStack(spacing: 7) {
                let paused = session.captureState == .paused
                Button(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") {
                    session.togglePause()
                }
                .buttonStyle(JournalGlassButtonStyle(palette: palette))
                .keyboardShortcut("p")
                .disabled(!pauseAvailable || saving)
                .accessibilityIdentifier("capture.pause")
                Spacer()
                Menu("Options", systemImage: "ellipsis.circle") {
                    Button("Save Audio Only", systemImage: "waveform") { save(transcribe: false) }
                    Divider()
                    Button("Discard Recording…", systemImage: "trash", role: .destructive) {
                        discarding = true
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .labelStyle(.iconOnly)
                .fixedSize()
                .disabled(!pauseAvailable || saving)
                .help("Recording options")
                Button("Save & Transcribe", systemImage: "checkmark") { save(transcribe: true) }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!pauseAvailable || saving)
                    .accessibilityIdentifier("capture.saveVoice")
            }
        }
    }

    private var recordingLabel: String {
        switch session.captureState {
        case .idle: "Ready"
        case .requesting: "Opening microphone…"
        case .recording: "Recording"
        case .paused: "Paused"
        case .saving: "Saving…"
        }
    }

    private func errorNotice(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(text, systemImage: "exclamationmark.circle")
                .font(.system(size: 11))
                .foregroundStyle(palette.record)
                .fixedSize(horizontal: false, vertical: true)
            if text.localizedCaseInsensitiveContains("microphone") {
                Button("Open Microphone Settings") {
                    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else { return }
                    NSWorkspace.shared.open(url)
                }
                .buttonStyle(.link)
                .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(palette.paper, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }

    private func start() {
        guard session.captureState == .idle else { return }
        error = nil
        samples = Array(repeating: 0, count: samples.count)
        Task {
            await session.startRecording()
            if session.captureState == .idle {
                error = session.message ?? "Check microphone access, then try Record again."
            }
        }
    }

    private func save(transcribe: Bool) {
        guard !saving, pauseAvailable else { return }
        saving = true
        error = nil
        Task {
            let saved = await session.saveRecording(transcribe: transcribe)
            saving = false
            if saved {
                announceSaved()
                hide()
            } else {
                error = session.message ?? "The recording couldn’t be saved. Try saving again."
            }
        }
    }

    private func saveText() {
        guard !saving, canWrite else { return }
        saving = true
        error = nil
        let text = draft
        Task {
            #if HUSHMIND_LAB
            let id = draftID
            #if HUSHMIND_QA
            SwiftUILoad.saveState = "requested"
            #endif
            let saved = await session.saveText(text, id: id, capture: capture)
            #if HUSHMIND_QA
            SwiftUILoad.saveState = saved ? "committed" : "failed"
            #endif
            #else
            let id = UUID()
            let saved = await session.saveText(text, id: id)
            #endif
            saving = false
            if saved {
                draft = ""
                writing = false
                announceSaved()
                if let offer = await SavedAppointment.offer(for: id, in: session) {
                    appointment = offer
                } else {
                    hide()
                }
            } else {
                error = session.message ?? "The entry couldn’t be saved. Try Save Entry again."
            }
        }
    }
}

private struct LiveStrip: View {
    let samples: [Double]
    let palette: JournalPalette
    let active: Bool

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(samples.count)
            for (index, sample) in samples.enumerated() {
                let height = max(2, pow(sample, 0.8) * size.height)
                let bar = CGRect(
                    x: CGFloat(index) * step + 1,
                    y: (size.height - height) / 2,
                    width: max(1, step - 3),
                    height: height
                )
                let intensity = 0.28 + Double(index) / Double(samples.count) * 0.64
                let path = RoundedRectangle(cornerRadius: 2).path(in: bar)
                context.fill(path, with: .color((active ? palette.accent : palette.muted).opacity(intensity)))
            }
        }
    }
}
