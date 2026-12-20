import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct PreferencesView: View {
    @EnvironmentObject private var session: JournalSession
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @State private var customDays = ""
    @State private var managing = false
    @FocusState private var memoryFocus: JournalSearchField?
    @Environment(\.openWindow) private var openWindow
    @State private var showClear = false

    private var palette: JournalPalette { theme.palette(scheme) }
    private var customDuration: Int? {
        guard let days = Int(customDays.trimmingCharacters(in: .whitespacesAndNewlines)), days > 0 else {
            return nil
        }
        return days
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                Text("Settings")
                    .font(.system(size: 40, design: .serif))
                    .tracking(-1.2)
                    .accessibilityAddTraits(.isHeader)

                settingsSection("Appearance", symbol: "circle.lefthalf.filled") { appearanceControls }
                #if HUSHMIND_LAB
                settingsSection("Personal memory", symbol: "lock.shield") {
                    Text("Choose what Hushmind can remember on this Mac. You can pause memory, correct details or forget them at any time.")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Button("Manage Memory and Privacy…") { managing = true }
                        .disabled(!session.ready)
                        .journalControl("settings.memory")
                    WeeklySettings(weekly: session.reminders.weekly)
                        .disabled(!session.ready)
                }
                #endif
                settingsSection("Local Speech", symbol: "waveform") { speechControls }
                settingsSection("Notifications", symbol: "bell") { DailyReminderSettings() }
                settingsSection("Recording Retention", symbol: "externaldrive") { retentionControls }
                if let message = session.message, !message.isEmpty {
                    Label(message, systemImage: "info.circle")
                        .font(.system(size: 12))
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.raised, in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityIdentifier("settings.feedback")
                }
            }
            .padding(26)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .frame(width: 595, height: 660)
        .foregroundStyle(palette.ink)
        .background(palette.paper)
        .tint(palette.accent)
        .preferredColorScheme(theme.colorScheme)
        #if HUSHMIND_LAB
        .sheet(isPresented: $managing) {
            VStack(spacing: 0) {
                MemoryView(center: session.memory, searchFocus: $memoryFocus, openSource: { id, quote in
                    Task {
                        guard let entry = await session.entry(id: id), entry.text.utf8.elementsEqual(quote.utf8) else { return }
                        managing = false
                        session.reminders.requestedSourceQuote = quote
                        session.reminders.requestedSource = id
                        openWindow(id: "journal")
                    }
                }, didExcludeSource: {
                    session.moods.reload()
                    session.refresh()
                    Task { await session.reminders.refresh() }
                })
                HStack {
                    Button("Find Memory") { memoryFocus = .memory }.keyboardShortcut("f")
                    Spacer()
                    Button("Done") { managing = false }.keyboardShortcut(.cancelAction)
                        .journalControl("settings.memory.done")
                }.padding([.horizontal, .bottom], 20)
            }
            .frame(width: 770, height: 550)
            .foregroundStyle(palette.ink).background(palette.paper).tint(palette.accent)
        }
        #endif
        .confirmationDialog("Clear all recordings?", isPresented: $showClear) {
            Button("Clear All Recordings", role: .destructive) { session.clearRecordings() }
        } message: {
            Text("This permanently deletes saved audio. Written entries and existing transcripts stay in the journal.")
        }
    }

    private var appearanceControls: some View {
        VStack(alignment: .leading, spacing: 13) {
            Picker("Appearance", selection: $theme.appearance) {
                ForEach(JournalAppearance.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Appearance")
            .accessibilityIdentifier("settings.appearance")

            HStack(spacing: 10) {
                Text("Accent")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .padding(.trailing, 4)
                ForEach(JournalAccent.allCases) { option in
                    accentOption(option)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func accentOption(_ option: JournalAccent) -> some View {
        Button {
            theme.accent = option
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(option.color(in: palette.scheme))
                    .frame(width: 12, height: 12)
                    .overlay {
                        if theme.accent == option {
                            Image(systemName: "checkmark")
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(palette.onAccent)
                        }
                    }
                Text(option.title)
                    .font(.system(size: 11, weight: theme.accent == option ? .semibold : .regular))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background(theme.accent == option ? palette.raised : .clear, in: Capsule())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(theme.accent == option ? [.isSelected] : [])
        .accessibilityIdentifier("settings.accent.\(option.rawValue)")
    }

    private var speechControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(session.modelURL?.lastPathComponent ?? "Speech model needed")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(session.modelURL == nil
                         ? "Choose a local Whisper model to transcribe saved voice notes."
                         : "Transcription runs on this Mac.")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.muted)
                }
                Spacer()
                Button("Choose Model…", action: chooseModel)
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("settings.chooseModel")
            }

            Divider()
            Toggle("Pause Transcription", isOn: Binding(
                get: { session.processingPaused }, set: { session.setProcessingPaused($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityIdentifier("settings.pauseProcessing")
        }
    }

    private var retentionControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker("Keep audio", selection: Binding(get: { session.retentionDays }, set: { session.setRetention($0) })) {
                Text("After successful transcription").tag(0)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
                Text("90 days").tag(90)
                Text("Forever").tag(-1)
                if ![0, 7, 30, 90, -1].contains(session.retentionDays) {
                    Text("\(session.retentionDays) days").tag(session.retentionDays)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("settings.retention")

            HStack(spacing: 7) {
                TextField("Custom days", text: $customDays)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 105)
                    .accessibilityLabel("Custom retention days")
                    .onSubmit(applyCustomRetention)
                Button("Apply", action: applyCustomRetention)
                    .buttonStyle(.glass)
                    .disabled(customDuration == nil)
                Spacer()
            }
            Text(session.retentionDays == 0
                 ? "Audio is removed as soon as its transcript is saved."
                 : session.retentionDays == -1
                 ? "Audio stays on this Mac until you clear it or delete the entry."
                 : "Audio is removed at the chosen age. Recordings awaiting a transcript are kept.")
                .font(.system(size: 11))
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("Written entries and transcripts stay in your journal until you delete them.")
                .font(.system(size: 11))
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Button("Clear All Recordings…", systemImage: "trash", role: .destructive) { showClear = true }
                .buttonStyle(.glass)
                .foregroundStyle(palette.record)
                .accessibilityIdentifier("settings.clearRecordings")
        }
    }

    private func settingsSection<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol)
                .font(.system(size: 16, weight: .regular, design: .serif))
                .foregroundStyle(palette.accent)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(13)
        .background(palette.raised.opacity(0.37), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.rule).allowsHitTesting(false))
    }

    private func chooseModel() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Local Speech Model"
        panel.prompt = "Use Model"
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        if let bin = UTType(filenameExtension: "bin") { panel.allowedContentTypes = [bin] }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let url = panel.url { session.chooseModel(url) }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            session.chooseModel(url)
        }
    }

    private func applyCustomRetention() {
        guard let days = customDuration else { return }
        session.setRetention(days)
        customDays = ""
    }
}

#if HUSHMIND_LAB
private struct WeeklySettings: View {
    @ObservedObject var weekly: WeeklyCenter

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Weekly encouragement", isOn: Binding(get: { weekly.options.enabled }, set: {
                weekly.configure(WeeklyOptions(enabled: $0))
            }))
            .journalControl("settings.weekly")
            Text("With automatic memory on, Hushmind can send one private check-in near the end of the week, between 9 am and 9 pm while running. Open the notification to see progress you’ve confirmed.")
            if weekly.options.enabled {
                Toggle("Also include clear accomplishments I wrote or recorded", isOn: Binding(
                    get: { weekly.options.reports },
                    set: { weekly.configure(WeeklyOptions(enabled: true, reports: $0)) }
                ))
                Text("These can appear without review and stay unconfirmed. Hushmind skips weeks without eligible progress.")
            }
            if let message = weekly.notice { Text(message) }
        }
        .font(.callout).fixedSize(horizontal: false, vertical: true)
        .disabled(weekly.saving)
    }
}
#endif
