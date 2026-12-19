import SwiftUI

extension MoodRecord {
    var sourceDescription: String {
        switch provenance {
        case .manual: "Manual log"
        case .inferred: "Inferred from journal"
        case .selfReported: "Detected in your own words"
        case .confirmed: "Confirmed feeling"
        case .corrected: "Edited feeling"
        }
    }
}

enum MoodHistoryQuery: Equatable, Hashable {
    case all
    case period(DateInterval, String?)
    case entries(Date)
}

struct MoodHistory: View {
    let query: MoodHistoryQuery
    let showAll: () -> Void
    let onEdit: (MoodRecord) -> Void
    let onSource: (UUID, String?) -> Void

    @EnvironmentObject private var moods: MoodCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var records: [MoodRecord] = []
    @State private var entries: [JournalEntry] = []
    @State private var offset = 0
    @State private var hasMore = false
    @State private var loading = true
    private let pageSize = 20

    private var palette: JournalPalette { theme.palette(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title)
                .font(.system(size: 27, design: .serif))
                .accessibilityAddTraits(.isHeader)
            HStack {
                Text(subtitle).font(.callout).foregroundStyle(palette.muted)
                Spacer()
                if case .period = query {
                    Button("All History", action: showAll).journalControl("moods.allHistory")
                }
            }
            Divider().overlay(palette.rule)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(records) { record in
                        MoodObservationRow(record: record, palette: palette, showDay: true,
                                           anchorPrefix: "moods.history", onEdit: onEdit, onSource: onSource)
                        Divider().overlay(palette.rule)
                    }
                    ForEach(entries) { entry in
                        MoodEntryRow(entry: entry, palette: palette, showDate: true) { onSource(entry.id, nil) }
                        Divider().overlay(palette.rule)
                    }
                    if loading {
                        ProgressView().controlSize(.small)
                    } else if entries.isEmpty && records.isEmpty {
                        Text(query == .all ? "No mood history yet." : "No records match this filter.")
                            .foregroundStyle(palette.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(offset)
            HStack {
                if offset > 0 || hasMore {
                    Button("Previous") { move(-1) }
                        .disabled(loading || offset == 0)
                        .journalControl("moods.previousHistory")
                    Text("Page \(offset / pageSize + 1)").font(.callout)
                    Button("Next") { move(1) }
                        .disabled(loading || !hasMore)
                        .journalControl("moods.moreHistory")
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .journalControl("moods.closeHistory")
            }
        }
        .padding(22)
        .frame(width: 500, height: 440)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .task(id: "\(offset)-\(moods.contentRevision)") { await load() }
    }

    private func move(_ step: Int) {
        guard !loading else { return }
        loading = true
        records = []
        entries = []
        offset += step * pageSize
    }

    private var title: String {
        switch query {
        case .all: "Mood History"
        case .period(_, let label): label ?? "Mood History"
        case .entries: "Journal Entries"
        }
    }

    private var subtitle: String {
        switch query {
        case .all: "All dates · Newest first"
        case .period(let period, _): moodPeriodCaption(period, calendar: moods.request.calendar)
        case .entries(let date): date.formatted(date: .complete, time: .omitted)
        }
    }

    private func load() async {
        loading = true
        let count: Int
        switch query {
        case .all, .period:
            let period: DateInterval
            let label: String?
            if case .period(let interval, let filter) = query {
                period = interval
                label = filter
            } else {
                period = MoodRecord.allDates
                label = nil
            }
            let results = await moods.records(in: period, label: label, offset: offset, limit: pageSize + 1)
            guard !Task.isCancelled else { return }
            records = Array(results.prefix(pageSize))
            count = results.count
        case .entries(let date):
            let results = await moods.entries(on: date, offset: offset, limit: pageSize + 1)
            guard !Task.isCancelled else { return }
            entries = Array(results.prefix(pageSize))
            count = results.count
        }
        hasMore = count > pageSize
        loading = false
    }
}

struct MoodObservationRow: View {
    let record: MoodRecord
    let palette: JournalPalette
    let showDay: Bool
    var genericSourceAnchor = false
    var anchorPrefix = "moods"
    let onEdit: (MoodRecord) -> Void
    let onSource: (UUID, String?) -> Void

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                let date = record.date.formatted(date: showDay ? .abbreviated : .omitted, time: .shortened)
                Text(date)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.muted)
                Text("·").accessibilityHidden(true).foregroundStyle(palette.muted)
                Text(record.sourceDescription)
                    .font(.caption)
                    .foregroundStyle(palette.muted)
                Spacer(minLength: 0)
                if record.isManual || record.entryID != nil {
                    Button { onEdit(record) } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .frame(minWidth: 24, minHeight: 22)
                    }
                    .buttonStyle(MoodFlatButton(palette: palette, selected: false))
                    .foregroundStyle(palette.accent)
                    .accessibilityLabel("Edit \(record.labels.joined(separator: ", ")) mood log, \(date)")
                    .help("Edit mood log")
                    .journalControl("\(anchorPrefix).edit.\(record.id.uuidString)")
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                MoodDots(labels: Array(record.labels.prefix(4)), palette: palette)
                Text(record.labels.joined(separator: ", "))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let intensity = record.intensity {
                Text("Intensity \(intensity) / 5")
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
            if !record.note.isEmpty {
                Text(expanded ? record.note : String(record.note.prefix(240)))
                    .font(.callout)
                    .foregroundStyle(palette.ink)
                    .lineLimit(expanded ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                if record.note.prefix(81).count > 80 || record.note.prefix(80).filter(\.isNewline).count > 1 {
                    Button(expanded ? "Show Less" : "Read More") { expanded.toggle() }
                        .font(.caption)
                        .buttonStyle(.link)
                }
            }
            if let id = record.entryID {
                Button {
                    onSource(id, record.isManual || record.note.isEmpty ? nil : record.note)
                } label: {
                    Label("Open Entry", systemImage: "arrow.up.right")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.link)
                .journalControl(genericSourceAnchor ? "moods.source" : "\(anchorPrefix).source.\(record.id.uuidString)")
            }
        }
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MoodEntryRow: View {
    let entry: JournalEntry
    let palette: JournalPalette
    let showDate: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: entry.kind == "voice" ? "waveform" : "text.alignleft")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(moodEntryPreview(entry))
                        .font(.callout)
                        .lineLimit(2)
                        .foregroundStyle(palette.ink)
                    Text(entry.created.formatted(date: showDate ? .abbreviated : .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MoodFlatButton(palette: palette, selected: false))
    }
}

func moodEntryPreview(_ entry: JournalEntry) -> String {
    if !entry.reading.isEmpty { return String(entry.reading.prefix(180)) }
    if entry.kind == "voice" { return "Voice entry" }
    return "Written entry"
}
