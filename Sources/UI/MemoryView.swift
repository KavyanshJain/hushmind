#if HUSHMIND_LAB
import SwiftUI

private extension PersonalMemory {
    var authorship: String {
        if lastEdit == .edit { return corrected ? "Updated after your correction" : "Updated by you" }
        if corrected { return "Corrected by you" }
        return confirmed ? "Confirmed by you" : "Suggested"
    }

    var periodLabel: String? {
        let today = Date()
        if let validUntil, validUntil <= today { return "Past period" }
        if let validFrom, validFrom > today { return "Future period" }
        return validFrom == nil && validUntil == nil ? nil : "Current period"
    }
}

#if HUSHMIND_QA
private struct FictionalWeeklySheet: View {
    let palette: JournalPalette
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        let weeks = FictionalWeek.examples
        let week = weeks[index]
        VStack(alignment: .leading, spacing: 16) {
            Text("Weekly preview").font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text("Fictional examples only. Your journal stays private and no notifications are sent.")
                .font(.callout).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            Divider()
            Text(week.name).font(.headline).accessibilityAddTraits(.isHeader)
            Group {
                if let message = week.message {
                    Text(verbatim: message).font(.system(.title2, design: .serif))
                        .journalControl("memory.weekly.message")
                } else {
                    Label("No message this week", systemImage: "moon")
                        .foregroundStyle(palette.muted).journalControl("memory.weekly.quiet")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            HStack {
                Button("Previous", systemImage: "chevron.left") { index -= 1 }
                    .disabled(index == 0).keyboardShortcut(.leftArrow, modifiers: [])
                Text("\(index + 1) of \(weeks.count)").monospacedDigit().foregroundStyle(palette.muted)
                Button("Next", systemImage: "chevron.right") { index += 1 }
                    .disabled(index == weeks.count - 1).keyboardShortcut(.rightArrow, modifiers: [])
                    .journalControl("memory.weekly.next")
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                    .journalControl("memory.weekly.done")
            }.buttonStyle(JournalGlassButtonStyle(palette: palette))
        }
        .padding(24).frame(width: 480).foregroundStyle(palette.ink).background(palette.paper)
    }
}

#endif

struct MemoryView: View {
    @ObservedObject var center: MemoryCenter
    @FocusState.Binding var searchFocus: JournalSearchField?
    private var searchFocused: Bool { searchFocus == .memory }
    let openSource: (UUID, String) -> Void
    let didExcludeSource: () -> Void

    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var selectedID: UUID?
    @State private var editor: MemoryDraft?
    @State private var showPrivacy = false
    @State private var showWeekly = false
    @State private var confirmation: MemoryConfirmation?

