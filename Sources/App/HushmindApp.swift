import AppKit
import SwiftUI

@MainActor
final class HushmindDelegate: NSObject, NSApplicationDelegate {
    static let session = JournalSession()
    func applicationWillFinishLaunching(_ notification: Notification) {
        if LabIdentity.hasExpectedBundle { Self.session.reminders.installNotificationHandler() }
        Self.session.open()
        #if HUSHMIND_QA
        AppVerification.watchForJournal(Self.session)
        #endif
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if Self.session.ready { Task { await Self.session.reminders.refresh() } }
    }
    private var terminating = false
    private var vaultClosed = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if vaultClosed { return .terminateNow }
        let session = Self.session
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
    @StateObject private var session = HushmindDelegate.session
    @StateObject private var theme = JournalTheme()
    @StateObject private var recorder = RecorderPanelController()

    var body: some Scene {
        Window(LabIdentity.displayName, id: "journal") {
            Group {
                if session.ready {
                    JournalView { recorder.show(session: session, theme: theme) }
                        #if HUSHMIND_QA
                        .modifier(QAMoodEffects())
                        .modifier(QAMemoryEffectsModifier())
                        #endif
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
            .environmentObject(session.reviews)
            .environmentObject(session.reminders)
            .environmentObject(theme)
            .preferredColorScheme(theme.colorScheme)
            .background { JournalWindowRouter(reminders: session.reminders) }
            .onAppear {
                if !session.ready { session.open() }
                #if HUSHMIND_QA
                AppVerification.start(session: session, theme: theme, recorder: recorder)
                #endif
            }
        }
        #if HUSHMIND_QA
        // The QA runner starts from the journal scene, even after a failed launch.
        .defaultLaunchBehavior(.presented)
        #endif
        .defaultSize(width: 960, height: 620)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Quick Capture…") { recorder.show(session: session, theme: theme) }
            }
        }
        Settings {
            PreferencesView()
                .environmentObject(session.reminders)
                .environmentObject(session)
                .environmentObject(theme)
                .preferredColorScheme(theme.colorScheme)
        }
        MenuBarExtra(LabIdentity.displayName, systemImage: "waveform.badge.magnifyingglass") {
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

private struct JournalWindowRouter: View {
    @Environment(\.openWindow) private var openWindow
    let reminders: ReminderCenter
    var body: some View {
        Color.clear.onAppear {
            reminders.openJournal = {
                openWindow(id: "journal")
                NSRunningApplication.current.activate(options: [.activateAllWindows])
            }
        }
    }
}
