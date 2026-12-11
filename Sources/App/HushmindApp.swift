import AppKit
import SwiftUI

@MainActor
final class HushmindDelegate: NSObject, NSApplicationDelegate {
    var session: JournalSession?
    private var terminating = false
    private var vaultClosed = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if vaultClosed { return .terminateNow }
        guard let session else { return .terminateNow }
        guard !terminating else { return .terminateCancel }
        terminating = true
        Task {
            let sealed = await session.shutdown()
            terminating = false
            if sealed { vaultClosed = true; sender.terminate(nil) }
        }
        // AppKit enters a modal wait for terminateLater, preventing a main-actor
        // shutdown task from draining when Quit originates inside another task.
        return .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldSaveApplicationState(_ sender: NSApplication) -> Bool { false }
    func applicationShouldRestoreApplicationState(_ sender: NSApplication) -> Bool { false }
}

@main
struct HushmindApp: App {
    @NSApplicationDelegateAdaptor(HushmindDelegate.self) private var delegate
    @StateObject private var session = JournalSession()
    @StateObject private var theme = JournalTheme()
    @StateObject private var recorder = RecorderPanelController()

    var body: some Scene {
        Window("Hushmind", id: "journal") {
            Group {
                if session.ready {
                    JournalView { recorder.show(session: session, theme: theme) }
                } else {
                    VStack(spacing: 16) {
                        JournalMark(color: .accentColor)
                        if session.opening {
                            ProgressView("Opening your journal…")
                        } else if let message = session.message {
                            Text(message).multilineTextAlignment(.center)
                            Button("Try Again") { session.open() }.keyboardShortcut(.defaultAction)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(30)
                }
            }
            .environmentObject(session)
            .environmentObject(theme)
            .preferredColorScheme(theme.colorScheme)
            .onAppear {
                delegate.session = session
                recorder.installShortcut(session: session, theme: theme)
                if !session.ready { session.open() }
                #if HUSHMIND_QA
                AppVerification.start(session: session, theme: theme, recorder: recorder)
                #endif
            }
        }
        .defaultSize(width: 960, height: 620)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Quick Capture…") { recorder.show(session: session, theme: theme) }
            }
        }
        Settings {
            PreferencesView()
                .environmentObject(session)
                .environmentObject(theme)
                .preferredColorScheme(theme.colorScheme)
        }
        MenuBarExtra("Hushmind", systemImage: "waveform") {
            StatusMenu { recorder.show(session: session, theme: theme) }
        }
    }
}

private struct StatusMenu: View {
    @Environment(\.openWindow) private var openWindow
    let showRecorder: () -> Void
    var body: some View {
        JournalMenu(openJournal: {
            openWindow(id: "journal")
            NSRunningApplication.current.activate(options: [.activateAllWindows])
        }, openRecorder: showRecorder)
    }
}
