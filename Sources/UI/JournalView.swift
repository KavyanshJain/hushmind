import SwiftUI

enum JournalSearchField { case journal, memory }

#if HUSHMIND_LAB
/// Route both find shortcuts at the owning window. A retiring SwiftUI shortcut
/// must not move a Memory search into the ordinary journal.
private struct JournalFindCommands: NSViewRepresentable {
    var inMemory: Bool
    var focus: (JournalSearchField) -> Void

    final class Commands: NSView {
        var handler: JournalFindCommands?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard let handler, let window, window.isKeyWindow, window.attachedSheet == nil,
                  event.window === window, event.charactersIgnoringModifiers?.lowercased() == "f"
            else { return false }
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            if flags == .command {
                handler.focus(handler.inMemory ? .memory : .journal)
            } else if handler.inMemory && flags == [.command, .shift] {
                handler.focus(.journal)
            } else { return false }
            return true
        }
    }

    func makeNSView(context: Context) -> Commands { Commands() }
    func updateNSView(_ view: Commands, context: Context) { view.handler = self }
}
#endif

struct JournalView: View {
    let openRecorder: () -> Void

    @EnvironmentObject private var session: JournalSession
    @EnvironmentObject private var theme: JournalTheme
    @EnvironmentObject private var reviews: ReviewCenter
    @EnvironmentObject private var reminders: ReminderCenter
    @Environment(\.colorScheme) private var scheme
    @FocusState private var searchFocus: JournalSearchField?
    private var searchFocused: Bool { searchFocus == .journal }
    @State private var presentWriter = false
    @State private var page = JournalPage.journal
    @State private var presentedEntry: EntryPresentation?
    @State private var reschedule: JournalTask?
    @State private var timelinePosition = ScrollPosition(edge: .top)

