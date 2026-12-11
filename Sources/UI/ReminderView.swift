import SwiftUI

struct JournalTasksView: View {
    var onSource: (JournalTask) -> Void
    var onReschedule: (JournalTask) -> Void

    @EnvironmentObject private var reminders: ReminderCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @State private var showingCompleted = false

    private var palette: JournalPalette { theme.palette(scheme) }
    private var active: [JournalTask] { reminders.tasks.filter { !$0.isDone } }
    private var completed: [JournalTask] { reminders.tasks.filter(\.isDone) }

    var body: some View {
        JournalReadingPage(title: "Tasks", palette: palette) {
            if let notice = reminders.notice {
                Label(notice, systemImage: "info.circle")
                    .font(.callout)
                    .accessibilityIdentifier("tasks.notice")
            }
            if active.isEmpty {
                Text("No upcoming tasks").font(.system(size: 25, design: .serif))
                Text("Confirm reminders from an entry review to add them here.")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
            }
            ForEach(active) { task in row(task) }
            if !completed.isEmpty {
                DisclosureGroup("Completed (\(completed.count))", isExpanded: $showingCompleted) {
                    ForEach(completed) { task in row(task) }
                }
                .accessibilityIdentifier("tasks.completed")
            }
        }
        .task { await reminders.refresh() }
        .accessibilityIdentifier("tasks.page")
    }

    private func row(_ task: JournalTask) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(task.title)
                    .font(.system(size: 22, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if task.isDone {
                    Label("Done", systemImage: "checkmark.circle")
                        .foregroundStyle(palette.accent)
                        .font(.caption)
                }
            }
            if !task.isDone {
                HStack(spacing: 8) {
                    Text(task.due.formatted(date: .abbreviated, time: .shortened))
                        .monospacedDigit()
                    if task.due < .now { Text("Overdue").foregroundStyle(palette.record) }
                }
                .font(.callout)
                .foregroundStyle(palette.muted)
            }
            if !task.source.isEmpty {
                SourceQuote(text: task.source, palette: palette)
            }
            HStack(spacing: 7) {
                Button("Source Entry", systemImage: "book.closed") { onSource(task) }
                    .buttonStyle(.borderless)
                    .journalControl("tasks.source.\(task.id)")
                Spacer(minLength: 6)
                if !task.isDone {
                    Button("Snooze 10 Min", systemImage: "zzz") { Task { await reminders.snooze(task.id) } }
                        .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 27))
                        .journalControl("tasks.snooze.\(task.id)")
                    Button("Reschedule…", systemImage: "calendar") { onReschedule(task) }
                        .buttonStyle(JournalGlassButtonStyle(palette: palette, height: 27))
                        .journalControl("tasks.reschedule.\(task.id)")
                    Button("Done", systemImage: "checkmark") { Task { await reminders.done(task.id) } }
                        .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true, height: 27))
                        .journalControl("tasks.done.\(task.id)")
                }
            }
            .font(.system(size: 12, weight: .medium))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.rule).allowsHitTesting(false))
    }
}

struct JournalFeelingsView: View {
    let onSource: (FeelingHistory) -> Void

    @EnvironmentObject private var reviews: ReviewCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @State private var feelings: [FeelingHistory]?

    private var palette: JournalPalette { theme.palette(scheme) }

    var body: some View {
        JournalReadingPage(title: "Feelings", palette: palette) {
            if let feelings {
                if feelings.isEmpty {
                    Text("No confirmed feelings yet").font(.system(size: 25, design: .serif))
                    Text("Accept or rename a feeling in an entry review to add it here.")
                        .font(.callout)
                        .foregroundStyle(palette.muted)
                }
                ForEach(feelings) { feeling in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(feeling.label).font(.system(size: 22, design: .serif))
                            Spacer()
                            Text(feeling.created.formatted(date: .abbreviated, time: .omitted))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(palette.muted)
                        }
                        SourceQuote(text: feeling.quote, palette: palette)
                        Button("Source Entry", systemImage: "book.closed") { onSource(feeling) }
                            .buttonStyle(.borderless)
                            .journalControl("feelings.source")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 3)
                    Divider()
                }
            } else {
                ProgressView("Loading confirmed feelings…")
            }
        }
        .task { feelings = await reviews.confirmedFeelings() }
        .accessibilityIdentifier("feelings.page")
    }
}

private struct JournalReadingPage<Content: View>: View {
    let title: String
    let palette: JournalPalette
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                Text(title)
                    .font(.system(size: 60, design: .serif))
                    .tracking(-3.2)
                    .accessibilityAddTraits(.isHeader)
                Rectangle().fill(palette.rule).frame(height: 1)
                content()
            }
            .frame(maxWidth: 780, alignment: .leading)
            .padding(.horizontal, 39)
            .padding(.vertical, 33)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

struct ReminderDraft: Identifiable {
    let id = UUID()
    let title: String
    let quote: String
    let proposedDate: Date?
}

