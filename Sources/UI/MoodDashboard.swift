import SwiftUI

struct MoodDashboard: View {
    let onSource: (UUID, String?) -> Void

    @EnvironmentObject private var moods: MoodCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @State private var showingInsights = false
    @State private var showingJournal = false
    @State private var presentation: Presentation?
    @State private var pendingSource: (UUID, String?)?

    private enum Presentation: Equatable {
        case editor(MoodRecord)
        case history(MoodHistoryQuery)
        case customRange
    }

    private var palette: JournalPalette { theme.palette(scheme) }
    private var snapshot: MoodSnapshot { moods.snapshot ?? MoodSnapshot() }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 680
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header.id("moods.top")
                        if let notice = moods.notice {
                            Label(notice, systemImage: "info.circle")
                                .font(.callout)
                                .foregroundStyle(palette.record)
                        }
                        if showingInsights {
                            MoodInsights(palette: palette) { presentation = .customRange } onHistory: { interval, label in
                                presentation = .history(.period(interval, label))
                            }
                        } else {
                            calendarAndDay(wide: wide)
                            recent
                        }
                    }
                    .padding(.horizontal, geometry.size.width >= 900 ? 38 : 24)
                    .padding(.top, geometry.size.width >= 900 ? 32 : 24)
                    .padding(.bottom, 44)
                    .frame(maxWidth: 1160, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: showingInsights) { _, _ in scroll.scrollTo("moods.top", anchor: .top) }
            }
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .sheet(isPresented: Binding(get: { presentation != nil }, set: { shown in
            if !shown { presentation = nil }
        }), onDismiss: openPendingSource) {
            if let presentation {
                switch presentation {
                case .editor(let record):
                    if record.isManual { MoodEditor(record: record).id(record.id) }
                    else { JournalFeelingEditor(record: record, palette: palette).id(record.id) }
                case .history(let query):
                    MoodHistory(query: query, showAll: { self.presentation = .history(.all) }, onEdit: edit, onSource: openSource)
                        .id(query)
                case .customRange:
                    MoodCustomRange()
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 10) {
                Text("Moodlets")
                    .font(.system(size: 43, design: .serif))
                    .tracking(-1.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { edit(newObservation()) } label: {
                    Label("Log Mood", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true, height: 36))
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .journalControl("moods.log")
            }
            HStack(spacing: 5) {
                viewButton("Calendar", symbol: "calendar", isInsights: false, identifier: "moods.calendar")
                viewButton("Insights", symbol: "chart.bar.xaxis", isInsights: true, identifier: "moods.charts")
                Spacer(minLength: 0)
                if !showingInsights {
                    historyButton("History", identifier: "moods.history") {
                        presentation = .history(.all)
                    }
                    .padding(.trailing, 5)
                    Button { moods.goToday() } label: {
                        Label("Today", systemImage: "scope")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 28))
                    .journalControl("moods.today")
                }
            }
            Divider().overlay(palette.rule)
        }
    }

    private func viewButton(_ title: String, symbol: String, isInsights: Bool, identifier: String) -> some View {
        Button { showingInsights = isInsights } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: showingInsights == isInsights ? .semibold : .medium))
                .padding(.horizontal, 10)
                .frame(minHeight: 29)
        }
        .buttonStyle(MoodFlatButton(palette: palette, selected: showingInsights == isInsights))
        .foregroundStyle(showingInsights == isInsights ? palette.accent : palette.ink)
        .accessibilityAddTraits(showingInsights == isInsights ? .isSelected : [])
        .journalControl(identifier)
    }

    @ViewBuilder private func calendarAndDay(wide: Bool) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 23) {
                calendarPanel
                    .frame(maxWidth: .infinity)
                dayPanel
                    .frame(width: 238, alignment: .topLeading)
            }
        } else {
            VStack(alignment: .leading, spacing: 24) {
                calendarPanel
                dayPanel
            }
        }
    }

    private var calendarPanel: some View {
        MoodCalendar(
            grid: moods.grid, request: moods.request, summaries: snapshot.month,
            palette: palette, showingJournal: $showingJournal,
            shiftMonth: moods.moveMonth, select: moods.selectDay
        )
    }

    private var dayPanel: some View {
        let day = moods.request.selectedDay
        let isToday = moods.request.calendar.isDate(day, inSameDayAs: moods.request.today)
        let summary = isToday ? snapshot.today : snapshot.month[day]
        return VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 4) {
                if isToday { MoodSectionLabel("Today", color: palette.accent) }
                Text(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.system(size: 23, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                if let summary, summary.observations > 0 {
                    Text("\(summary.observations) \(summary.observations == 1 ? "observation" : "observations")")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
            if snapshot.selected.isEmpty {
                Text("No mood observations for this day.")
                    .foregroundStyle(palette.muted)
                    .font(.callout)
            } else {
                ForEach(snapshot.selected) { record in
                    MoodObservationRow(
                        record: record, palette: palette, showDay: false,
                        genericSourceAnchor: snapshot.selected.first(where: { $0.entryID != nil })?.id == record.id,
                        onEdit: edit, onSource: openSource
                    )
                    Divider().overlay(palette.rule)
                }
                if (summary?.observations ?? 0) > snapshot.selected.count || snapshot.selected.count == 10 {
                    if let interval = moods.request.calendar.dateInterval(of: .day, for: day) {
                        historyButton("All observations", identifier: "moods.dayHistory") {
                            presentation = .history(.period(interval, nil))
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                MoodSectionLabel("Journal entries", color: palette.muted)
                if snapshot.entries.isEmpty {
                    Text("No journal entries for this day.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                } else {
                    ForEach(snapshot.entries) { entry in
                        MoodEntryRow(entry: entry, palette: palette, showDate: false) {
                            openSource(entry.id, nil)
                        }
                        .journalControl("moods.entry.\(entry.id.uuidString)")
                    }
                    if (summary?.entries ?? 0) > snapshot.entries.count || snapshot.entries.count == 10 {
                        historyButton("All entries", identifier: "moods.dayEntries") {
                            presentation = .history(.entries(day))
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.raised, in: RoundedRectangle(cornerRadius: 13))
        .journalControl("moods.day")
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent observations")
                    .font(.system(size: 24, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !snapshot.recent.isEmpty {
                    historyButton("View all", identifier: "moods.recentHistory") {
                        presentation = .history(.all)
                    }
                }
            }
            Text("Latest 8 across all dates")
                .font(.caption)
                .foregroundStyle(palette.muted)
            Divider().overlay(palette.rule)
            if snapshot.recent.isEmpty {
                Text("Your logs and feelings from journal entries will appear here.")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
            } else {
                ForEach(snapshot.recent) { record in
                    MoodObservationRow(
                        record: record, palette: palette, showDay: true,
                        genericSourceAnchor: !snapshot.selected.contains(where: { $0.entryID != nil })
                            && snapshot.recent.first(where: { $0.entryID != nil })?.id == record.id,
                        anchorPrefix: "moods.recent", onEdit: edit, onSource: openSource
                    )
                    Divider().overlay(palette.rule)
                }
            }
        }
    }

    private func historyButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "arrow.up.right")
                .font(.system(size: 12, weight: .medium))
        }
        .buttonStyle(.link)
        .journalControl(identifier)
    }

    private func edit(_ record: MoodRecord) {
        presentation = .editor(record)
    }

    private func newObservation() -> MoodRecord {
        MoodRecord(date: moods.request.loggingDate(inInsights: showingInsights, now: Date(), local: .current))
    }

    private func openSource(_ id: UUID, _ evidence: String?) {
        if presentation == nil {
            onSource(id, evidence)
        } else {
            pendingSource = (id, evidence)
            presentation = nil
        }
    }

    private func openPendingSource() {
        if let (id, evidence) = pendingSource {
            pendingSource = nil
            onSource(id, evidence)
        }
    }
}

private struct MoodCalendar: View {
    let grid: MoodGrid
    let request: MoodRequest
    let summaries: [Date: MoodDay]
    let palette: JournalPalette
    @Binding var showingJournal: Bool
    let shiftMonth: (Int) -> Void
    let select: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 2), count: 7)
    private let dateFormat = Date.FormatStyle.dateTime.month(.wide).year()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Text(grid.month.formatted(dateFormat))
                    .font(.system(size: 28, design: .serif))
                    .tracking(-0.35)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                monthButton(-1, title: "Previous month", icon: "chevron.left", identifier: "moods.previous")
                monthButton(1, title: "Next month", icon: "chevron.right", identifier: "moods.next")
            }
            HStack {
                Label(showingJournal ? "Journal entries" : "Mood observations",
                      systemImage: showingJournal ? "book.closed" : "circle.dotted")
                    .font(.caption)
                    .foregroundStyle(palette.muted)
                Spacer()
                Button { showingJournal.toggle() } label: {
                    Label(showingJournal ? "Show Moods" : "Show Journal",
                          systemImage: "arrow.left.arrow.right")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .frame(minHeight: 25)
                }
                .buttonStyle(MoodFlatButton(palette: palette, selected: false))
                .foregroundStyle(palette.accent)
                .journalControl("moods.calendarMode")
            }
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(grid.weekdays.indices, id: \.self) { index in
                    Text(grid.weekdays[index])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 23)
                        .accessibilityHidden(true)
                }
                ForEach(grid.cells.indices, id: \.self) { index in
                    if let date = grid.cells[index] {
                        dayCell(for: date)
                    } else {
                        Color.clear.frame(height: 43).accessibilityHidden(true)
                    }
                }
            }
            .padding(5)
            .background(palette.rule.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func monthButton(_ move: Int, title: String, icon: String, identifier: String) -> some View {
        Button { shiftMonth(move) } label: {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 29, height: 28)
        }
        .buttonStyle(MoodFlatButton(palette: palette, selected: false))
        .accessibilityLabel(title)
        .help(title)
        .journalControl(identifier)
    }

    private func dayCell(for date: Date) -> some View {
        let summary = summaries[date] ?? MoodDay()
        let selected = request.calendar.isDate(date, inSameDayAs: request.selectedDay)
        let today = request.calendar.isDate(date, inSameDayAs: request.today)
        let value = showingJournal
            ? "\(summary.entries) \(summary.entries == 1 ? "entry" : "entries")"
            : "\(summary.observations) \(summary.observations == 1 ? "observation" : "observations")"
        return Button { select(date) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 3) {
                    Text(date.formatted(.dateTime.day()))
                        .font(.system(size: 12, weight: today || selected ? .semibold : .regular, design: .monospaced))
                        .foregroundStyle(today || selected ? palette.accent : palette.ink)
                    if today {
                        Circle().fill(palette.accent).frame(width: 4, height: 4)
                    }
                }
                Group {
                    if showingJournal {
                        if summary.entries > 0 {
                            Label(summary.entries.formatted(), systemImage: "circle.fill")
                                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    } else {
                        HStack(spacing: 3) {
                            MoodDots(labels: Array(summary.labels.prefix(2)), palette: palette, diameter: 5)
                            if summary.observations > 0 {
                                Text(summary.observations.formatted())
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }
                    }
                }
                .frame(height: 9, alignment: .center)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, minHeight: 43, alignment: .leading)
        }
        .buttonStyle(MoodFlatButton(palette: palette, selected: selected, paper: true))
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityValue((today ? "Today, " : "") + value
            + (summary.labels.isEmpty || showingJournal ? "" : ", " + summary.labels.joined(separator: ", ")))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .journalControl("moods.day.\(request.calendar.component(.day, from: date))")
    }
}

struct MoodFlatButton: ButtonStyle {
    let palette: JournalPalette
    let selected: Bool
    var paper = false

    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label
            .background(paper ? palette.paper : .clear, in: shape)
            .overlay {
                if selected || hover || configuration.isPressed {
                    shape.fill(palette.accent.opacity(selected ? 0.14 : 0.09)).allowsHitTesting(false)
                }
                if focused || selected {
                    shape.strokeBorder(focused ? palette.ink : palette.accent, lineWidth: focused ? 2 : 1)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .onHover { hover = $0 && enabled }
            .opacity(enabled ? 1 : 0.48)
    }
}

struct MoodSectionLabel: View {
    var title: String
    var color: Color

    init(_ title: String, color: Color) {
        self.title = title
        self.color = color
    }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

struct MoodDots: View {
    let labels: [String]
    let palette: JournalPalette
    var diameter: CGFloat = 7

    var body: some View {
        HStack(spacing: 3) {
            ForEach(labels, id: \.self) { label in
                Circle().fill(moodColor(label, palette: palette))
                    .frame(width: diameter, height: diameter)
            }
        }
        .accessibilityHidden(true)
    }
}

func moodColor(_ label: String, palette: JournalPalette) -> Color {
    let swatches = [JournalAccent.moss, .tide, .iris, .ember]
    let lightness = palette.scheme
    switch label.lowercased() {
    case "calm", "relaxed", "content", "grounded": return JournalAccent.tide.color(in: lightness)
    case "hopeful", "happy", "joyful", "grateful", "proud": return JournalAccent.moss.color(in: lightness)
    case "angry", "anxious", "frustrated", "stressed", "overwhelmed": return JournalAccent.ember.color(in: lightness)
    case "lonely", "sad", "tired", "low": return JournalAccent.iris.color(in: lightness)
    default:
        let index = label.lowercased().unicodeScalars.reduce(0) { ($0 + Int($1.value)) % swatches.count }
        return swatches[index].color(in: lightness)
    }
}

func moodPeriodCaption(_ interval: DateInterval, calendar: Calendar) -> String {
    let end = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
    if calendar.isDate(interval.start, inSameDayAs: end) {
        return interval.start.formatted(.dateTime.month(.wide).day().year())
    }
    return Date.IntervalFormatStyle(date: .abbreviated, time: .omitted).format(interval.start..<max(interval.start, end))
}