    private var palette: JournalPalette { theme.palette(scheme) }
    private var selected: PersonalMemory? { center.items.first { $0.id == selectedID } ?? center.items.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
                #if HUSHMIND_QA
                .background {
                    if reduceMotion && reduceTransparency {
                        Color.clear.journalControl("memory.reduced")
                    }
                }
                #endif
            if let notice = center.notice {
                Label(notice, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(palette.record)
            }
            HStack(spacing: 0) {
                results
                    .frame(minWidth: 155, idealWidth: 224, maxWidth: 240)
                    .background(palette.raised)
                Divider()
                details
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(palette.rule).allowsHitTesting(false) }
        }
        .padding(25)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { center.appear() }
        .onDisappear { center.disappear() }
        .onChange(of: center.query) { selectedID = nil }
        .transaction { if reduceMotion { $0.animation = nil; $0.disablesAnimations = true } }
        .sheet(item: $editor) { draft in
            MemoryEditor(center: center, draft: draft, palette: palette)
        }
        #if HUSHMIND_QA
        .sheet(isPresented: $showWeekly) { FictionalWeeklySheet(palette: palette) }
        #endif
        .sheet(isPresented: $showPrivacy) { MemoryPrivacy(center: center, palette: palette) }
        .sheet(item: $confirmation) { prompt in
            MemoryDecision(prompt: prompt, center: center, didExclude: didExcludeSource)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text("Memory")
                    .font(.system(size: 44, design: .serif))
                    .tracking(-1.5)
                    .accessibilityAddTraits(.isHeader)
                    .journalControl("memory.heading")
                Spacer()
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        #if HUSHMIND_QA
                        Button("Weekly preview", systemImage: "calendar") { showWeekly = true }
                            .labelStyle(.iconOnly)
                            .help("Weekly preview with fictional examples")
                            .buttonStyle(JournalGlassButtonStyle(palette: palette))
                            .journalControl("memory.weekly")
                        #endif
                        Button("Privacy", systemImage: "lock.shield") { showPrivacy = true }
                            .buttonStyle(JournalGlassButtonStyle(palette: palette))
                            .disabled(center.settings == nil)
                            .journalControl("memory.privacy")
                        Button("New Memory", systemImage: "plus") {
                            if let epoch = center.settings?.epoch { editor = MemoryDraft(epoch: epoch) }
                        }
                        .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                        .keyboardShortcut("m", modifiers: [.command, .shift])
                        .disabled(center.settings == nil || center.saving)
                        .journalControl("memory.new")
                    }
                }
            }
            Text("Save details you want to remember. Link journal entries for context.")
                .font(.callout)
                .foregroundStyle(palette.muted)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search memories", text: $center.query)
                    .textFieldStyle(.plain)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .focused($searchFocus, equals: .memory)
                    .accessibilityLabel("Search memories")
                    .onExitCommand { center.query = "" }
                    .journalControl("memory.search")
                if !center.query.isEmpty {
                    Button("Clear memory search", systemImage: "xmark.circle.fill") { center.query = ""; searchFocus = .memory }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            .font(.callout)
            .padding(9)
            .background(palette.paper, in: .rect(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(searchFocused ? palette.accent : palette.rule, lineWidth: searchFocused ? 2 : 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private var results: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(center.items) { item in
                    resultRow(item)
                }
                if center.canLoadMore {
                    Button("Load more") { center.reload(append: true) }
                        .buttonStyle(.link)
                        .disabled(center.loading)
                        .padding(9)
                }
            }
            .padding(8)
        }
        .accessibilityLabel("Memory results")
    }

    private func resultRow(_ item: PersonalMemory) -> some View {
        let current = selected?.id == item.id
        let highlight = reduceTransparency ? palette.paper : palette.accent.opacity(0.12)
        return Button {
            selectedID = item.id
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.text)
                    .font(.system(size: 13, weight: current ? .semibold : .regular))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(item.authorship)
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(JournalRowStyle(palette: palette))
        .background(current ? highlight : .clear, in: .rect(cornerRadius: 8))
        .accessibilityAddTraits(current ? .isSelected : [])
        .journalControl("memory.row.\(item.id)")
    }

    @ViewBuilder private var details: some View {
        if let item = selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label(item.authorship, systemImage: item.confirmed ? "checkmark.circle" : "questionmark.circle")
                            .journalControl(item.corrected ? "memory.corrected" : item.lastEdit == .edit ? "memory.updated" : "memory.status")
                            .id(item.authorship)
                        if let period = item.periodLabel { Text("· " + period) }
                    }
                    .font(.callout.weight(.medium))
                    .foregroundStyle(palette.accent)
                    Text(item.text)
                        .font(.system(size: 23, design: .serif))
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                        .journalControl("memory.detail")
                    actionBar(item)
                    if let event = item.event { Label(event, systemImage: "calendar") }
                    if let start = item.validFrom { Text("From \(start.formatted(date: .abbreviated, time: .omitted))") }
                    if let end = item.validUntil { Text("Ends before \(end.formatted(date: .abbreviated, time: .omitted))") }
                    Divider()
                    Text(item.sources.isEmpty ? "Source" : item.sources.count == 1 ? "Original journal entry" : "Original journal entries")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if item.sources.isEmpty {
                        Text("Saved directly. No entries are linked.")
                            .font(.callout)
                            .foregroundStyle(palette.muted)
                    }
                    if !item.sources.isEmpty && item.confirmed {
                        Text(item.corrected
                             ? "Your correction above takes precedence. The journal wording is here for reference."
                             : "Your saved wording above can differ from what you wrote in the journal.")
                            .font(.callout)
                            .foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(item.sources) { source in
                        sourceCard(source)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
            }
            .id(item.id)
        } else if center.loading {
            ProgressView("Loading memories…")
        } else if center.notice == nil {
            ContentUnavailableView(center.query.isEmpty ? "No memories yet" : "No matching memories",
                                   systemImage: "text.book.closed",
                                   description: Text(center.query.isEmpty ? "Use New Memory to save your first detail." : "Try a different search."))
        }
    }

