import Charts
import SwiftUI

struct MoodInsights: View {
    let palette: JournalPalette
    let onCustomRange: () -> Void
    let onHistory: (DateInterval, String?) -> Void

    @EnvironmentObject private var moods: MoodCenter
    @State private var showAllLabels = false
    @State private var showIntervals = false

    private var stats: MoodStats { moods.snapshot?.stats ?? MoodStats() }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            periodHeader
            HStack(alignment: .top, spacing: 0) {
                metric("Observations", count: stats.count, previous: stats.previousCount)
                metric("Days with moods", count: stats.days, previous: stats.previousDays)
            }
            Text("Each observation counts once, including inferred feelings. Days without observations are left blank.")
                .font(.callout)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if stats.count == 0 {
                Label("No observations in this date range.", systemImage: "calendar.badge.minus")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
            } else {
                trend
                frequencies
                if stats.timeOfDay.reduce(0, +) >= 5, stats.timeOfDay.count == 4 {
                    timeOfDay
                } else {
                    Text("Time of day appears after five observations in the selected range.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                }
            }
        }
        .onChange(of: moods.request.period) { _, _ in
            showAllLabels = false
            showIntervals = false
        }
    }

    private var periodHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Date range")
                    .font(.system(size: 23, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if stats.count > 0 {
                    Button { onHistory(moods.request.period, nil) } label: {
                        Label("View Observations", systemImage: "arrow.up.right").font(.callout)
                    }
                    .buttonStyle(.link)
                    .journalControl("moods.periodHistory")
                }
            }
            HStack(spacing: 4) {
                ForEach(MoodRange.allCases, id: \.self) { range in
                    Button {
                        if range == .custom { onCustomRange() }
                        else { moods.range = range }
                    } label: {
                        Text(range.title)
                            .font(.system(size: 12, weight: moods.range == range ? .semibold : .regular))
                            .padding(.horizontal, 9)
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(MoodFlatButton(palette: palette, selected: moods.range == range))
                    .foregroundStyle(moods.range == range ? palette.accent : palette.ink)
                    .accessibilityAddTraits(moods.range == range ? .isSelected : [])
                    .journalControl("moods.range.\(range)")
                }
            }
            Text(moodPeriodCaption(moods.request.period, calendar: moods.request.calendar))
                .font(.caption)
                .foregroundStyle(palette.muted)
                .journalControl("moods.period")
        }
    }

    private func metric(_ title: String, count: Int, previous: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            MoodSectionLabel(title, color: palette.muted)
            Text(count.formatted())
                .font(.system(size: 34, design: .serif))
                .monospacedDigit()
                .foregroundStyle(palette.ink)
            Text("\(previous.formatted()) in preceding period")
                .font(.caption)
                .foregroundStyle(palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 13)
        .overlay(alignment: .leading) {
            Capsule().fill(palette.accent).frame(width: 2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(previousPeriodCaption)
        .help(previousPeriodCaption)
    }

    private var previousPeriodCaption: String {
        let period = moods.request.period
        let calendar = moods.request.calendar
        let days = calendar.dateComponents([.day], from: period.start, to: period.end).day ?? 1
        let previousStart = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -days, to: period.start) ?? period.start)
        let previous = DateInterval(start: previousStart, end: period.start)
        return "Preceding period: " + moodPeriodCaption(previous, calendar: calendar)
    }

