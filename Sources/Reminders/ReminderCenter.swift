import Combine
import Foundation
import UserNotifications

enum ScheduledReminder: Equatable, Sendable {
    case task(UUID, Date)
    case journal(JournalReminderTime)

    #if HUSHMIND_LAB
    static let namespace = Bundle.main.bundleIdentifier == LabIdentity.qaBundleID ? "hushmind.lab.qa" : "hushmind.lab"
    #else
    static let namespace = "hushmind"
    #endif
    static let taskPrefix = namespace + ".task."
    static let journalID = namespace + ".journal.daily"
    static let taskCategory = namespace + ".task"
    static let journalCategory = namespace + ".journal"
    static let versionKey = "due"

    var identifier: String {
        switch self {
        case .task(let id, _): Self.taskPrefix + id.uuidString
        case .journal: Self.journalID
        }
    }

    static func owns(_ identifier: String) -> Bool {
        identifier == journalID || identifier.hasPrefix(taskPrefix)
    }
}

struct ReminderRequest {
    let identifier: String
    let value: ScheduledReminder?
}

enum ReminderAuthorization: Sendable {
    case undecided, allowed, alertsOff, denied
}

@MainActor
protocol ReminderNotifications {
    func authorization() async -> ReminderAuthorization
    func requestAuthorization() async throws
    func pending() async -> [ReminderRequest]
    func delivered() async -> [ReminderRequest]
    func removePending(_ ids: [String])
    func removeDelivered(_ ids: [String])
    func add(_ reminder: ScheduledReminder) async throws
}

@MainActor
private struct MacReminderNotifications: ReminderNotifications {
    private var center: UNUserNotificationCenter { .current() }

    func authorization() async -> ReminderAuthorization {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .undecided
        case .denied: return .denied
        case .authorized, .provisional, .ephemeral:
            return settings.alertSetting == .disabled ? .alertsOff : .allowed
        @unknown default: return .denied
        }
    }

    func requestAuthorization() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
    }

    func pending() async -> [ReminderRequest] {
        await center.pendingNotificationRequests().map(Self.decode)
    }

    func delivered() async -> [ReminderRequest] {
        await center.deliveredNotifications().map { Self.decode($0.request) }
    }

    func removePending(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func removeDelivered(_ ids: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func add(_ reminder: ScheduledReminder) async throws {
        let content = UNMutableNotificationContent()
        #if HUSHMIND_LAB
        content.title = LabIdentity.displayName
        #else
        content.title = "Hushmind"
        #endif
        content.sound = .default
        let trigger: UNNotificationTrigger
        switch reminder {
        case .task(_, let due):
            let remaining = due.timeIntervalSinceNow
            guard remaining > 0 else { return }
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, remaining), repeats: false)
            content.categoryIdentifier = ScheduledReminder.taskCategory
            content.body = "You have a reminder."
            content.userInfo = [ScheduledReminder.versionKey: due.timeIntervalSince1970]
        case .journal(let time):
            trigger = UNCalendarNotificationTrigger(dateMatching: time.components, repeats: true)
            content.categoryIdentifier = ScheduledReminder.journalCategory
            content.body = "It’s time to journal."
        }
        try await center.add(UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger))
    }

    private static func decode(_ request: UNNotificationRequest) -> ReminderRequest {
        let id = request.identifier
        var value: ScheduledReminder?
        if request.content.categoryIdentifier == ScheduledReminder.taskCategory,
           id.hasPrefix(ScheduledReminder.taskPrefix),
           let task = UUID(uuidString: String(id.dropFirst(ScheduledReminder.taskPrefix.count))),
           let timestamp = request.content.userInfo[ScheduledReminder.versionKey] as? Double,
           timestamp.isFinite {
            value = .task(task, Date(timeIntervalSince1970: timestamp))
        } else if request.content.categoryIdentifier == ScheduledReminder.journalCategory,
                  id == ScheduledReminder.journalID,
                  let trigger = request.trigger as? UNCalendarNotificationTrigger,
                  trigger.repeats, let hour = trigger.dateComponents.hour,
                  let minute = trigger.dateComponents.minute,
                  let time = JournalReminderTime(hour: hour, minute: minute) {
            value = .journal(time)
        }
        return ReminderRequest(identifier: id, value: value)
    }
}

