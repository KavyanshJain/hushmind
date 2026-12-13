import SwiftUI

struct EntryReviewView: View {
    let entry: JournalEntry

    @EnvironmentObject private var reviews: ReviewCenter
    @EnvironmentObject private var reminders: ReminderCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false
    @State private var edit: ReviewEdit?
    @State private var reminder: ReminderDraft?

    private var palette: JournalPalette { theme.palette(scheme) }
    private var review: EntryReview? { reviews.review.flatMap { $0.entryID == entry.id ? $0 : nil } }
    private var input: String {
        guard let review, review.generated != nil else { return entry.text }
        return review.input
    }
    private var hasText: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var sourceLabel: String {
        if input != entry.text { return "Text used for this review" }
        if !entry.original.isEmpty, entry.text != entry.original { return "Edited entry" }
        return entry.kind == "voice" ? "Original transcript" : "Original text"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 27)
                .padding(.vertical, 21)
            Rectangle().fill(palette.rule).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 21) {
                    if let notice = reviews.notice, !notice.isEmpty {
                        Label(notice, systemImage: "info.circle")
                            .font(.callout)
                            .accessibilityIdentifier("review.notice")
                    }
                    if loaded {
                        controls
                        if let review, !review.excluded, let generated = review.generated {
                            Group {
                                organization(review, generated: generated)
                                if !review.feelings.isEmpty { feelings(review.feelings) }
                                if !generated.reminders.isEmpty { reminderSuggestions(generated) }
                            }
                            .disabled(reviews.busy)
                        }
                        if hasText { source }
                    } else {
                        ProgressView("Opening review…")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .accessibilityIdentifier("review.content")
            Rectangle().fill(palette.rule).frame(height: 1)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette))
                    .keyboardShortcut(.cancelAction)
                    .journalControl("review.close")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .frame(width: 630, height: 500)
        .foregroundStyle(palette.ink)
        .background(palette.paper)
        .tint(palette.accent)
        .preferredColorScheme(theme.colorScheme)
        .task(id: entry.id) {
            await reviews.open(entry)
            loaded = true
        }
        .sheet(item: $edit) { ReviewEditView(edit: $0) }
        .sheet(item: $reminder) { draft in
            ReminderEditView(draft: draft) { title, due in
                await reminders.confirm(entryID: entry.id, source: draft.quote, title: title, due: due)
            }
        }
        .accessibilityIdentifier("review.sheet")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.created.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.accent)
            Text("Review entry")
                .font(.system(size: 38, design: .serif))
                .tracking(-1.3)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                if review?.excluded == true {
                    Text("Excluded from organisation")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                    Text("Your entry stays in the journal. Include it to see its review and confirmed Moodlets again.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                } else if !hasText {
                    Text("Add text or transcribe the recording to review this entry.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                } else if review?.generated == nil {
                    Text("Find themes, feelings and possible reminders in this entry.")
                        .font(.callout)
                    Text("Review happens on this Mac when you choose to organise an entry.")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                    HStack(spacing: 9) {
                        Button("Organise Entry", systemImage: "sparkle") {
                            Task { await reviews.generate(entry) }
                        }
                        .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                        .disabled(reviews.busy || review == nil)
                        .journalControl("review.generate")
                        if reviews.busy { ProgressView().controlSize(.small).accessibilityLabel("Organising entry") }
                    }
                    .padding(.top, 3)
                } else if input != entry.text || review?.generated?.rulesVersion != GeneratedReview.currentVersion {
                    Text(input != entry.text ? "This review uses an earlier version of the entry." : "Updated reminder detection is available.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                    Button("Review Current Text", systemImage: "arrow.clockwise") {
                        Task { await reviews.generate(entry) }
                    }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette))
                    .disabled(reviews.busy)
                    .accessibilityIdentifier("review.update")
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 6) {
                Button(review?.excluded == true ? "Include Entry" : "Exclude Entry") {
                    let exclude = review?.excluded != true
                    Task { await reviews.setExcluded(exclude, entry: entry) }
                }
                .buttonStyle(JournalGlassButtonStyle(palette: palette))
                .fixedSize()
                .disabled(reviews.busy || review == nil)
                .help("Excluding hides this review and its confirmed Moodlets. Your original entry and confirmed tasks are kept.")
                .journalControl("review.exclusion")
                #if HUSHMIND_LAB
                if review?.excluded == false {
                    Text("Excluding permanently removes linked memories.")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 154, alignment: .trailing)
                }
                #endif
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 21, design: .serif))
            .foregroundStyle(palette.accent)
            .accessibilityAddTraits(.isHeader)
    }

    private func organization(_ review: EntryReview, generated: GeneratedReview) -> some View {
        let grouped = Dictionary(grouping: generated.passages, by: \.kind)
        let categories = grouped.keys.sorted()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionHeader(review.organization == nil ? "Generated organisation" : "Your organisation", symbol: "text.alignleft")
                Spacer()
                Button("Edit Organisation", systemImage: "pencil") {
                    let generatedText = categories.map { category in
                        ([categoryTitle(category)] + grouped[category, default: []].map(\.quote)).joined(separator: "\n")
                    }.joined(separator: "\n\n")
                    edit = .organization(review.organization ?? generatedText)
                }
                .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 27))
                .journalControl("review.editOrganization")
            }
            if let text = review.organization {
                Text(text)
                    .font(.system(size: 16, design: .serif))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else if categories.isEmpty {
                Text("No passages were grouped in this entry.")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
            } else {
                ForEach(categories, id: \.self) { category in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(categoryTitle(category))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.muted)
                        ForEach(Array(grouped[category, default: []].enumerated()), id: \.offset) { _, passage in
                            SourceQuote(text: passage.quote, palette: palette)
                        }
                    }
                }
            }
        }
        .reviewSection(palette)
        .accessibilityIdentifier("review.organization")
    }

    private func categoryTitle(_ value: String) -> String {
        value.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private func feelings(_ feelings: [ReviewedFeeling]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Feeling suggestions", symbol: "heart.text.clipboard")
            ForEach(feelings) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.label).font(.system(size: 14, weight: .semibold))
                        Spacer()
                        if item.state == "confirmed" {
                            Label("Confirmed", systemImage: "checkmark.circle")
                                .foregroundStyle(palette.accent)
                                .font(.caption)
                        } else if item.state == "dismissed" {
                            Text("Dismissed").foregroundStyle(palette.muted).font(.caption)
                        }
                    }
                    SourceQuote(text: item.quote, palette: palette)
                    if item.state == "suggested" {
                        HStack(spacing: 7) {
                            Button("Accept") { updateFeeling(item, state: "confirmed") }
                                .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true, height: 26))
                                .journalControl("review.acceptFeeling")
                            Button("Rename…") { edit = .feeling(item) }
                                .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 26))
                                .journalControl("review.renameFeeling")
                            Button("Dismiss") { updateFeeling(item, state: "dismissed") }
                                .buttonStyle(.borderless)
                                .journalControl("review.dismissFeeling")
                        }
                    } else if item.state == "confirmed" {
                        HStack(spacing: 12) {
                            Button("Rename…") { edit = .feeling(item) }
                                .journalControl("review.renameFeeling")
                            Button("Dismiss") { updateFeeling(item, state: "dismissed") }
                                .journalControl("review.dismissFeeling")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .reviewSection(palette)
        .accessibilityIdentifier("review.feelings")
    }

    private func updateFeeling(_ item: ReviewedFeeling, state: String) {
        Task { await reviews.setFeeling(item, label: item.label, state: state) }
    }

    private func reminderSuggestions(_ generated: GeneratedReview) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Reminder suggestions", symbol: "bell")
            ForEach(Array(generated.reminders.enumerated()), id: \.offset) { _, proposal in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(proposal.title).font(.system(size: 14, weight: .semibold))
                        Spacer()
                        if reminders.tasks.contains(where: { $0.entryID == entry.id && $0.source == proposal.quote }) {
                            Label("Added to Tasks", systemImage: "checkmark.circle")
                                .foregroundStyle(palette.accent)
                                .font(.caption)
                        } else {
                            Button("Set Reminder…") {
                                reminder = ReminderDraft(title: proposal.title, quote: proposal.quote,
                                                         proposedDate: proposal.proposedDate)
                            }
                            .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 27))
                            .journalControl("review.setReminder")
                        }
                    }
                    SourceQuote(text: proposal.quote, palette: palette)
                }
            }
        }
        .reviewSection(palette)
        .accessibilityIdentifier("review.reminders")
    }

    private var source: some View {
        DisclosureGroup(sourceLabel) {
            Text(input)
                .font(.system(size: 16, design: .serif))
                .textSelection(.enabled)
                .padding(.top, 7)
        }
        .accessibilityIdentifier("review.source")
    }
}

