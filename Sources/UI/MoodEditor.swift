import SwiftUI

struct MoodEditor: View {
    @EnvironmentObject private var moods: MoodCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MoodRecord
    @State private var customLabel = ""
    @State private var linkedEntry: JournalEntry?
    @State private var pickingEntry = false
    @State private var confirmDelete = false
    @State private var saving = false
    @State private var error: String?

    private let editing: Bool
    private let suggestions = [
        "Calm", "Hopeful", "Relieved", "Joyful", "Grateful",
        "Proud", "Energized", "Tired", "Scattered", "Lonely",
        "Anxious", "Overwhelmed", "Frustrated", "Sad", "Angry",
    ]
    private var palette: JournalPalette { theme.palette(scheme) }
    private var newLabel: String { customLabel.trimmingCharacters(in: .whitespacesAndNewlines) }

    init(record: MoodRecord) {
        _draft = State(initialValue: record)
        editing = !record.labels.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(editing ? "Edit Mood" : draft.date < moods.request.today
                 ? "Log Mood for \(draft.date.formatted(date: .abbreviated, time: .omitted))" : "Log Mood")
                .font(.system(size: 29, design: .serif))
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    labelPicker
                    Divider().overlay(palette.rule)
                    detailFields
                    linkField
                }
                .padding(.vertical, 2)
            }
            .defaultScrollAnchor(.top)
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(palette.record)
                    .accessibilityIdentifier("moods.editorError")
            }
            actions
        }
        .padding(22)
        .frame(width: 537, height: 557)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .interactiveDismissDisabled(saving)
        .sheet(isPresented: $pickingEntry) {
            MoodEntryPicker(excluding: draft.entryID) { entry in
                draft.entryID = entry.id
                linkedEntry = entry
            }
        }
        .task(id: draft.entryID) {
            guard let id = draft.entryID else { linkedEntry = nil; return }
            let entry = await moods.entry(id: id)
            if !Task.isCancelled { linkedEntry = entry }
        }
        .confirmationDialog("Delete this mood log?", isPresented: $confirmDelete) {
            Button("Delete Mood", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The mood log will be removed from your calendar and insights.")
        }
    }

    private var labelPicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            MoodSectionLabel("Labels", color: palette.muted)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 5), count: 5),
                alignment: .leading, spacing: 6
            ) {
                ForEach(suggestions, id: \.self) { label in
                    labelButton(label)
                }
                ForEach(draft.labels.filter { label in !suggestions.contains(where: { matches($0, label) }) }, id: \.self) { label in
                    labelButton(label)
                }
            }
            HStack(spacing: 8) {
                TextField("Custom label", text: $customLabel)
                    .textFieldStyle(.roundedBorder)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Custom mood label")
                    .journalControl("moods.customLabel")
                    .onSubmit(addLabel)
                Button("Add Label", action: addLabel)
                    .disabled(newLabel.isEmpty)
                    .journalControl("moods.addLabel")
            }
        }
    }

    private func labelButton(_ label: String) -> some View {
        let selected = draft.labels.contains(where: { matches($0, label) })
        return Button {
            if let existing = draft.labels.firstIndex(where: { matches($0, label) }) {
                draft.labels.remove(at: existing)
            } else {
                draft.labels.append(label)
            }
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    MoodDots(labels: [label], palette: palette, diameter: 5)
                    Text(label).lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                Text(label).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 11, weight: selected ? .semibold : .regular))
            .frame(maxWidth: .infinity, minHeight: 27)
            .padding(.horizontal, 3)
        }
        .buttonStyle(MoodFlatButton(palette: palette, selected: selected, paper: false))
        .background(palette.raised, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityLabel(label)
        .accessibilityValue(selected ? "Selected" : "Unselected")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(label)
        .journalControl("moods.label.\(label)")
    }

    private var detailFields: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    MoodSectionLabel("Date & time", color: palette.muted)
                    DatePicker("Mood date and time", selection: $draft.date, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .journalControl("moods.date")
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    MoodSectionLabel("Intensity", color: palette.muted)
                    Picker("Intensity", selection: $draft.intensity) {
                        Text("None").tag(Optional<Int>.none)
                        ForEach(1...5, id: \.self) { level in
                            Text(level.formatted()).tag(Optional(level))
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Optional. 1 is low intensity and 5 is high intensity.")
                    .accessibilityLabel("Optional intensity")
                    .accessibilityHint("1 is low and 5 is high.")
                    .frame(width: 205)
                    .journalControl("moods.intensity")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                MoodSectionLabel("Note", color: palette.muted)
                TextField("Optional note", text: $draft.note, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(3...5)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Optional mood note")
                    .journalControl("moods.note")
            }
        }
    }

    private var linkField: some View {
        VStack(alignment: .leading, spacing: 6) {
            MoodSectionLabel("Journal entry", color: palette.muted)
            if let linkedEntry {
                HStack {
                    Text(moodEntryPreview(linkedEntry))
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                    Spacer()
                    Button("Remove Link") { draft.entryID = nil }
                        .buttonStyle(.link)
                        .journalControl("moods.removeLink")
                    Button("Change") { pickingEntry = true }
                        .buttonStyle(.link)
                        .journalControl("moods.chooseEntry")
                }
            } else {
                Button("Link an Entry…") { pickingEntry = true }
                    .journalControl("moods.chooseEntry")
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if editing {
                Button("Delete Mood…", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(palette.record)
                    .disabled(saving)
                    .journalControl("moods.delete")
            }
            Spacer(minLength: 16)
            if saving {
                ProgressView().controlSize(.small)
            }
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(saving)
            Button(editing ? "Save Changes" : "Save Mood", action: save)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Save mood (⌘Return)")
                .disabled(saving || (draft.labels.isEmpty && newLabel.isEmpty))
                .journalControl("moods.save")
        }
    }

    private func matches(_ a: String, _ b: String) -> Bool {
        a.caseInsensitiveCompare(b) == .orderedSame
    }

    private func addLabel() {
        guard !newLabel.isEmpty else { return }
        if !draft.labels.contains(where: { matches($0, newLabel) }) {
            draft.labels.append(suggestions.first(where: { matches($0, newLabel) }) ?? newLabel)
        }
        customLabel = ""
    }

    private func save() {
        guard !saving else { return }
        addLabel()
        guard !draft.labels.isEmpty else { return }
        guard draft.date <= Date.now else {
            error = "Choose the current time or an earlier one."
            return
        }
        let record = draft
        run(action: { await moods.save(record) }, failure: "The mood log couldn’t be saved. Check the linked entry and try again.")
    }

    private func delete() {
        let record = draft
        run(action: { await moods.delete(record) }, failure: "The mood log couldn’t be deleted. Try again.")
    }

    private func run(action: @escaping () async -> Bool, failure: String) {
        guard !saving else { return }
        saving = true
        error = nil
        Task {
            if await action() {
                dismiss()
            } else {
                error = failure
                saving = false
            }
        }
    }
}

private struct MoodEntryPicker: View {
    let excluding: UUID?
    let onSelect: (JournalEntry) -> Void

    @EnvironmentObject private var moods: MoodCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var entries: [JournalEntry] = []
    @State private var offset = 0
    @State private var hasMore = false
    @State private var loading = true
    @State private var paging: Task<Void, Never>?
    private var palette: JournalPalette { theme.palette(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Link a Journal Entry")
                .font(.system(size: 25, design: .serif))
                .accessibilityAddTraits(.isHeader)
            TextField("Search journal entries", text: $query)
                .textFieldStyle(.roundedBorder)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .focused($searchFocused)
                .journalControl("moods.entrySearch")
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(entries) { entry in
                        MoodEntryRow(entry: entry, palette: palette, showDate: true) {
                            onSelect(entry)
                            dismiss()
                        }
                        .journalControl("moods.selectEntry.\(entry.id.uuidString)")
                        Divider().overlay(palette.rule)
                    }
                    if entries.isEmpty && !loading {
                        Text("No matching entries.")
                            .foregroundStyle(palette.muted)
                    }
                    if loading {
                        ProgressView().controlSize(.small)
                    } else if hasMore {
                        Button("Show More") { paging = Task { await load(append: true) } }
                            .journalControl("moods.moreSearch")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(21)
        .frame(width: 472, height: 400)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .onAppear { searchFocused = true }
        .task(id: query) {
            paging?.cancel()
            entries = []
            offset = 0
            hasMore = false
            loading = true
            if !query.isEmpty {
                do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
            }
            await load(append: false)
        }
        .onDisappear { paging?.cancel() }
    }

    private func load(append: Bool) async {
        loading = true
        let requestedQuery = query
        let results = await moods.searchEntries(requestedQuery.trimmingCharacters(in: .whitespacesAndNewlines),
                                                 offset: offset)
        guard !Task.isCancelled, requestedQuery == query else { return }
        let available = results.filter { $0.id != excluding }
        if append {
            let known = Set(entries.map(\.id))
            entries.append(contentsOf: available.filter { !known.contains($0.id) })
        } else {
            entries = available
        }
        offset += results.count
        hasMore = results.count == 20
        loading = false
    }
}

struct JournalFeelingEditor: View {
    let record: MoodRecord
    let palette: JournalPalette
    @EnvironmentObject private var moods: MoodCenter
    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var failed = false
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(record.isInferred ? "Inferred from your journal" : "Your confirmed feeling")
                .font(.title2)
            ScrollView { SourceQuote(text: record.note, palette: palette) }.frame(maxHeight: 100)
            TextField("Feeling", text: $label)
            if failed { Text("Can’t save this feeling. Check for duplicates or reopen the entry.") }
            HStack {
                Button("Remove", role: .destructive) { revise(remove: true) }.journalControl("feeling.remove")
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { revise(remove: false) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .journalControl("feeling.save")
            }
        }
        .onAppear {
            label = record.labels.first ?? ""
            busy = false
            failed = false
        }
        .disabled(busy).padding(22).frame(width: 420)
        .background(palette.paper).foregroundStyle(palette.ink).tint(palette.accent)
    }

    private func revise(remove: Bool) {
        guard !busy else { return }
        busy = true
        Task {
            let saved = await moods.revise(record, label: remove ? record.labels.first ?? "" : label, remove: remove)
            busy = false
            if saved { dismiss() } else { failed = true }
        }
    }
}