@MainActor
final class ReminderCenter: NSObject, ObservableObject {
    @Published private(set) var tasks: [JournalTask] = []
    @Published private(set) var journalTime: DateComponents?
    @Published private(set) var notice: String?
    @Published var requestedSource: UUID?
    @Published var requestedReschedule: UUID?
    var requestedSourceQuote: String?
    #if HUSHMIND_LAB
    let weekly = WeeklyCenter()
    private func openWeekly(_ token: UUID) {
        openJournal?()
        weekly.refresh(open: token)
    }
    #endif
    var openJournal: (() -> Void)?

    private let notifications: any ReminderNotifications
    private var store: JournalStore?
    private var waitingActions: [ReminderAction] = []
    private var reconciler: Task<Void, Never>?
    private var refreshNeeded = false
    private var localProblem: String?
    private var systemProblem: String?

    override init() {
        notifications = MacReminderNotifications()
        super.init()
    }

    init(notifications: any ReminderNotifications) {
        self.notifications = notifications
        super.init()
    }

    func installNotificationHandler() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(identifier: ScheduledReminder.taskCategory, actions: [
                UNNotificationAction(identifier: ReminderAction.done, title: "Done", options: []),
                UNNotificationAction(identifier: ReminderAction.snooze, title: "Snooze 10 Minutes", options: []),
                UNNotificationAction(identifier: ReminderAction.reschedule, title: "Reschedule", options: [.foreground])
            ], intentIdentifiers: []),
            UNNotificationCategory(identifier: ScheduledReminder.journalCategory, actions: [], intentIdentifiers: [])
        ])
    }

    func attach(store: JournalStore) {
        self.store = store
        #if HUSHMIND_LAB
        if notifications is MacReminderNotifications { weekly.attach(store) }
        #endif
        let actions = waitingActions
        waitingActions.removeAll()
        for action in actions { apply(action, to: store) }
        queueRefresh()
    }

    func detach() {
        store = nil
        tasks = []
        journalTime = nil
        requestedSource = nil
        requestedSourceQuote = nil
        requestedReschedule = nil
        localProblem = nil
        systemProblem = nil
        notice = nil
    }

    func prepareToClose() async {
        await refresh()
        #if HUSHMIND_LAB
        await weekly.stop()
        #endif
        detach()
    }

    @discardableResult
    func confirm(entryID: UUID? = nil, source: String = "", title: String, due: Date) async -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, entryID == nil || !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            report("Enter a task title and source before confirming.")
            return false
        }
        guard validate(due), let store = attachedStore() else { return false }
        do {
            guard try store.insertReminder(entryID: entryID, source: source, title: title, due: due) else {
                report("This source already has a confirmed reminder.")
                return false
            }
            report(nil)
            await askForNotifications(ifAttachedTo: store)
            await refresh()
            return true
        } catch {
            report("Hushmind couldn’t confirm this reminder. Check that the entry is available for review.")
            return false
        }
    }

    func rename(_ id: UUID, title: String) async {
        guard let store = attachedStore() else { return }
        do {
            try await Task.detached { try store.renameTask(id, title: title) }.value
            await refresh()
        } catch { report("Couldn’t change the task title.") }
    }

    func cancel(_ id: UUID) async {
        guard let store = attachedStore() else { return }
        do {
            _ = try await Task.detached { try store.cancelReminder(id: id) }.value
            await refresh()
        } catch { report("Couldn’t remove this task.") }
    }

    func enableAlerts() async {
        guard let store = attachedStore() else { return }
        await askForNotifications(ifAttachedTo: store)
        await refresh()
    }

    @Published private(set) var canRequestAlerts = false

    func done(_ id: UUID) async {
        guard let store = attachedStore() else { return }
        do {
            _ = try store.finishReminder(id: id)
            report(nil)
            await refresh()
        } catch {
            report("Hushmind couldn’t mark this task done.")
        }
    }

    func snooze(_ id: UUID) async {
        await reschedule(id, to: Date().addingTimeInterval(600))
    }

    @discardableResult
    func reschedule(_ id: UUID, to due: Date, title: String? = nil) async -> Bool {
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard title?.isEmpty != true else {
            report("Enter a task title before rescheduling.")
            return false
        }
        guard validate(due), let store = attachedStore() else { return false }
        do {
            guard try store.moveReminder(id: id, to: due, title: title) else {
                report("This task is no longer open.")
                return false
            }
            report(nil)
            await refresh()
            return true
        } catch {
            report("Hushmind couldn’t reschedule this task.")
            return false
        }
    }

    @discardableResult
    func setJournalReminder(hour: Int, minute: Int) async -> Bool {
        guard let time = JournalReminderTime(hour: hour, minute: minute) else {
            report("Choose a valid time for the daily reminder.")
            return false
        }
        return await saveJournalReminder(time)
    }

    @discardableResult
    func clearJournalReminder() async -> Bool {
        await saveJournalReminder(nil)
    }

    func refresh() async {
        queueRefresh()
        await reconciler?.value
    }

    private func saveJournalReminder(_ time: JournalReminderTime?) async -> Bool {
        guard let store = attachedStore() else { return false }
        do {
            try store.saveJournalReminder(time)
            report(nil)
            if time != nil { await askForNotifications(ifAttachedTo: store) }
            await refresh()
            return true
        } catch {
            report("Hushmind couldn’t update the daily reminder.")
            return false
        }
    }

    private func askForNotifications(ifAttachedTo store: JournalStore) async {
        guard await notifications.authorization() == .undecided, self.store === store else { return }
        do {
            try await notifications.requestAuthorization()
        } catch {
            if self.store === store {
                report("Hushmind couldn’t request notifications. Check Notifications in System Settings.")
            }
        }
    }

    private func attachedStore() -> JournalStore? {
        if store == nil { report("Open the journal to change reminders.") }
        return store
    }

    private func validate(_ due: Date) -> Bool {
        guard due.timeIntervalSince1970.isFinite && due > Date() else {
            report("Choose a reminder time in the future.")
            return false
        }
        return true
    }

    private func report(_ problem: String?) {
        localProblem = problem
        notice = localProblem ?? systemProblem
    }

    private func queueRefresh() {
        guard store != nil else { return }
        refreshNeeded = true
        guard reconciler == nil else { return }
        reconciler = Task { [weak self] in
            guard let self else { return }
            while refreshNeeded, let store {
                refreshNeeded = false
                await reconcile(store)
            }
            reconciler = nil
        }
    }

    private func reconcile(_ store: JournalStore) async {
        let state: ReminderState
        do {
            state = try await Task.detached(priority: .utility) { try store.reminderState() }.value
            guard self.store === store, !refreshNeeded else { return }
        } catch {
            report("Hushmind couldn’t read saved reminders.")
            return
        }
        tasks = state.tasks
        journalTime = state.journalTime?.components

        let authorization = await notifications.authorization()
        let pending = await notifications.pending()
        let delivered = await notifications.delivered()
        guard self.store === store, !refreshNeeded else { return }

        let now = Date()
        var current: [String: ScheduledReminder] = [:]
        var future: [ScheduledReminder] = []
        if let time = state.journalTime {
            let reminder = ScheduledReminder.journal(time)
            current[reminder.identifier] = reminder
            future.append(reminder)
        }
        for task in state.tasks where !task.isDone && task.alert && task.dueKind == "time" {
            let reminder = ScheduledReminder.task(task.id, task.due)
            current[reminder.identifier] = reminder
            if task.due > now { future.append(reminder) }
        }

        let expected = Set(future.map(\.identifier))
        let obsoletePending = pending.filter {
            ScheduledReminder.owns($0.identifier) &&
                (!expected.contains($0.identifier) || $0.value != current[$0.identifier])
        }.map(\.identifier)
        let obsoleteDelivered = delivered.filter {
            ScheduledReminder.owns($0.identifier) &&
                ($0.value == nil || $0.value != current[$0.identifier])
        }.map(\.identifier)
        if !obsoletePending.isEmpty { notifications.removePending(obsoletePending) }
        if !obsoleteDelivered.isEmpty { notifications.removeDelivered(obsoleteDelivered) }

        var problem: String?
        if !future.isEmpty {
            switch authorization {
            case .undecided, .denied:
                problem = "Reminders are saved. Allow Hushmind notifications in System Settings to receive alerts."
            case .alertsOff:
                problem = "Hushmind banners are off. Check Notifications in System Settings."
            case .allowed:
                break
            }
        }
        if authorization == .allowed || authorization == .alertsOff {
            let existing = Set(pending.filter { $0.value != nil && $0.value == current[$0.identifier] }.map(\.identifier))
            for reminder in future where !existing.contains(reminder.identifier) {
                guard self.store === store, !refreshNeeded else { return }
                do {
                    try await notifications.add(reminder)
                } catch {
                    problem = "Reminders are saved. Hushmind couldn’t schedule all alerts and will retry when the app becomes active."
                }
            }
        }
        guard self.store === store, !refreshNeeded else { return }
        canRequestAlerts = !future.isEmpty && authorization == .undecided
        systemProblem = problem
        notice = localProblem ?? systemProblem
    }

    func receive(_ action: ReminderAction) {
        guard let store else {
            waitingActions.append(action)
            return
        }
        apply(action, to: store)
        queueRefresh()
    }

    private func apply(_ action: ReminderAction, to store: JournalStore) {
        do {
            if action.request == ScheduledReminder.journalID {
                guard action.action == UNNotificationDefaultActionIdentifier,
                      try store.reminderState().journalTime != nil else { return }
                openJournal?()
                return
            }
            guard action.request.hasPrefix(ScheduledReminder.taskPrefix),
                  let id = UUID(uuidString: String(action.request.dropFirst(ScheduledReminder.taskPrefix.count))),
                  let task = try store.reminderTask(id), !task.isDone, task.alert, task.dueKind == "time",
                  task.due.timeIntervalSince1970 == action.timestamp else { return }
            report(nil)
            switch action.action {
            case ReminderAction.done:
                _ = try store.finishReminder(id: id)
            case ReminderAction.snooze:
                _ = try store.moveReminder(id: id, to: Date().addingTimeInterval(600))
            case ReminderAction.reschedule:
                requestedReschedule = task.id
                openJournal?()
            case UNNotificationDefaultActionIdentifier:
                if let entryID = task.entryID {
                    requestedSourceQuote = task.source
                    requestedSource = entryID
                } else {
                    requestedReschedule = task.id
                }
                openJournal?()
            default:
                break
            }
        } catch {
            report("Hushmind couldn’t update this reminder from Notification Center.")
        }
    }
}

