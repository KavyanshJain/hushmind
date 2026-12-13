import AppKit
import Foundation
import UserNotifications

private enum DeliveryError: Error {
    case failed(String)
}

@MainActor
private final class DeliveryApp: NSObject, NSApplicationDelegate {
    let root: URL
    let phase: String
    let quiet: Bool
    let reminders = ReminderCenter()
    private let center = UNUserNotificationCenter.current()
    private let launchedAt = Date()

    init(root: URL, phase: String, quiet: Bool) {
        self.root = root
        self.phase = phase
        self.quiet = quiet
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        reminders.installNotificationHandler()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            let result: String
            do {
                result = "PASS: " + (try await run())
            } catch {
                result = "FAIL: \(error)"
            }
            try? result.write(to: root.appendingPathComponent("\(phase).txt"), atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }

    private func run() async throws -> String {
        let store = try JournalStore(root: root)
        reminders.attach(store: store)
        await reminders.refresh()
        switch phase {
        case "seed":
            if quiet, await center.notificationSettings().authorizationStatus == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .provisional])
            }
            _ = await reminders.setJournalReminder(hour: 23, minute: 59)
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || (quiet && settings.authorizationStatus == .provisional) else {
                guard reminders.journalTime?.hour == 23, reminders.notice != nil,
                      await center.pendingNotificationRequests().isEmpty else {
                    throw DeliveryError.failed("The reminder was not preserved after macOS denied notifications.")
                }
                throw DeliveryError.failed("macOS authorization is \(settings.authorizationStatus.rawValue). The in-app reminder survived, but delivery could not be checked.")
            }
            let pendingDaily = await center.pendingNotificationRequests().first { $0.identifier == ScheduledReminder.journalID }
            let dailyTrigger = pendingDaily?.trigger as? UNCalendarNotificationTrigger
            guard dailyTrigger?.dateComponents.hour == 23,
                  dailyTrigger?.dateComponents.minute == 59, dailyTrigger?.repeats == true else {
                throw DeliveryError.failed("The daily calendar request is missing.")
            }
            _ = await reminders.clearJournalReminder()
            let entry = UUID()
            let source = "Send the fictional draft Wednesday."
            try store.saveText(id: entry, text: source)
            _ = await reminders.confirm(entryID: entry, source: source, title: "Fictional draft",
                                        due: Date().addingTimeInterval(45))
            guard let task = reminders.tasks.first else {
                throw DeliveryError.failed("The confirmed task is missing.")
            }
            let earlier = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 8)
            guard await reminders.reschedule(task.id, to: earlier, title: "Revised fictional draft") else {
                throw DeliveryError.failed("The task could not be rescheduled.")
            }
            let id = ScheduledReminder.task(task.id, earlier).identifier
            let pending = await center.pendingNotificationRequests()
            let taskRequests = pending.filter { $0.identifier.hasPrefix(ScheduledReminder.taskPrefix) }
            guard taskRequests.count == 1, let request = taskRequests.first, request.identifier == id,
                  request.content.userInfo[ScheduledReminder.versionKey] as? Double == earlier.timeIntervalSince1970 else {
                throw DeliveryError.failed("macOS did not keep one updated request after the wording and time changed.")
            }
            try checkContent(request)
            let categories = await center.notificationCategories()
            let category = categories.first { $0.identifier == request.content.categoryIdentifier }
            guard category?.actions.map(\.identifier) == [ReminderAction.done, ReminderAction.snooze, ReminderAction.reschedule] else {
                throw DeliveryError.failed("The macOS action category is missing one or more configured buttons.")
            }
            await reminders.prepareToClose()
            return "macOS registered the repeating calendar request and one updated task request with three actions. Exiting before delivery."
        case "inspect":
            guard let task = reminders.tasks.first, task.title == "Revised fictional draft" else {
                throw DeliveryError.failed("The edited task did not survive app exit.")
            }
            let id = ScheduledReminder.task(task.id, task.due).identifier
            var posted: UNNotification?
            for _ in 0..<15 {
                posted = await center.deliveredNotifications().first { $0.request.identifier == id }
                if posted != nil { break }
                try await Task.sleep(for: .seconds(1))
            }
            guard let posted else {
                throw DeliveryError.failed("macOS did not report the notification in its delivered list after app exit.")
            }
            guard posted.date < launchedAt else {
                throw DeliveryError.failed("The notification did not arrive before the test app relaunched.")
            }
            try checkContent(posted.request)
            await reminders.done(task.id)
            for _ in 0..<8 {
                if await center.deliveredNotifications().contains(where: { $0.request.identifier == id }) == false {
                    return "macOS delivered a discreet local notification while the test app was closed. Completing its task removed the delivered notification."
                }
                try await Task.sleep(for: .milliseconds(250))
            }
            throw DeliveryError.failed("Completing the task did not remove the delivered macOS notification.")
        default:
            throw DeliveryError.failed("Unknown verification phase.")
        }
    }

    private func checkContent(_ request: UNNotificationRequest) throws {
        let content = request.content
        guard content.title == LabIdentity.displayName, content.body == "You have a reminder.",
              content.subtitle.isEmpty, content.attachments.isEmpty,
              Set(content.userInfo.keys) == [ScheduledReminder.versionKey] else {
            throw DeliveryError.failed("Notification content was not discreet.")
        }
    }
}

@main
struct ReminderDelivery {
    @MainActor
    static func main() {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let phase = CommandLine.arguments[2]
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = DeliveryApp(root: root, phase: phase, quiet: CommandLine.arguments.contains("--quiet"))
        app.delegate = delegate
        app.run()
        withExtendedLifetime(delegate) {}
    }
}