    private var palette: JournalPalette { theme.palette(scheme) }
    private var isSearching: Bool { !session.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 225)
            readingPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.paper)
                .overlay(alignment: .leading) { Rectangle().fill(palette.rule).frame(width: 1) }
        }
        .background { JournalAtmosphere(palette: palette) }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .frame(minWidth: 720, minHeight: 470)
        #if HUSHMIND_LAB
        .background { WeeklyReflection(weekly: reminders.weekly) }
        #endif
        .sheet(isPresented: $presentWriter) { EntryEditor(entry: nil) }
        .sheet(item: $presentedEntry) { presentation in
            EntryEditor(entry: presentation.entry, evidence: presentation.evidence)
        }
        .sheet(item: $reschedule) { TaskRescheduleView(task: $0) }
        .onChange(of: page) { _, page in
            #if HUSHMIND_LAB
            if page == .memory && searchFocus == .journal { searchFocus = nil }
            #endif
        }
        .onChange(of: session.query) { _, _ in timelinePosition.scrollTo(edge: .top) }
        .task(id: reminders.requestedSource) {
            guard let id = reminders.requestedSource else { return }
            let source = reminders.requestedSourceQuote
            await showSource(id, evidence: source)
            if reminders.requestedSource == id {
                reminders.requestedSourceQuote = nil
                reminders.requestedSource = nil
            }
        }
        .task(id: reminders.requestedReschedule) {
            guard let id = reminders.requestedReschedule else { return }
            page = .tasks
            await reminders.refresh()
            reschedule = reminders.tasks.first { $0.id == id && !$0.isDone }
            if reminders.requestedReschedule == id { reminders.requestedReschedule = nil }
        }
    }

    @ViewBuilder private var readingPane: some View {
        switch page {
        case .journal:
            timeline
        case .tasks:
            JournalTasksView(onSource: { task in
                if let id = task.entryID { Task { await showSource(id, evidence: task.source) } }
            }, onReschedule: { reschedule = $0 })
        #if HUSHMIND_LAB
        case .memory:
            MemoryView(center: session.memory, searchFocus: $searchFocus, openSource: { id, quote in
                Task { await showSource(id, evidence: quote, requireCurrentText: true) }
            }, didExcludeSource: {
                session.moods.reload()
                session.refresh()
                Task { await session.reminders.refresh() }
            })
            .onChange(of: reviews.moodletsRevision) { session.memory.invalidate() }
        #endif
        case .feelings:
            MoodDashboard { id, quote in
                Task { await showSource(id, evidence: quote) }
            }
            .environmentObject(session.moods)
            .onAppear { session.moods.appear() }
            .onDisappear { session.moods.disappear() }
            .onChange(of: reviews.moodletsRevision) { session.moods.reload() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in session.moods.refreshCalendar() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in session.moods.refreshCalendar() }
            .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
                session.moods.refreshCalendar()
            }
        }
    }

    private func showSource(_ id: UUID, evidence: String?, requireCurrentText: Bool = false) async {
        guard let entry = await session.entry(id: id), !Task.isCancelled else { return }
        if requireCurrentText, let evidence, !entry.text.utf8.elementsEqual(evidence.utf8) { return }
        presentedEntry = EntryPresentation(entry: entry, evidence: evidence)
    }

    // Stable app identity and capture controls stay alongside the changing reading surface.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                JournalMark(color: palette.accent)
                    .frame(width: 33, height: 33)
                    .background(palette.paper.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    #if HUSHMIND_LAB
                    Text(LabIdentity.displayName)
                        .font(.system(size: 21, design: .serif))
                        .tracking(-0.55)
                        .accessibilityAddTraits(.isHeader)
                    Text("Experimental journal")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.muted)
                    #else
                    Text("Hushmind")
                        .font(.system(size: 25, design: .serif))
                        .tracking(-0.9)
                        .accessibilityAddTraits(.isHeader)
                    #endif
                }
            }
            .padding(.bottom, 30)

            searchField
                .padding(.bottom, 15)

            VStack(spacing: 3) {
                sidebarButton(.journal, title: "Journal", symbol: "book.closed")
                sidebarButton(.tasks, title: "Tasks", symbol: "checkmark.circle")
                sidebarButton(.feelings, title: "Moodlets", symbol: "heart.text.clipboard")
                #if HUSHMIND_QA
                if ["memory","memoryReopen"].contains(ProcessInfo.processInfo.environment["HUSHMIND_QA_PHASE"]) {
                    sidebarButton(.memory, title: "Memory", symbol: "text.book.closed")
                }
                #endif
            }

            Spacer(minLength: 20)
            GlassEffectContainer(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    Button(action: openRecorder) {
                        Label("Quick Capture", systemImage: "waveform")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true, height: 34))
                    .controlSize(.large)
                    #if HUSHMIND_LAB
                    .help("Open the Lab recorder")
                    #else
                    .help("Open the floating recorder. Control–Option–Space from any app.")
                    #endif
                    .journalControl("journal.quickCapture")

                    Button {
                        presentWriter = true
                    } label: {
                        Label("Write Entry", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .font(.system(size: 13, weight: .medium))
                    }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 34))
                    .controlSize(.large)
                    .keyboardShortcut("n")
                    .journalControl("journal.writeEntry")
                }
            }
            #if !HUSHMIND_LAB
            Text("⌃⌥Space for Quick Capture")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.muted)
                .padding(.leading, 5)
                .padding(.top, 10)
                .accessibilityLabel("Control, Option, Space for Quick Capture")
            #endif

            Rectangle()
                .fill(palette.rule)
                .frame(height: 1)
                .padding(.vertical, 17)

            SettingsLink {
                Label("Settings", systemImage: "gearshape")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(palette.muted)
            .journalControl("journal.settings")
        }
        .padding(.horizontal, 19)
        .padding(.top, 25)
        .padding(.bottom, 22)
    }

    private func sidebarButton(_ destination: JournalPage, title: String, symbol: String) -> some View {
        Button {
            page = destination
        } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: page == destination ? .semibold : .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .contentShape(Rectangle())
        }
        .buttonStyle(JournalRowStyle(palette: palette))
        .foregroundStyle(page == destination ? palette.accent : palette.ink)
        .background(page == destination ? palette.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 9))
        .accessibilityAddTraits(page == destination ? .isSelected : [])
        .journalControl("journal.page.\(destination)")
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
            TextField("Search entries", text: $session.query)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($searchFocus, equals: .journal)
                .accessibilityLabel("Search entries")
                .accessibilityIdentifier("journal.search")
                .onExitCommand { session.query = "" }
                .onChange(of: session.query) { _, _ in page = .journal }
            if !session.query.isEmpty {
                Button {
                    session.query = ""
                    searchFocus = .journal
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(palette.muted)
                .accessibilityLabel("Clear search")
            } else {
                Text(journalSearchShortcut.contains(.shift) ? "⇧⌘F" : "⌘F")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 33)
        .background(palette.paper, in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(searchFocused ? palette.accent : palette.rule, lineWidth: searchFocused ? 2 : 1)
                .allowsHitTesting(false)
        }
        .background {
            #if HUSHMIND_LAB
            JournalFindCommands(inMemory: page == .memory) { destination in
                #if HUSHMIND_QA
                MemoryAcceptance.searchCommandReceived = destination == .memory
                #endif
                if destination == .journal { page = .journal }
                searchFocus = destination
            }
            .accessibilityHidden(true)
            #else
            Button("Focus Search") { page = .journal; searchFocus = .journal }
                .keyboardShortcut("f")
                .opacity(0)
                .accessibilityHidden(true)
            #endif
        }
    }

    private var journalSearchShortcut: EventModifiers {
        #if HUSHMIND_LAB
        if page == .memory { return [.command, .shift] }
        #endif
        return .command
    }

    private var timeline: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                masthead
                if session.entries.isEmpty {
                    emptyState
                } else {
                    timelineRows
                }
            }
            .frame(maxWidth: 780)
            .padding(.horizontal, 39)
            .padding(.top, 33)
            .padding(.bottom, 30)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($timelinePosition)
        .accessibilityIdentifier("journal.timeline")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let message = session.message, !message.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle").accessibilityHidden(true)
                    Text(message)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 17)
                .padding(.vertical, 9)
                .background(palette.raised)
                .overlay(alignment: .top) { Rectangle().fill(palette.rule).frame(height: 1) }
                .accessibilityIdentifier("journal.feedback")
            }
        }
    }

    private var masthead: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isSearching ? "Search" : Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .tracking(0.9)
                .foregroundStyle(palette.accent)
                .textCase(.uppercase)
            Text(isSearching ? "Search results" : "Journal")
                .font(.system(size: 60, weight: .regular, design: .serif))
                .tracking(-3.2)
                .accessibilityAddTraits(.isHeader)
            Rectangle().fill(palette.rule).frame(height: 1).padding(.top, 14)
        }
        .padding(.bottom, 7)
    }

    private var timelineRows: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(timelineDays) { day in
                HStack(alignment: .top, spacing: 20) {
                    dateColumn(day.date)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(day.entries) { entry in
                            timelineRow(entry)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.vertical, 9)
                Rectangle().fill(palette.rule).frame(height: 1)
            }

            if session.canLoadMore {
                Button("Load Earlier Entries", systemImage: "arrow.down") { session.loadMore() }
                    .buttonStyle(.glass)
                    .controlSize(.regular)
                    .padding(.top, 18)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func timelineRow(_ entry: JournalEntry) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Button {
                presentedEntry = EntryPresentation(entry: entry)
            } label: {
                TimelineEntryRow(entry: entry, palette: palette)
            }
            .buttonStyle(JournalRowStyle(palette: palette))
            .accessibilityHint("Open entry")
            .journalControl("journal.entry.\(entry.id)")

        }
    }

    private func dateColumn(_ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(date.formatted(.dateTime.day()))
                .font(.system(size: 38, weight: .regular, design: .serif))
                .tracking(-1.6)
                .foregroundStyle(palette.ink)
            Text(date.formatted(.dateTime.month(.abbreviated).year()))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .tracking(0.45)
                .textCase(.uppercase)
                .foregroundStyle(palette.muted)
        }
        .frame(width: 74, alignment: .leading)
        .padding(.top, 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(.isHeader)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(isSearching ? "No matching entries" : "Your first entry")
                .font(.system(size: 28, design: .serif))
                .accessibilityAddTraits(.isHeader)
            Text(isSearching ? "Try a different word or clear your search." : "Record what’s on your mind or write a few lines.")
                .font(.system(size: 14))
                .foregroundStyle(palette.muted)
            Button(isSearching ? "Clear Search" : "Write Entry", systemImage: isSearching ? "xmark" : "square.and.pencil") {
                if isSearching {
                    session.query = ""
                    searchFocus = .journal
                } else {
                    presentWriter = true
                }
            }
            .buttonStyle(.glass)
            .padding(.top, 5)
        }
        .padding(.vertical, 28)
    }

    private var timelineDays: [JournalDay] {
        let calendar = Calendar.autoupdatingCurrent
        var days: [JournalDay] = []
        for entry in session.entries {
            let date = calendar.startOfDay(for: entry.created)
            if days.last?.date == date {
                days[days.count - 1].entries.append(entry)
            } else {
                days.append(JournalDay(date: date, entries: [entry]))
            }
        }
        return days
    }
}

