import Foundation
import UserNotifications

/// One reminder as the notification centre gets it: the words and the wall-clock time.
struct ReminderRequest: Equatable, Sendable {
    let identifier: String
    let title: String
    let body: String
    let year: Int
    let month: Int
    let day: Int
    let hour: Int
    let minute: Int
}

/// What the reminders need from the notification centre. The product uses ``SystemReminderCenter``; tests
/// use ``MemoryReminderCenter``, which never asks for a permission and posts nothing.
@MainActor
protocol ReminderCenter: AnyObject {
    func permission() async -> RestTimerNotificationPermission
    /// Shows the system's question when it was never answered.
    func requestPermission() async -> RestTimerNotificationPermission
    /// The identifiers of all pending requests of the app.
    func pendingIdentifiers() async -> [String]
    /// Adds a request; one with the same identifier is replaced.
    func add(_ request: ReminderRequest) async
    func removePending(_ identifiers: [String])
    /// The identifiers of the notifications that are in Notification Centre.
    func deliveredIdentifiers() async -> [String]
    func removeDelivered(_ identifiers: [String])
}

/// The real notification centre.
@MainActor
final class SystemReminderCenter: ReminderCenter {
    /// Under UI tests only: the first request added fires after these seconds instead of at its time, so that
    /// a test can tap it.
    private var soon: TimeInterval?
    /// The request chosen for that, and when it fires. A refresh adds it again (the app leaves the
    /// foreground right after), which must not put it back to its own time.
    private var chosen: (identifier: String, fires: Date)?

    init(soon: TimeInterval? = nil) {
        self.soon = soon
    }

    func permission() async -> RestTimerNotificationPermission {
        await RestTimerSystemNotifier().permission()
    }

    func requestPermission() async -> RestTimerNotificationPermission {
        await RestTimerSystemNotifier().requestPermission()
    }

    func pendingIdentifiers() async -> [String] {
        await Self.pending()
    }

    func add(_ request: ReminderRequest) async {
        if let delay = soon {
            soon = nil
            chosen = (request.identifier, Date().addingTimeInterval(delay))
        }
        guard let chosen, chosen.identifier == request.identifier else {
            await Self.add(request, after: nil)
            return
        }
        let left = chosen.fires.timeIntervalSinceNow
        if left >= 1 {
            await Self.add(request, after: left)
        }
    }

    func removePending(_ identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func deliveredIdentifiers() async -> [String] {
        await Self.delivered()
    }

    func removeDelivered(_ identifiers: [String]) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    // The centre's values are not `Sendable`: these helpers take and return plain values.

    private nonisolated static func pending() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    private nonisolated static func delivered() async -> [String] {
        await UNUserNotificationCenter.current().deliveredNotifications().map { $0.request.identifier }
    }

    private nonisolated static func add(_ reminder: ReminderRequest, after delay: TimeInterval?) async {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.threadIdentifier = "reminder"
        let trigger: UNNotificationTrigger
        if let delay {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        } else {
            // No time zone: the reminder comes at this time of day wherever the phone is.
            var components = DateComponents()
            components.calendar = Calendar(identifier: .gregorian)
            components.year = reminder.year
            components.month = reminder.month
            components.day = reminder.day
            components.hour = reminder.hour
            components.minute = reminder.minute
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        }
        let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            // Not allowed or not possible: there is no reminder, and the next refresh tries again.
        }
    }
}

/// A notification centre that only remembers: for unit tests, UI tests and previews.
@MainActor
final class MemoryReminderCenter: ReminderCenter {
    /// What a question would be answered with.
    var answer: RestTimerNotificationPermission
    private(set) var current: RestTimerNotificationPermission
    /// How often the system's question would have been shown.
    private(set) var questions = 0
    private(set) var pending: [String: ReminderRequest] = [:]
    /// Identifiers in Notification Centre.
    var delivered: [String] = []
    /// Pending requests that are not reminders, like the rest timer's.
    var others: [String] = []

    init(answer: RestTimerNotificationPermission = .allowed, current: RestTimerNotificationPermission = .notDetermined) {
        self.answer = answer
        self.current = current
    }

    /// The person changed it in iPhone Settings.
    func setPermission(_ permission: RestTimerNotificationPermission) {
        current = permission
    }

    func permission() async -> RestTimerNotificationPermission { current }

    func requestPermission() async -> RestTimerNotificationPermission {
        if current == .notDetermined {
            questions += 1
            current = answer
        }
        return current
    }

    func pendingIdentifiers() async -> [String] { others + pending.keys.sorted() }

    func add(_ request: ReminderRequest) async {
        pending[request.identifier] = request
    }

    func removePending(_ identifiers: [String]) {
        for identifier in identifiers {
            pending[identifier] = nil
            others.removeAll { $0 == identifier }
        }
    }

    func deliveredIdentifiers() async -> [String] { delivered }

    func removeDelivered(_ identifiers: [String]) {
        delivered.removeAll { identifiers.contains($0) }
    }
}

extension LaunchOptions {
    /// The notification centre of the reminders for this launch: a test launch posts nothing and asks
    /// nothing unless it says so.
    @MainActor
    func makeReminderCenter() -> any ReminderCenter {
        guard usesEphemeralData else { return SystemReminderCenter() }
        switch reminderAlerts {
        case .system: return SystemReminderCenter()
        case .soon: return SystemReminderCenter(soon: 15)
        case .later: return SystemReminderCenter(soon: 45)
        case .denied: return MemoryReminderCenter(answer: .denied)
        case nil: return MemoryReminderCenter()
        }
    }
}