struct SourceQuote: View {
    let text: String
    let palette: JournalPalette

    var body: some View {
        Text(text)
            .font(.system(size: 15, design: .serif))
            .foregroundStyle(palette.ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 10)
            .overlay(alignment: .leading) { Rectangle().fill(palette.rule).frame(width: 2) }
    }
}

private extension View {
    func reviewSection(_ palette: JournalPalette) -> some View {
        self.padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.rule).allowsHitTesting(false))
    }
}

private enum ReviewEdit: Identifiable {
    case organization(String)
    case feeling(ReviewedFeeling)

    var id: String {
        switch self {
        case .organization: "organization"
        case let .feeling(item): item.id
        }
    }

    var title: String {
        switch self {
        case .organization: "Edit organisation"
        case .feeling: "Rename feeling"
        }
    }
}

private struct ReviewEditView: View {
    let edit: ReviewEdit

    @EnvironmentObject private var reviews: ReviewCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var draft: String
    @State private var saving = false

    init(edit: ReviewEdit) {
        self.edit = edit
        switch edit {
        case let .organization(text): _draft = State(initialValue: text)
        case let .feeling(item): _draft = State(initialValue: item.label)
        }
    }

    private var palette: JournalPalette { theme.palette(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(edit.title)
                .font(.system(size: 30, design: .serif))
                .accessibilityAddTraits(.isHeader)
            switch edit {
            case .organization:
                TextEditor(text: $draft)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 16, design: .serif))
                    .padding(8)
                    .frame(height: 170)
                    .background(palette.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityLabel("Organisation text")
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .focused($focused)
            case let .feeling(item):
                TextField("Feeling", text: $draft)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .focused($focused)
                SourceQuote(text: item.quote, palette: palette)
            }
            if let notice = reviews.notice {
                Label(notice, systemImage: "info.circle").font(.caption)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                    .journalControl("review.saveEdit")
            }
        }
        .padding(24)
        .frame(width: 445)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .onAppear { focused = true }
    }

    private func save() {
        saving = true
        Task {
            switch edit {
            case .organization: await reviews.saveOrganization(draft)
            case let .feeling(item): await reviews.setFeeling(item, label: draft, state: "confirmed")
            }
            saving = false
            if reviews.notice == nil { dismiss() }
        }
    }
}
