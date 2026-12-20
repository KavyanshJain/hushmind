import Foundation
import UserNotifications

private enum CheckError: Error {
    case failed(String)
    case injected
}

@MainActor
private final class NotificationDouble: ReminderNotifications {
    var permission = ReminderAuthorization.undecided
    var authorizationRequests = 0
    var additions = 0
    var failAdd = false
    var queued: [String: ReminderRequest] = [:]
    var posted: [String: ReminderRequest] = [:]

    func authorization() async -> ReminderAuthorization { permission }
    func requestAuthorization() async throws {
        authorizationRequests += 1
        permission = .denied
    }
    func pending() async -> [ReminderRequest] { Array(queued.values) }
    func delivered() async -> [ReminderRequest] { Array(posted.values) }
    func removePending(_ ids: [String]) { for id in ids { queued.removeValue(forKey: id) } }
    func removeDelivered(_ ids: [String]) { for id in ids { posted.removeValue(forKey: id) } }
    func add(_ reminder: ScheduledReminder) async throws {
        if failAdd { throw CheckError.injected }
        additions += 1
        queued[reminder.identifier] = ReminderRequest(identifier: reminder.identifier, value: reminder)
    }
}

@main
struct ReminderChecks {
    @MainActor
    static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let store = try JournalStore(root: directory)
        let entry = UUID()
        let title = "Send the fictional test notes"
        let source = "I need to send the fictional test notes tomorrow."
        try store.saveText(id: entry, text: source)
        let notifications = NotificationDouble()
        let reminders = ReminderCenter(notifications: notifications)
        reminders.attach(store: store)
        await reminders.refresh()
        try check(notifications.authorizationRequests == 0 && notifications.queued.isEmpty, "Opening prompts or schedules nothing")
        let due = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 3_600)
        let confirmed = await reminders.confirm(entryID: entry, source: source, title: title, due: due)
        try check(confirmed, "Confirmation persists before notification permission")
        try check(notifications.authorizationRequests == 1, "Permission requested once after confirmation")
        try check(notifications.queued.isEmpty && reminders.notice != nil, "Denied permission leaves an in-app notice")
        guard let task = reminders.tasks.first else { throw CheckError.failed("In-app task survives denial") }
        try check(task.title == title && task.source == source && task.due == due, "Confirmation preserves reviewed task")
        let duplicate = await reminders.confirm(entryID: entry, source: source, title: "Different", due: .distantFuture)
        try check(!duplicate && reminders.tasks.count == 1 && reminders.tasks.first == task, "Retry cannot replace confirmed task")
        let past = await reminders.confirm(entryID: entry, source: "Past idea", title: title, due: .distantPast)
        try check(!past && reminders.tasks.count == 1, "Past date rejected without creating a task")
        _ = try store.setReviewExcluded(id: entry, excluded: true)
        let excluded = await reminders.confirm(entryID: entry, source: "Excluded idea", title: title, due: due)
        try check(!excluded && reminders.tasks.count == 1, "Exclusion blocks additional confirmations")

        notifications.permission = .allowed
        notifications.failAdd = true
        await reminders.refresh()
        try check(notifications.queued.isEmpty && reminders.tasks.count == 1, "Scheduling failure preserves task")
        notifications.failAdd = false
        await reminders.refresh()
        let initial = ScheduledReminder.task(task.id, due)
        let id = initial.identifier
        try check(notifications.queued[id]?.value == initial, "Permission change or scheduling failure recovered on refresh")
        let additions = notifications.additions
        await reminders.refresh()
        try check(notifications.additions == additions, "Refreshing existing request does not resubmit it")

        let stale = ReminderAction(action: ReminderAction.done, request: id, timestamp: due.timeIntervalSince1970)
        notifications.posted[id] = notifications.queued[id]
        let newDue = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 1_800)
        let blank = await reminders.reschedule(task.id, to: newDue, title: "  ")
        try check(!blank, "Blank task title is rejected")
        try check(reminders.tasks.first == task && notifications.queued[id]?.value == initial,
                  "Rejecting a title leaves the task and request intact")
        let newTitle = "Send the revised fictional notes"
        try check(await reminders.reschedule(task.id, to: newDue, title: newTitle), "Reschedule saved")
        try check(notifications.queued.count == 1 && notifications.queued[id]?.value == .task(task.id, newDue) &&
                  notifications.posted[id] == nil, "Rescheduling keeps one request and cancels stale delivery")
        reminders.receive(stale)
        await reminders.refresh()
        try check(reminders.tasks.first?.isDone == false, "Stale notification response cannot complete a rescheduled task")

        let reopenedStore = try JournalStore(root: directory)
        await reminders.prepareToClose()
        try check(notifications.queued[id] != nil, "Quitting preserves valid reminders")
        let reopened = ReminderCenter(notifications: notifications)
        var openings = 0
        reopened.openJournal = { openings += 1 }
        reopened.receive(ReminderAction(action: UNNotificationDefaultActionIdentifier, request: id,
                                        timestamp: newDue.timeIntervalSince1970))
        try check(openings == 0, "Cold-start response waits for journal access")
        reopened.attach(store: reopenedStore)
        await reopened.refresh()
        try check(reopened.tasks.count == 1 && reopened.tasks.first?.title == newTitle &&
                  reopened.tasks.first?.due == newDue && reopened.tasks.first?.source == source &&
                  notifications.queued.count == 1, "The updated wording, time and single request survive reopen")
        try check(reopened.requestedSource == entry && reopened.requestedSourceQuote == source && openings == 1,
                  "Default notification response routes to the exact source")
        reopened.receive(ReminderAction(action: ReminderAction.reschedule, request: id,
                                        timestamp: newDue.timeIntervalSince1970))
        try check(reopened.requestedReschedule == task.id && openings == 2, "Reschedule response opens the task editor")
        let snoozeStarted = Date()
        reopened.receive(ReminderAction(action: ReminderAction.snooze, request: id,
                                        timestamp: newDue.timeIntervalSince1970))
        await reopened.refresh()
        guard let snoozed = reopened.tasks.first?.due else { throw CheckError.failed("Snoozed time missing") }
        try check((599...602).contains(snoozed.timeIntervalSince(snoozeStarted)), "Snooze uses ten minutes")
        try check(reopened.tasks.first?.title == newTitle, "Snooze preserves the edited title")
        try check(notifications.queued[id]?.value == .task(task.id, snoozed), "Snooze replaces the pending request")
        notifications.posted[id] = notifications.queued[id]
        reopened.receive(ReminderAction(action: ReminderAction.done, request: id,
                                        timestamp: snoozed.timeIntervalSince1970))
        await reopened.refresh()
        try check(reopened.tasks.first?.isDone == true && notifications.queued[id] == nil && notifications.posted[id] == nil,
                  "Done persists and cancels pending and delivered requests")

        _ = try store.setReviewExcluded(id: entry, excluded: false)
        try check(await reopened.confirm(entryID: entry, source: "A second fictional action", title: title, due: due),
                  "Different reviewed source can be confirmed")
        let deleted = try reopened.tasks.first(where: { !$0.isDone }).unwrap("Second reminder missing")
        let deletedID = ScheduledReminder.task(deleted.id, due).identifier
        notifications.posted[deletedID] = notifications.queued[deletedID]
        try reopenedStore.delete(id: entry)
        await reopened.refresh()
        try check(reopened.tasks.isEmpty && notifications.queued[deletedID] == nil && notifications.posted[deletedID] == nil,
                  "Deleting the source cascades and clears task notifications")

        try check(await reopened.setJournalReminder(hour: 18, minute: 32), "Manual recurring time saved")
        let journalID = ScheduledReminder.journalID
        let firstTime = JournalReminderTime(hour: 18, minute: 32)!
        try check(notifications.queued[journalID]?.value == .journal(firstTime), "One daily notice scheduled")
        _ = await reopened.setJournalReminder(hour: 20, minute: 15)
        let nextTime = JournalReminderTime(hour: 20, minute: 15)!
        try check(notifications.queued.count == 1 && notifications.queued[journalID]?.value == .journal(nextTime),
                  "Changing recurring time replaces existing request")
        try check(try JournalStore(root: directory).reminderState().journalTime == nextTime, "Daily schedule survives reopen")
        try check(nextTime.components.timeZone == nil, "Daily trigger follows the local clock")
        for zone in ["America/New_York", "Asia/Kolkata"] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: zone)!
            for (month, day) in [(3, 9), (11, 2)] {
                let start = calendar.date(from: DateComponents(year: 2024, month: month, day: day, hour: 21))!
                let next = try calendar.nextDate(after: start, matching: nextTime.components,
                                                 matchingPolicy: .nextTime).unwrap("Missing next local reminder")
                let parts = calendar.dateComponents([.day, .hour, .minute], from: next)
                try check(parts.day == day + 1 && parts.hour == 20 && parts.minute == 15,
                          "Recurring clock time survives offset changes")
            }
        }
        notifications.posted[journalID] = notifications.queued[journalID]
        try check(await reopened.clearJournalReminder(), "Manual recurring time cleared")
        try check(reopened.journalTime == nil && notifications.queued.isEmpty && notifications.posted.isEmpty,
                  "Clearing daily reminder cancels pending and delivered occurrences")
        try check(await reopened.confirm(title: "Prepare fictional notes", due: due), "Manual task saved")
        let manual = try reopened.tasks.first.unwrap("Manual task missing")
        try check(manual.entryID == nil && manual.source.isEmpty, "Manual task has no journal source")
        try check(try JournalStore(root: directory).reminderTask(manual.id) == manual, "Manual task survives reopen")
        await reopened.done(manual.id)
        try check(reopened.tasks.first?.isDone == true, "Manual task supports Done")
        let auto = UUID()
        let beforePermission = notifications.authorizationRequests
        try reopenedStore.saveText(id: auto, text: "I need to call Maya. Remind me tomorrow at 5 PM to call Maya. Meeting with Alex at 11am tomorrow.")
        while let job = try reopenedStore.nextAnalysis() { try reopenedStore.commitAnalysis(job, job.run()) }
        await reopened.refresh()
        await reopened.refresh()
        let extracted = reopened.tasks.filter { $0.entryID == auto }
        try check(extracted.count == 2 && extracted.filter(\.alert).count == 1, "Silent event and one explicit request")
        try check(notifications.queued.count == 1 && notifications.authorizationRequests == beforePermission,
                  "Only explicit intent alerts, no permission changes")
        _ = try reopenedStore.setReviewExcluded(id: auto, excluded: true)
        await reopened.refresh()
        try check(notifications.queued.isEmpty, "Exclusion cancels untouched alerts")
        // Exercise real store invalidation and reconciliation with only OS
        // delivery simulated. Leave stale requests queued across a reopen.
        let keep = UUID(), remove = UUID()
        let printer = "Remind me tomorrow at 3 PM to check the printer."
        try reopenedStore.saveText(id: keep, text: "Remind me tomorrow at noon to call Jamie.")
        try reopenedStore.saveText(id: remove, text: printer)
        while let job = try reopenedStore.nextAnalysis() { try reopenedStore.commitAnalysis(job, job.run()) }
        await reopened.refresh()
        let target = try reopened.tasks.first { $0.entryID == remove }.unwrap("Missing printer alert")
        let staleID = ScheduledReminder.task(target.id, target.due).identifier
        let retained = try reopened.tasks.first { $0.entryID == keep }.unwrap("Missing independent alert")
        let surviving = ScheduledReminder.task(retained.id, retained.due).identifier
        try check(notifications.queued.count == 2 && notifications.queued[staleID] != nil, "Seed both alerts")
        notifications.posted[staleID] = notifications.queued[staleID]
        await reopened.prepareToClose()
        try reopenedStore.update(id: remove, text: printer + " I already checked it, so cancel that reminder.")
        let restored = try JournalStore(root: directory)
        while let job = try restored.nextAnalysis() { try restored.commitAnalysis(job, job.run()) }
        let after = ReminderCenter(notifications: notifications)
        after.attach(store: restored)
        await after.refresh()
        try check(notifications.queued.count == 1 && notifications.queued[surviving] != nil &&
                  notifications.posted[staleID] == nil && !after.tasks.contains { $0.entryID == remove },
                  "Changed entry removes stale pending and delivered alerts after reopening")
        let another = UUID()
        try restored.saveText(id: another, text: printer + " I'm good now, don't remind me.")
        while let job = try restored.nextAnalysis() { try restored.commitAnalysis(job, job.run()) }
        await after.refresh()
        await after.refresh()
        try check(notifications.queued.count == 1 && notifications.queued[surviving] != nil &&
                  !after.tasks.contains { $0.entryID == another } && notifications.authorizationRequests == beforePermission,
                  "Cancellation does not reappear, prompt or affect another entry")
        let grouped = UUID()
        try restored.saveText(id: grouped, text: "Remind me tomorrow at 1 PM to buy a stamp. Remind me tomorrow at 2 PM to pack lunch. Forget the stamp reminder.")
        while let job = try restored.nextAnalysis() { try restored.commitAnalysis(job, job.run()) }
        await after.refresh()
        try check(after.tasks.filter { $0.entryID == grouped }.map(\.title) == ["pack lunch"] &&
                  notifications.queued.count == 2 && notifications.queued[surviving] != nil,
                  "Named cancellation skips a later unrelated reminder")
        print("PASS conversational cancellation, edit, reopen, stale delivery cleanup and independent alert")
        print("Reminder persistence, permission fallback, action routing, recurrence and reconciliation passed with simulated notifications.")
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw CheckError.failed(message) }
    }
}

private extension Optional {
    func unwrap(_ failure: String) throws -> Wrapped {
        guard let self else { throw CheckError.failed(failure) }
        return self
    }
}