struct ReminderAction: Sendable {
    static let done = ScheduledReminder.namespace + ".task.done"
    static let snooze = ScheduledReminder.namespace + ".task.snooze"
    static let reschedule = ScheduledReminder.namespace + ".task.reschedule"

    let action: String
    let request: String
    let timestamp: Double?
}

extension ReminderCenter: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        #if HUSHMIND_LAB
        if request.identifier == WeeklyCenter.identifier,
           response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let raw = request.content.userInfo["ticket"] as? String, let token = UUID(uuidString: raw) {
            await openWeekly(token)
            return
        }
        #endif
        guard ScheduledReminder.owns(request.identifier) else { return }
        let action = ReminderAction(action: response.actionIdentifier, request: request.identifier,
                                    timestamp: request.content.userInfo[ScheduledReminder.versionKey] as? Double)
        await receive(action)
    }
}

#if HUSHMIND_LAB
import AppKit

@MainActor
final class WeeklyCenter: ObservableObject {
    nonisolated static let identifier = ScheduledReminder.namespace + ".weekly"
    @Published private(set) var options = WeeklyOptions()
    @Published private(set) var notice: String?
    @Published private(set) var saving = false
    @Published var reflection: String?
    private var store: JournalStore?
    private var subscriptions = Set<AnyCancellable>()
    private var timer: Timer?
    private var worker: Task<Void, Never>?
    private var dirty = false
    private var pendingSend: UUID?
    private var opening: UUID?
    private let transport = MacReminderNotifications()