private enum JournalPage {
    case journal, tasks, feelings
    #if HUSHMIND_LAB
    case memory
    #endif
}

private struct EntryPresentation: Identifiable {
    let entry: JournalEntry
    var evidence: String?
    var id: UUID { entry.id }
}

private struct JournalDay: Identifiable {
    let date: Date
    var entries: [JournalEntry]
    var id: Date { date }
}

private struct TimelineEntryRow: View {
    let entry: JournalEntry
    let palette: JournalPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: entry.kind == "voice" ? "waveform" : "square.and.pencil")
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text(entry.created.formatted(date: .omitted, time: .shortened))
                    .monospacedDigit()
                Text(entry.kind == "voice" ? "Voice" : "Written")
                Spacer()
                if let status = voiceStatus(entry) {
                    Text(status)
                        .foregroundStyle(entry.status == "failed" ? palette.record : palette.accent)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.muted)
            Text(entryPreview(entry))
                .font(.system(size: 18, design: .serif))
                .lineSpacing(3)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct JournalRowStyle: ButtonStyle {
    let palette: JournalPalette
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(palette.accent.opacity(configuration.isPressed ? 0.14 : hover ? 0.065 : 0),
                        in: RoundedRectangle(cornerRadius: 10))
            .onHover { hover = $0 }
    }
}