    private var trend: some View {
        let buckets = stats.buckets
        let ticks = Set([0, buckets.count / 2, buckets.count - 1]).filter { buckets.indices.contains($0) }.sorted()
        let upperBound = max(1, buckets.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            chartHeading("Observation trend", caption: "Select a bar to view observations for that interval.")
            Chart {
                ForEach(Array(buckets.enumerated()), id: \.element.id) { index, bucket in
                    BarMark(
                        x: .value("Interval", String(index)),
                        y: .value("Observations", bucket.count)
                    )
                    .cornerRadius(3)
                    .foregroundStyle(palette.accent)
                    .accessibilityLabel(moodPeriodCaption(bucket.interval, calendar: moods.request.calendar))
                    .accessibilityValue("\(bucket.count) observations over \(bucket.days) days")
                }
            }
            .chartYScale(domain: 0...upperBound)
            .chartYAxis { countAxis(upTo: upperBound) }
            .chartXAxis {
                AxisMarks(values: ticks.map(String.init)) { value in
                    AxisTick(stroke: StrokeStyle(lineWidth: 1))
                    if let key = value.as(String.self), let index = Int(key), buckets.indices.contains(index) {
                        AxisValueLabel {
                            Text(buckets[index].interval.start.formatted(.dateTime.month(.abbreviated).day()))
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                chartHitArea(proxy) { point in
                    guard let key = proxy.value(atX: point.x, as: String.self),
                          let index = Int(key), buckets.indices.contains(index) else { return }
                    let bucket = buckets[index]
                    guard bucket.count > 0 else { return }
                    let height = proxy.position(forY: bucket.count) ?? 0
                    guard point.y >= height else { return }
                    onHistory(bucket.interval, nil)
                }
            }
            .frame(height: 137)
            .accessibilityLabel("Observation trend chart")
            .journalControl("moods.trend")
            DisclosureGroup("Explore intervals", isExpanded: $showIntervals) {
                if showIntervals {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(buckets.enumerated()), id: \.element.id) { index, bucket in
                            if bucket.count > 0 {
                                drillDown(
                                    title: moodPeriodCaption(bucket.interval, calendar: moods.request.calendar),
                                    count: bucket.count, days: bucket.days,
                                    identifier: "moods.interval.\(index)"
                                ) {
                                    onHistory(bucket.interval, nil)
                                }
                            }
                        }
                    }
                    .padding(.top, 5)
                }
            }
            .font(.callout)
            .journalControl("moods.exploreIntervals")
        }
    }

    private var frequencies: some View {
        let labels = Array(stats.frequencies.prefix(6))
        let upperBound = max(1, labels.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            chartHeading("Mood frequency", caption: "A log with several labels contributes to each label’s count.")
            Chart(labels) { frequency in
                BarMark(
                    x: .value("Observations", frequency.count),
                    y: .value("Mood label", frequency.label)
                )
                .cornerRadius(3)
                .foregroundStyle(moodColor(frequency.label, palette: palette))
                .accessibilityLabel(frequency.label)
                .accessibilityValue("\(frequency.count) observations over \(frequency.days) days")
            }
            .chartXScale(domain: 0...upperBound)
            .chartXAxis { countAxis(upTo: upperBound) }
            .chartYAxis {
                AxisMarks(preset: .aligned, position: .leading) { value in
                    if let label = value.as(String.self) {
                        AxisValueLabel {
                            Text(label).lineLimit(1).frame(maxWidth: 96, alignment: .trailing)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                chartHitArea(proxy) { point in
                    guard let label = proxy.value(atY: point.y, as: String.self),
                          let frequency = labels.first(where: { $0.label == label }),
                          let barEnd = proxy.position(forX: frequency.count), point.x <= barEnd else { return }
                    onHistory(moods.request.period, label)
                }
            }
            .frame(height: max(77, CGFloat(labels.count) * 27 + 22))
            .accessibilityLabel("Mood frequency chart")
            .journalControl("moods.frequencies")
            DisclosureGroup("Explore labels", isExpanded: $showAllLabels) {
                if showAllLabels {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(stats.frequencies) { frequency in
                            drillDown(title: frequency.label, count: frequency.count, days: frequency.days,
                                      identifier: "moods.frequency.\(frequency.label)", swatch: frequency.label) {
                                onHistory(moods.request.period, frequency.label)
                            }
                        }
                    }
                    .padding(.top, 5)
                }
            }
            .font(.callout)
            .journalControl("moods.exploreLabels")
        }
    }

    private var timeOfDay: some View {
        let times = ["12–6 am", "6 am–noon", "Noon–6 pm", "6 pm–12 am"]
        let upperBound = max(1, stats.timeOfDay.max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            chartHeading("Time of day", caption: "Observations by time of day in your current time zone.")
            Chart(Array(times.enumerated()), id: \.offset) { index, title in
                BarMark(
                    x: .value("Time of day", title),
                    y: .value("Observations", stats.timeOfDay[index])
                )
                .cornerRadius(3)
                .foregroundStyle(palette.accent)
                .accessibilityLabel(title)
                .accessibilityValue("\(stats.timeOfDay[index]) observations")
            }
            .chartYScale(domain: 0...upperBound)
            .chartYAxis { countAxis(upTo: upperBound) }
            .chartXAxis {
                AxisMarks { value in
                    if let time = value.as(String.self) {
                        AxisValueLabel { Text(time).foregroundStyle(palette.muted) }
                    }
                }
            }
            .frame(height: 116)
            .accessibilityLabel("Observations by time of day chart")
            .journalControl("moods.timeOfDay")
        }
    }

    private func countAxis(upTo upperBound: Int) -> some AxisContent {
        let step = max(1, (upperBound + 2) / 3)
        return AxisMarks(values: Array(stride(from: 0, through: upperBound, by: step))) { value in
            AxisGridLine().foregroundStyle(palette.rule)
            if let count = value.as(Int.self) {
                AxisValueLabel { Text(count.formatted()).foregroundStyle(palette.muted) }
            }
        }
    }

    private func chartHitArea(_ proxy: ChartProxy, onTap: @escaping (CGPoint) -> Void) -> some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .onTapGesture { point in
                    guard let anchor = proxy.plotFrame else { return }
                    let frame = geometry[anchor]
                    guard frame.contains(point) else { return }
                    onTap(CGPoint(x: point.x - frame.minX, y: point.y - frame.minY))
                }
                .accessibilityHidden(true)
        }
    }

    private func chartHeading(_ title: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider().overlay(palette.rule)
            Text(title)
                .font(.system(size: 23, design: .serif))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 4)
            Text(caption)
                .font(.caption)
                .foregroundStyle(palette.muted)
        }
    }

    private func drillDown(
        title: String, count: Int, days: Int, identifier: String,
        swatch: String? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let swatch { MoodDots(labels: [swatch], palette: palette) }
                Text(title).fontWeight(.medium)
                Spacer()
                Text("\(count) \(count == 1 ? "observation" : "observations") · \(days) \(days == 1 ? "day" : "days")")
                    .foregroundStyle(palette.muted)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.accent)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 5)
        }
        .buttonStyle(MoodFlatButton(palette: palette, selected: false))
        .journalControl(identifier)
    }
}

struct MoodCustomRange: View {
    @EnvironmentObject private var moods: MoodCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date()

    private var palette: JournalPalette { theme.palette(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Custom Date Range")
                .font(.system(size: 26, design: .serif))
                .accessibilityAddTraits(.isHeader)
            Grid(alignment: .leading) {
                GridRow {
                    Text("From")
                    DatePicker("Start date", selection: $start, displayedComponents: .date)
                        .labelsHidden()
                        .journalControl("moods.rangeStart")
                }
                GridRow {
                    Text("Through")
                    DatePicker("End date", selection: $end, in: startOfDay..., displayedComponents: .date)
                        .labelsHidden()
                        .journalControl("moods.rangeEnd")
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply Range") {
                    moods.setCustomRange(from: start, through: end)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .journalControl("moods.applyRange")
            }
        }
        .padding(22)
        .frame(width: 340)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .onAppear {
            start = moods.request.period.start
            end = moods.request.calendar.date(byAdding: .day, value: -1, to: moods.request.period.end) ?? start
        }
        .onChange(of: start) { _, _ in end = max(end, startOfDay) }
    }

    private var startOfDay: Date { moods.request.calendar.startOfDay(for: start) }
}