    func attach(_ store: JournalStore) {
        self.store = store
        NotificationCenter.default.publisher(for: .journalCommitted, object: store)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, options.enabled else { return }
                refresh()
            }.store(in: &subscriptions)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
            .merge(with: NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange))
            .merge(with: NotificationCenter.default.publisher(for: .NSCalendarDayChanged))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        refresh()
    }

    func stop() async {
        subscriptions.removeAll()
        while saving { try? await Task.sleep(for: .milliseconds(20)) }
        if options.enabled { refresh() }
        await worker?.value
        timer?.invalidate()
        reflection = nil
        store = nil
    }

    func configure(_ value: WeeklyOptions) {
        guard let store, !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                if value.enabled, !options.enabled, await transport.authorization() == .undecided {
                    try await transport.requestAuthorization()
                }
                try await Task.detached { try store.setWeekly(value) }.value
                refresh()
            } catch { notice = "Couldn’t save weekly encouragement settings." }
        }
    }

    func refresh(open token: UUID? = nil) {
        if let token { opening = token }
        guard let store else { return }
        dirty = true
        guard worker == nil else { return }
        worker = Task {
            defer { worker = nil }
            while dirty {
                dirty = false
                let token = opening
                let allowed = await transport.authorization() == .allowed
                do {
                    let update = try await Task.detached(priority: .utility) {
                        try store.weeklyUpdate(allowed: allowed, opening: token)
                    }.value
                    options = update.options
                    notice = options.enabled && !allowed ? "Allow alerts in System Settings → Notifications to receive check-ins." : nil
                    schedule()
                    if update.deferred {
                        reflection = nil
                        continue
                    }
                    if update.send { pendingSend = update.token }
                    if update.token == nil {
                        clear()
                    } else if let id = pendingSend, id == update.token {
                        guard await transport.authorization() == .allowed, !dirty else {
                            dirty = true
                            continue
                        }
                        pendingSend = nil
                        guard WeeklyPolicy(optedIn: true).permits(Date(), calendar: .current, history: WeeklyHistory()) else { continue }
                        let content = UNMutableNotificationContent()
                        content.title = LabIdentity.displayName
                        content.body = WeeklyNotice().body
                        content.userInfo = ["ticket": id.uuidString]
                        try await UNUserNotificationCenter.current().add(
                            UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
                    }
                    if let token, token == opening, !dirty {
                        opening = nil
                        reflection = update.reflection
                    }
                } catch {
                    clear()
                    opening = nil
                    notice = "Weekly encouragement is unavailable."
                }
            }
        }
    }

    private func clear() {
        pendingSend = nil
        reflection = nil
        transport.removePending([Self.identifier])
        transport.removeDelivered([Self.identifier])
    }

    private func schedule() {
        timer?.invalidate()
        guard options.enabled, let next = Calendar.current.nextDate(after: Date(),
            matching: DateComponents(hour: WeeklyPolicy().quietEnd, minute: 0), matchingPolicy: .nextTime) else { return }
        let alarm = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(alarm, forMode: .common)
        timer = alarm
    }
}
#endif