private func voiceStatus(_ entry: JournalEntry) -> String? {
    guard entry.kind == "voice" else { return nil }
    switch entry.status {
    case "pending": return "Queued"
    case "processing": return "Transcribing"
    case "failed": return "Needs attention"
    default: return nil
    }
}

private func entryPreview(_ entry: JournalEntry) -> String {
    if !entry.reading.isEmpty { return String(entry.reading.prefix(600)) }
    switch entry.status {
    case "pending": return "Saved voice note. Transcript queued."
    case "processing": return "Your transcript is on its way."
    case "failed": return entry.hasAudio ? "Transcription failed. Open to retry." : "Transcription failed."
    default: return "Voice note saved without a transcript."
    }
}

private struct EntryEditor: View {
    let entry: JournalEntry?
    let evidence: String?

    @EnvironmentObject private var session: JournalSession
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var draft: String
    @State private var newID = UUID()
    #if HUSHMIND_LAB
    @State private var capture: MemoryCapture?
    #endif
    @State private var showingOriginal = false
    @State private var showingArchive = false
    @State private var deleting = false
    @State private var saving = false
    @State private var excluding = false
    @State private var error: String?

    init(entry: JournalEntry?, evidence: String? = nil) {
        self.entry = entry
        self.evidence = evidence
        _draft = State(initialValue: entry?.reading ?? "")
    }