    private func actionBar(_ item: PersonalMemory) -> some View {
        HStack {
            Button("Edit") { editor = MemoryDraft(item: item, edit: .edit) }
                .buttonStyle(JournalGlassButtonStyle(palette: palette))
                .journalControl("memory.edit")
            Button("Correct") { editor = MemoryDraft(item: item, edit: .correct) }
                .buttonStyle(JournalGlassButtonStyle(palette: palette))
                .help("Correct a misunderstanding")
                .journalControl("memory.correct")
            if !item.confirmed {
                Button("Confirm") { Task { await center.change(.revise(item, text: item.text, edit: .confirm)) } }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette))
                    .journalControl("memory.confirm")
            }
            Menu("Memory Actions", systemImage: "ellipsis.circle") {
                Button("Reject…", role: .destructive) { confirmation = .removal(item, .reject) }
                Button("Dismiss…") { confirmation = .removal(item, .dismiss) }
                Divider()
                Button("Forget this interpretation…", role: .destructive) { confirmation = .removal(item, .forget) }
                Button("Delete memory…", role: .destructive) { confirmation = .removal(item, .delete) }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .labelStyle(.iconOnly)
            .fixedSize()
            .accessibilityLabel("Memory Actions")
            .journalControl("memory.actions")
        }
        .disabled(center.saving)
    }

    private func sourceCard(_ source: MemorySource) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(source.created.formatted(date: .abbreviated, time: .omitted))
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.accent)
            Text(source.text)
                .font(.callout)
                .lineLimit(5)
                .textSelection(.enabled)
                .journalControl("memory.evidence.\(source.id)")
            VStack(alignment: .leading, spacing: 6) {
                Button("Open entry", systemImage: "book") { openSource(source.id, source.text) }
                    .buttonStyle(.link)
                    .journalControl("memory.source.\(source.id)")
                Button("Exclude from analysis…") {
                    confirmation = MemoryConfirmation(title: "Exclude this entry?",
                        message: "This removes memories linked to the entry and excludes the entry from analysis. You can still find it in Journal.",
                        button: "Exclude Entry", action: .exclude(source.id))
                }
                .buttonStyle(.link)
                .journalControl("memory.exclude.\(source.id)")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.raised, in: .rect(cornerRadius: 8))
    }
}

private struct MemoryConfirmation: Identifiable {
    var id: String { title }
    let title: String
    let message: String
    let button: String
    let action: MemoryAction