struct TaskRescheduleView: View {
    let task: JournalTask
    @EnvironmentObject private var reminders: ReminderCenter

    var body: some View {
        ReminderEditView(draft: ReminderDraft(title: task.title, quote: task.source, proposedDate: task.due),
                         isRescheduling: true) { title, due in
            await reminders.reschedule(task.id, to: due, title: title)
        }
    }
}

struct ReminderEditView: View {
    let draft: ReminderDraft
    let isRescheduling: Bool
    let save: (String, Date) async -> Bool

    @EnvironmentObject private var reminders: ReminderCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var due: Date
    @State private var saving = false
    @State private var localError: String?

    init(draft: ReminderDraft, isRescheduling: Bool = false, save: @escaping (String, Date) async -> Bool) {
        self.draft = draft
        self.isRescheduling = isRescheduling
        self.save = save
        _title = State(initialValue: draft.title)
        _due = State(initialValue: draft.proposedDate ?? .now.addingTimeInterval(3600))
    }

    private var palette: JournalPalette { theme.palette(scheme) }
    private var isPast: Bool { due <= .now }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isRescheduling ? "Reschedule reminder" : "Confirm reminder")
                .font(.system(size: 30, design: .serif))
                .accessibilityAddTraits(.isHeader)
            TextField("Task title", text: $title)
                .textFieldStyle(.roundedBorder)
                .writingToolsBehavior(.disabled)
                .autocorrectionDisabled()
                .accessibilityIdentifier("reminder.title")
            ScrollView { SourceQuote(text: draft.quote, palette: palette).frame(maxWidth: .infinity, alignment: .leading) }
                .defaultScrollAnchor(.top)
                .frame(maxHeight: 68)
            if draft.proposedDate == nil {
                Text("The date and time are unclear. Choose when you’d like the reminder.")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
                    .journalControl("reminder.ambiguous")
            }
            DatePicker("Remind me", selection: $due, displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier("reminder.due")
                .onChange(of: due) { _, _ in localError = nil }
            if let message = localError ?? (isPast ? "This time has passed. Choose a future time." : nil) {
                Label(message, systemImage: "calendar.badge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(palette.record)
                    .accessibilityIdentifier("reminder.pastDue")
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                Button(isRescheduling ? "Save Changes" : "Confirm Reminder", action: submit)
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(isPast || saving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .journalControl("reminder.save")
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
        .accessibilityIdentifier("reminder.sheet")
    }

    private func submit() {
        guard !isPast else {
            localError = "This time has passed. Choose a future time."
            return
        }
        saving = true
        localError = nil
        Task {
            let saved = await save(title, due)
            saving = false
            if saved {
                dismiss()
            } else {
                localError = reminders.notice ?? "The reminder could not be saved."
            }
        }
    }
}

struct DailyReminderSettings: View {
    @EnvironmentObject private var reminders: ReminderCenter
    @EnvironmentObject private var theme: JournalTheme
    @Environment(\.colorScheme) private var scheme
    @State private var time = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now) ?? .now
    @State private var saving = false

    private var palette: JournalPalette { theme.palette(scheme) }
    private var hour: Int { Calendar.current.component(.hour, from: time) }
    private var minute: Int { Calendar.current.component(.minute, from: time) }
    private var scheduled: Bool { reminders.journalTime != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(scheduled ? "Daily reminder is on" : "Daily reminder is off")
                .font(.system(size: 13, weight: .semibold))
                .accessibilityIdentifier("settings.dailyStatus")
            Text("A daily macOS notification to open your journal.")
                .font(.caption)
                .foregroundStyle(palette.muted)
            HStack {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .journalControl("settings.dailyTime")
                Button(scheduled ? "Update Time" : "Set Daily Reminder") { setReminder() }
                    .buttonStyle(JournalGlassButtonStyle(palette: palette, prominent: true, height: 27))
                    .disabled(scheduled && reminders.journalTime?.hour == hour && reminders.journalTime?.minute == minute)
                    .journalControl("settings.saveDailyReminder")
                if scheduled {
                    Button("Turn Off") {
                        saving = true
                        Task {
                            await reminders.clearJournalReminder()
                            saving = false
                        }
                    }
                    .buttonStyle(.borderless)
                    .journalControl("settings.clearDailyReminder")
                }
            }
            .disabled(saving)
            if let notice = reminders.notice {
                Label(notice, systemImage: "info.circle")
                    .font(.caption)
                    .accessibilityIdentifier("settings.notificationNotice")
            }
        }
        .task { await reminders.refresh() }
        .onChange(of: reminders.journalTime, initial: true) { _, value in
            guard let hour = value?.hour, let minute = value?.minute,
                  let next = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) else { return }
            time = next
        }
    }

    private func setReminder() {
        saving = true
        let components = (hour, minute)
        Task {
            await reminders.setJournalReminder(hour: components.0, minute: components.1)
            saving = false
        }
    }
}