    private var palette: JournalPalette { theme.palette(scheme) }
    private var current: JournalEntry? { session.entries.first { $0.id == entry?.id } ?? entry }
    private var isVoice: Bool { current?.kind == "voice" }
    private var canSave: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft != current?.reading && !showingOriginal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(current?.created.formatted(.dateTime.weekday(.wide).month(.wide).day().year()) ?? "New entry")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.accent)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let current {
                    entryMenu(current)
                }
            }

            Text(current == nil ? "Write a thought" : isVoice ? "Voice note" : "Written entry")
                .font(.system(size: 37, design: .serif))
                .tracking(-1.1)
                .accessibilityAddTraits(.isHeader)
            if showingOriginal {
                HStack {
                    Button("Back to reading") { showingOriginal = false }
                    if let current, current.original != current.reading, draft == current.reading {
                        Button("Use original in editor") {
                            draft = current.original
                            showingOriginal = false
                            editing = true
                        }
                        .disabled(saving)
                    }
                }
            } else if let current, current.excluded {
                Label("Private · excluded from analysis", systemImage: "lock")
                    .font(.callout).foregroundStyle(palette.muted)
            }
            if let evidence, !evidence.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Source excerpt")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accent)
                    ViewThatFits(in: .vertical) {
                        SourceQuote(text: evidence, palette: palette)
                        ScrollView { SourceQuote(text: evidence, palette: palette) }
                    }
                    .frame(maxHeight: 66, alignment: .topLeading)
                }
                .journalControl("entry.evidence")
            }
            if let current, current.text.isEmpty, isVoice {
                voiceNotice(current)
            }
            if showingOriginal, let current {
                ScrollView {
                    Text(current.original)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(minHeight: 160)
                .font(.system(size: 17, design: .serif))
                .background(palette.raised, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityLabel("Original text")
                .accessibilityIdentifier("entry.source")
            } else {
                draftEditor
            }

            #if HUSHMIND_LAB
            if current != nil && canSave {
                Text("Editing this entry removes memories linked to its current text.")
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
            #endif
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.record)
            }
            HStack {
                if let current, isVoice {
                    if current.hasAudio {
                        let playing = session.playingID == current.id
                        Button(playing ? "Stop" : "Play Recording", systemImage: playing ? "stop.fill" : "play.fill") {
                            session.togglePlayback(current)
                        }
                        .buttonStyle(.glass)
                        .accessibilityIdentifier("entry.playback")
                    } else {
                        Label("No recording on this Mac", systemImage: "waveform.slash")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.muted)
                    }
                }
                Spacer()
                Button(current == nil || canSave ? "Cancel" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if !showingOriginal {
                    Button(saveLabel, action: save)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!canSave || saving)
                        .journalControl("entry.save")
                }
            }
        }
        .padding(25)
        .frame(width: 580)
        .foregroundStyle(palette.ink)
        .background(palette.paper)
        .tint(palette.accent)
        .preferredColorScheme(theme.colorScheme)
        .onAppear { editing = current == nil }
        #if HUSHMIND_LAB
        .task(id: newID) {
            if let current {
                let initial = await session.beginCapture(current.id)
                if draft == current.reading && !Task.isCancelled { capture = initial }
            } else if draft.isEmpty {
                let initial = await session.beginCapture(newID)
                if draft.isEmpty && !Task.isCancelled { capture = initial }
            }
        }
        #endif
        .onDisappear { session.stopPlayback() }
        #if HUSHMIND_LAB
        .confirmationDialog("Exclude this entry from analysis?", isPresented: $excluding) {
            Button("Exclude Entry", role: .destructive) {
                if let current { changePrivacy(current, excluded: true) }
            }
        } message: {
            Text("This removes linked memories, automatic reading, inferred Moodlets and untouched automatic tasks and alerts. Your original, edits and search stay available.")
        }
        #endif
        .onChange(of: current?.reading) { oldValue, newValue in
            if draft == (oldValue ?? "") { draft = newValue ?? "" }
        }
        .sheet(isPresented: $showingArchive) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Previously saved organisation").font(.headline)
                ScrollView {
                    Text(current?.priorOrganization ?? "").textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button("Done") { showingArchive = false }.keyboardShortcut(.cancelAction)
            }
            .padding(24).frame(width: 500, height: 360)
            .background(palette.paper).foregroundStyle(palette.ink)
        }
        .confirmationDialog("Delete this entry?", isPresented: $deleting) {
            Button("Delete Entry", role: .destructive) {
                if let current { session.delete(current) }
                dismiss()
            }
        } message: {
            #if HUSHMIND_LAB
            Text("This permanently deletes the entry, its recording and any linked personal memories.")
            #else
            Text("This permanently deletes the entry and its recording.")
            #endif
        }
    }

    private var draftEditor: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 11).fill(palette.raised)
            if draft.isEmpty {
                Text(current == nil ? "What’s on your mind?" : "Write or edit the text here.")
                    .foregroundStyle(palette.muted)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            TextEditor(text: $draft)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .padding(8)
                .focused($editing)
                .disabled(saving)
                .accessibilityLabel("Entry text")
                .accessibilityIdentifier("entry.editor")
        }
        .font(.system(size: 17, design: .serif))
        .frame(height: 180)
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(editing ? palette.accent : palette.rule)
            .allowsHitTesting(false))
    }

    private func entryMenu(_ current: JournalEntry) -> some View {
        Menu("Entry Actions", systemImage: "ellipsis.circle") {
            if !current.original.isEmpty {
                Button(isVoice ? "Original Transcript" : "Original Wording", systemImage: "doc.text") {
                    showingOriginal = true
                }
            }
            if current.priorOrganization != nil {
                Button("Previously Saved Organisation", systemImage: "archivebox") { showingArchive = true }
            }
            #if HUSHMIND_LAB
            Button(current.excluded ? "Allow Local Analysis" : "Exclude from Analysis…", systemImage: "lock") {
                if current.excluded { changePrivacy(current, excluded: false) } else { excluding = true }
            }
            .disabled(draft != current.reading || saving)
            Divider()
            #endif
            Button("Delete Entry…", systemImage: "trash", role: .destructive) { deleting = true }
        }
        .menuStyle(.borderlessButton)
        .labelStyle(.iconOnly)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Entry Actions")
        .journalControl("entry.actions")
    }

    #if HUSHMIND_LAB
    private func changePrivacy(_ entry: JournalEntry, excluded: Bool) {
        Task {
            if await session.setExcluded(entry, excluded: excluded) { dismiss() }
            else { error = "Couldn’t change privacy. Try again." }
        }
    }
    #endif

    private func voiceNotice(_ current: JournalEntry) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(entryPreview(current))
                .font(.system(size: 13))
                .foregroundStyle(current.status == "failed" ? palette.record : palette.muted)
            if current.hasAudio && ["failed", "none"].contains(current.status) {
                HStack {
                    Button(current.status == "failed" ? "Retry Transcription" : "Transcribe",
                           systemImage: "waveform") { session.retry(current) }
                        .buttonStyle(.glass)
                    if session.modelURL == nil {
                        SettingsLink { Text("Set Up Speech Model") }
                            .buttonStyle(.link)
                    }
                }
            }
        }
    }

    private var saveLabel: String {
        if saving { return "Saving…" }
        return current == nil ? "Save Entry" : "Save Changes"
    }

    private func save() {
        guard canSave, !saving else { return }
        saving = true
        error = nil
        let text = draft
        let entry = current
        Task {
            let saved: Bool
            if let entry {
                #if HUSHMIND_LAB
                saved = await session.update(entry, text: text, capture: capture)
                #else
                saved = await session.update(entry, text: text)
                #endif
            } else {
                #if HUSHMIND_LAB
                saved = await session.saveText(text, id: newID, capture: capture)
                #else
                saved = await session.saveText(text, id: newID)
                #endif
            }
            saving = false
            if saved {
                dismiss()
            } else {
                error = session.message ?? "Your changes couldn’t be saved. Try again."
            }
        }
    }
}

#if HUSHMIND_LAB
private struct WeeklyReflection: View {
    @ObservedObject var weekly: WeeklyCenter

    var body: some View {
        Color.clear.alert("This week", isPresented: Binding(
            get: { weekly.reflection != nil },
            set: { if !$0 { weekly.reflection = nil } }
        )) {
            Button("Done") { weekly.reflection = nil }
        } message: {
            Text(verbatim: weekly.reflection ?? "")
        }
    }
}
#endif
