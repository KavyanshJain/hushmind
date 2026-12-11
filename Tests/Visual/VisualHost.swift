import AppKit
import SwiftUI

extension View {
    var visualAccessibilityPreview: some View {
        let reducedEffects = ProcessInfo.processInfo.environment["HUSHMIND_VISUAL_MODE"] == "accessibility"
        return self
            .environment(\._accessibilityReduceMotion, reducedEffects)
            .environment(\._accessibilityReduceTransparency, reducedEffects)
    }
}

@main
struct VisualHost: App {
    @StateObject private var session = JournalSession()
    @StateObject private var recorder = RecorderPanelController()
    @StateObject private var theme = JournalTheme(defaults: UserDefaults(suiteName: "HushmindVisualFixture")!)
    @StateObject private var reviews = ReviewCenter()
    @StateObject private var reminders = ReminderCenter()

    var body: some Scene {
        Window("Hushmind Visual Fixture", id: "visual-fixture") {
            JournalView { recorder.show(session: session, theme: theme) }
                .environmentObject(session)
                .environmentObject(theme)
                .environmentObject(reviews)
                .environmentObject(reminders)
                .visualAccessibilityPreview
                .preferredColorScheme(theme.colorScheme)
                .onAppear {
                    VisualRun.start(session: session, theme: theme, recorder: recorder)
                }
        }
        .defaultSize(width: 970, height: 610)
        .restorationBehavior(.disabled)
        Settings {
            PreferencesView()
                .environmentObject(session)
                .environmentObject(theme)
                .environmentObject(reminders)
                .visualAccessibilityPreview
        }
    }
}

@MainActor
private enum VisualRun {
    private static var started = false

    static func start(session: JournalSession, theme: JournalTheme, recorder: RecorderPanelController) {
        guard !started else { return }
        started = true
        let environment = ProcessInfo.processInfo.environment
        guard let output = environment["HUSHMIND_VISUAL_OUTPUT"],
              let mode = environment["HUSHMIND_VISUAL_MODE"] else { return }
        let folder = URL(fileURLWithPath: output, isDirectory: true)
        Task {
            let launchTime = ContinuousClock.now
            if mode == "persistence" {
                guard theme.appearance == .dark && theme.accent == .moss else {
                    report("Saved Graphite/Moss appearance did not survive relaunch.", as: "failure", in: folder)
                    NSApp.terminate(nil)
                    return
                }
                report("Graphite and Moss verified after relaunch.", as: "persistence", in: folder)
                NSApp.terminate(nil)
                return
            }
            theme.appearance = mode == "light" ? .light : .dark
            theme.accent = mode == "light" ? .iris : .moss
            try? await Task.sleep(for: .milliseconds(600))
            guard let window = NSApp.windows.first(where: { $0.title == "Hushmind Visual Fixture" }) else {
                report("Journal window did not open.", as: "failure", in: folder)
                return
            }
            window.center()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            window.displayIfNeeded()
            report(String(window.windowNumber), as: "journal", in: folder)
            while !Task.isCancelled && launchTime.duration(to: .now) < .seconds(70) {
                let command = folder.appendingPathComponent("command")
                if let instruction = try? String(contentsOf: command, encoding: .utf8) {
                    try? FileManager.default.removeItem(at: command)
                    switch instruction.trimmingCharacters(in: .whitespacesAndNewlines) {
                    case "open":
                        recorder.show(session: session, theme: theme)
                        if let panel = capturePanel {
                            panel.displayIfNeeded()
                            report(String(panel.windowNumber), as: "recorder", in: folder)
                            let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
                            report(frontmost == getpid() ? "fixture foreground" : "another app foreground",
                                   as: "focus", in: folder)
                        }
                    case "record":
                        press(36, characters: "\r")
                        try? await Task.sleep(for: .milliseconds(400))
                        report(session.captureState == .recording ? "keyboard" : "failed", as: "recorded", in: folder)
                    case "pause":
                        press(35, characters: "p", flags: .command)
                        try? await Task.sleep(for: .milliseconds(350))
                        report(session.captureState == .paused ? "keyboard" : "failed", as: "paused", in: folder)
                    case "save":
                        press(36, characters: "\r", flags: .command)
                        try? await Task.sleep(for: .milliseconds(350))
                        let saved = session.entries.first?.status == "pending" && !(capturePanel?.isVisible ?? true)
                        report(saved ? "keyboard" : "failed", as: "saved", in: folder)
                    case "settle":
                        report("Idle sampling window", as: "settling", in: folder)
                        try? await Task.sleep(for: .seconds(8))
                    case "quit":
                        NSApp.terminate(nil)
                        return
                    default:
                        break
                    }
                }
                try? await Task.sleep(for: .milliseconds(90))
            }
            NSApp.terminate(nil)
        }
    }

    private static var capturePanel: NSWindow? {
        NSApp.windows.first(where: { $0.title == "Quick Capture" })
    }

    private static func report(_ value: String, as name: String, in folder: URL) {
        try? value.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private static func press(_ key: UInt16, characters: String, flags: NSEvent.ModifierFlags = []) {
        guard let panel = capturePanel,
              let event = NSEvent.keyEvent(
                  with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                  windowNumber: panel.windowNumber, context: nil, characters: characters,
                  charactersIgnoringModifiers: characters, isARepeat: false, keyCode: key
              ) else { return }
        NSApp.postEvent(event, atStart: false)
    }
}