    static func removal(_ item: PersonalMemory, _ reason: MemoryRemoval) -> Self {
        let cutoff = " Earlier entries will stop producing automatic suggestions. This clears all unconfirmed progress and other pending suggestions, except those you explicitly keep. You can still choose evidence yourself."
        return switch reason {
        case .delete:
            Self(title: "Delete this memory?", message: "This removes the saved memory. Its journal entries stay in Journal." + cutoff,
                 button: "Delete Memory", action: .remove(item, reason: reason))
        case .forget:
            Self(title: "Forget this interpretation?", message: "Hushmind Lab removes this interpretation and blocks matching suggestions from linked entries." + cutoff,
                 button: "Forget Interpretation", action: .remove(item, reason: reason))
        case .reject:
            Self(title: "Reject this information?", message: "Hushmind Lab removes this memory and blocks matching suggestions from linked entries." + cutoff,
                 button: "Reject Information", action: .remove(item, reason: reason))
        case .dismiss:
            Self(title: "Dismiss this memory?", message: "This permanently removes the memory and blocks the same suggestion from its sources.",
                 button: "Dismiss Memory", action: .remove(item, reason: reason))
        }
    }
}

/// Unchecked by default. An exception refers to this exact passage and
/// decision only. The store revalidates everything in the same transaction.
private struct PendingReview: View {
    let item: PersonalMemory
    @ObservedObject var center: MemoryCenter
    @Binding var keep: Set<MemorySource>
    @State private var candidates: [MemorySource] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !candidates.isEmpty {
                DisclosureGroup("Review unrelated suggestions") {
                    Text("Keep only entries you have read and know are unrelated. Matching or restricted entries stay blocked.")
                        .font(.caption)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(candidates) { source in
                                Toggle(isOn: Binding(get: { keep.contains(source) }, set: { yes in
                                    if yes { keep.insert(source) } else { keep.remove(source) }
                                })) {
                                    Text(source.text).fixedSize(horizontal: false, vertical: true)
                                }
                                .journalControl("memory.keepPending")
                                #if HUSHMIND_QA
                                .background {
                                    if keep.contains(source) { Color.clear.journalControl("memory.keepChecked") }
                                }
                                #endif
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxHeight: 125)
                }
                .journalControl("memory.pendingOptions")
            }
        }
        .task(id: center.sourceRevision) {
            keep.removeAll()
            candidates = []
            candidates = await center.pendingReview(excluding: Set(item.sources.map(\.id)))
        }
    }
}

private struct MemoryDecision: View {
    let prompt: MemoryConfirmation
    @ObservedObject var center: MemoryCenter
    let didExclude: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var keep: Set<MemorySource> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(prompt.title).font(.title2).accessibilityAddTraits(.isHeader)
            Text(prompt.message).fixedSize(horizontal: false, vertical: true)
            if case let .remove(item, reason, _) = prompt.action, reason != .dismiss {
                PendingReview(item: item, center: center, keep: $keep)
            }
            if let error = center.notice { Text(error).font(.callout) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(prompt.button, role: .destructive) {
                    let action: MemoryAction
                    if case let .remove(item, reason, _) = prompt.action {
                        action = .remove(item, reason: reason, preserving: Array(keep))
                    } else { action = prompt.action }
                    Task {
                        if await center.change(action) {
                            if case .exclude = action { didExclude() }
                            dismiss()
                        }
                    }
                }
            }.disabled(center.saving)
        }.padding(24).frame(width: 480)
    }
}

private struct MemoryDraft: Identifiable {
    let id = UUID()
    let epoch: Int?
    let item: PersonalMemory?
    let edit: MemoryEdit

    init(epoch: Int) {
        self.epoch = epoch
        item = nil
        edit = .edit
    }

    init(item: PersonalMemory, edit: MemoryEdit) {
        epoch = nil
        self.item = item
        self.edit = edit
    }
}

private struct MemoryEditor: View {
    @ObservedObject var center: MemoryCenter
    let draft: MemoryDraft
    let palette: JournalPalette

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?
    @State private var text = ""
    @State private var event = ""
    @State private var sourceQuery = ""
    @State private var results: [MemorySource] = []
    @State private var selected: [MemorySource] = []
    @State private var keep: Set<MemorySource> = []
    @State private var choosing = false
    @State private var moreResults = false
    @State private var needsReselection = false
    @State private var readingSources = false
    @State private var error: String?
    @State private var hasStart = false
    @State private var hasEnd = false
    @State private var start = Date()
    @State private var end = Date()

    private enum Field { case memory, search }
    private struct SourceRequest: Equatable {
        let revision: Int
        let query: String
        let choosing: Bool
    }

    private var title: String {
        if draft.item == nil { return "New memory" }
        return draft.edit == .correct ? "Correct memory" : "Edit memory"
    }

    private var firstDay: Date { Calendar.current.startOfDay(for: start) }
    private var endDay: Date { Calendar.current.startOfDay(for: end) }
    private var validDates: Bool { !hasStart || !hasEnd || firstDay < endDay }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(choosing ? "Choose journal evidence" : title)
                .font(.system(size: 29, design: .serif))
                .accessibilityAddTraits(.isHeader)
            if choosing {
                evidencePicker
            } else {
                fields
            }
            if let notice = error ?? center.notice {
                Text(notice).font(.callout).foregroundStyle(palette.record)
            }
            HStack {
                Spacer()
                if choosing {
                    Button(selected.isEmpty ? "Continue Without Evidence" : "Use Selected") {
                        needsReselection = false
                        error = nil
                        choosing = false
                        focus = .memory
                    }
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .journalControl("memory.useSelected")
                } else {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .journalControl("memory.cancelEditor")
                    Button("Save Memory", action: save)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !validDates || center.saving || needsReselection)
                        .journalControl("memory.save")
                        #if HUSHMIND_QA
                        .background {
                            if !text.isEmpty && validDates && !center.saving && !needsReselection {
                                Color.clear.journalControl("memory.saveReady")
                            }
                        }
                        #endif
                }
            }
        }
        .padding(23)
        .frame(width: 525)
        .foregroundStyle(palette.ink)
        .background(palette.paper)
        .tint(palette.accent)
        .onAppear {
            text = draft.item?.text ?? ""
            event = draft.item?.event ?? ""
            if let from = draft.item?.validFrom { start = from; hasStart = true }
            if let until = draft.item?.validUntil { end = until; hasEnd = true }
            focus = .memory
        }
        .onChange(of: center.sourceRevision) {
            guard !selected.isEmpty else { return }
            selected.removeAll()
            needsReselection = true
            error = "Linked entries may have changed. Choose your evidence again before saving."
        }
        .task(id: SourceRequest(revision: center.sourceRevision, query: sourceQuery, choosing: choosing)) {
            guard choosing else { return }
            results = []
            await readSources(append: false)
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 13) {
            TextField("What would you like to remember?", text: $text, axis: .vertical)
                .lineLimit(4...6)
                .textFieldStyle(.roundedBorder)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .focused($focus, equals: .memory)
                .accessibilityLabel("Memory text")
                .journalControl("memory.text")
            if draft.item == nil {
                HStack {
                    Button("Choose Journal Evidence…", systemImage: "book") { choosing = true; focus = .search }
                        .buttonStyle(.glass)
                        .journalControl("memory.chooseEvidence")
                    Text("\(selected.count) linked").font(.caption).foregroundStyle(palette.muted)
                }
            }
            if draft.edit == .correct, let item = draft.item {
                Text("Your correction takes precedence. Earlier entries won’t produce automatic suggestions. This clears all unconfirmed progress and other pending suggestions, except those you explicitly keep.")
                    .font(.caption).foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                PendingReview(item: item, center: center, keep: $keep)
            }
            DisclosureGroup("Event and dates") {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Event or approximate date", text: $event)
                        .textFieldStyle(.roundedBorder)
                        .writingToolsBehavior(.disabled)
                        .autocorrectionDisabled()
                    Toggle("Set start date", isOn: $hasStart)
                    if hasStart { DatePicker("Start date", selection: $start, displayedComponents: .date) }
                    Toggle("Set end date", isOn: $hasEnd)
                    if hasEnd { DatePicker("Ends before", selection: $end, displayedComponents: .date) }
                    if !validDates {
                        Text("Choose an end date after the start date.")
                            .foregroundStyle(palette.record)
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private var evidencePicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Choose individual entries, including older ones. Linking them here does not enable automatic processing of your history.")
                .font(.callout).foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Search journal entries", text: $sourceQuery)
                .textFieldStyle(.roundedBorder)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .focused($focus, equals: .search)
                .journalControl("memory.evidenceSearch")
            Text("\(selected.count) selected · up to 5 entries")
                .font(.caption)
                .foregroundStyle(palette.muted)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(results) { source in
                        let checked = selected.contains(source)
                        Button {
                            if checked { selected.removeAll { $0.id == source.id } }
                            else if selected.count < 5 { selected.append(source) }
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: checked ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.created.formatted(date: .abbreviated, time: .omitted))
                                        .font(.caption).foregroundStyle(palette.muted)
                                    Text(source.text).lineLimit(3).multilineTextAlignment(.leading)
                                }
                            }
                            .padding(7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(JournalRowStyle(palette: palette))
                        .disabled(!checked && selected.count == 5)
                        .accessibilityAddTraits(checked ? .isSelected : [])
                        .journalControl("memory.pick.\(source.id)")
                        #if HUSHMIND_QA
                        .background {
                            if checked { Color.clear.journalControl("memory.picked.\(source.id)") }
                        }
                        #endif
                    }
                    if readingSources {
                        ProgressView("Finding sources…").controlSize(.small)
                    } else if results.isEmpty {
                        Text("No eligible entries match.").foregroundStyle(palette.muted)
                    } else if moreResults {
                        Button("Load more entries") { Task { await readSources(append: true) } }
                            .buttonStyle(.link)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .frame(height: 205)
            .background(palette.raised, in: .rect(cornerRadius: 8))
        }
        .onExitCommand { choosing = false; focus = .memory }
    }

    private func readSources(append: Bool) async {
        guard !append || !readingSources else { return }
        let query = sourceQuery, revision = center.sourceRevision
        readingSources = true
        if !needsReselection { error = nil }
        defer {
            if query == sourceQuery && revision == center.sourceRevision { readingSources = false }
        }
        do {
            let found = try await center.sources(matching: query, offset: append ? results.count : 0, limit: 21)
            guard !Task.isCancelled, choosing, query == sourceQuery, revision == center.sourceRevision else { return }
            moreResults = found.count > 20
            results = (append ? results : []) + found.prefix(20)
        } catch {
            if !Task.isCancelled { self.error = "Journal entries couldn’t be loaded." }
        }
    }

    private func save() {
        let action: MemoryAction
        let description = event.trimmingCharacters(in: .whitespacesAndNewlines)
        if let item = draft.item {
            let period = MemoryPeriod(event: description.isEmpty ? nil : description,
                                      start: hasStart ? (start == item.validFrom ? start : firstDay) : nil,
                                      end: hasEnd ? (end == item.validUntil ? end : endDay) : nil)
            action = .revise(item, text: text, edit: draft.edit, period: period, preserving: Array(keep))
        } else if let epoch = draft.epoch {
            action = .create(text: text, sources: selected, event: description.isEmpty ? nil : description,
                             validFrom: hasStart ? firstDay : nil, validUntil: hasEnd ? endDay : nil, epoch: epoch)
        } else { return }
        Task {
            if await center.change(action) { dismiss() }
        }
    }
}

private struct MemoryPrivacy: View {
    @ObservedObject var center: MemoryCenter
    let palette: JournalPalette

    @Environment(\.dismiss) private var dismiss
    @State private var blockedTerm = ""
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Memory privacy")
                .font(.system(size: 30, design: .serif))
                .accessibilityAddTraits(.isHeader)
                .journalControl("memory.privacyHeading")
            if confirmReset {
                Text("Reset all personal memory?")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("This permanently removes saved memories, links and check-in history, and turns off weekly encouragement. Journal entries, recordings, Moodlets, tasks, reminders and exclusions stay. Earlier entries stay private unless you choose them individually or allow history.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Cancel") { confirmReset = false }
                        .keyboardShortcut(.cancelAction)
                        .journalControl("memory.cancelReset")
                    Spacer()
                    Button("Reset Memory", role: .destructive) {
                        Task {
                            if await center.change(.reset) {
                                blockedTerm = ""
                                confirmReset = false
                            }
                        }
                    }
                    .journalControl("memory.confirmReset")
                }
                .disabled(center.saving)
            } else {
                if let settings = center.settings { form(settings) }
                HStack {
                    Button("Reset Personal Memory…", role: .destructive) { confirmReset = true }
                        .disabled(center.saving || center.settings == nil)
                        .journalControl("memory.reset")
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.cancelAction)
                        .journalControl("memory.privacyDone")
                }
            }
            if let notice = center.notice { Text(notice).foregroundStyle(palette.record).font(.callout) }
        }
        .padding(23)
        .frame(width: 530)
        .foregroundStyle(palette.ink)
        .background(palette.paper)
        .tint(palette.accent)

    }

    private func form(_ settings: MemorySettings) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Memory stays on this Mac. You can always save memories yourself.")
                .font(.callout)
                .foregroundStyle(palette.muted)
            Toggle("Allow automatic memory for new entries", isOn: Binding(get: { settings.enabled }, set: { enabled in
                Task { await center.change(.permissions(enabled: enabled, epoch: settings.epoch)) }
            }))
            .journalControl("memory.automatic")
            Text("When allowed, Hushmind saves possible activities and progress from new entries. These can be wrong. Tasks and Moodlets work independently.")
                .font(.caption)
                .foregroundStyle(palette.muted)
            Toggle("Pause automatic memory", isOn: Binding(get: { settings.paused }, set: { paused in
                Task { await center.change(.permissions(paused: paused, epoch: settings.epoch)) }
            }))
            .journalControl("memory.pause")
            Toggle("Allow processing of earlier entries", isOn: Binding(get: { settings.allowHistory }, set: { history in
                Task { await center.change(.permissions(allowHistory: history, epoch: settings.epoch)) }
            }))
            .journalControl("memory.history")
            Text("Turning this on authorises existing entries, including those saved during pauses or before a reset. Later entries saved while paused or off stay private until you turn history off and on again. This does not scan earlier entries for progress.")
                .font(.caption)
                .foregroundStyle(palette.muted)
            if !settings.allowHistory && settings.hasLegacyLinks {
                Text("Some earlier linked memories may be hidden until you allow history. Your saved changes are preserved.")
                .font(.caption)
                .foregroundStyle(palette.muted)
            }
            Divider()
            Text("People and topics to keep out of memory")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Use a name or phrase to hide matching memories and keep matching entries out of Memory. Use additional phrases for other spellings or wording.")
                .font(.callout)
                .foregroundStyle(palette.muted)
            HStack {
                TextField("Name or phrase", text: $blockedTerm)
                    .textFieldStyle(.roundedBorder)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .journalControl("memory.blockTerm")
                Button("Block", action: block)
                    .buttonStyle(.glass)
                    .disabled(blockedTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .journalControl("memory.block")
            }
            if !settings.blockedTerms.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(settings.blockedTerms, id: \.self) { term in
                            HStack {
                                Text(term)
                                Spacer()
                                Button("Unblock") { Task { await center.change(.unblock(term)) } }
                                    .accessibilityLabel("Unblock \(term)")
                            }
                        }
                    }
                }
                .frame(maxHeight: 80)
                .accessibilityLabel("Blocked names and phrases")
            }
        }
        .disabled(center.saving)
    }

    private func block() {
        let term = blockedTerm
        Task {
            if await center.change(.block(term)) { blockedTerm = "" }
        }
    }
}
#endif
