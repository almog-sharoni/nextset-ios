import Foundation
import UserNotifications

/// The local notification that says "rest over": its identifier and the operations that need no text.
///
/// There is at most ONE pending request with ``identifier``: adding a request with the same identifier
/// replaces the earlier one. The app writes the request (`RestTimerSystemNotifier`, which also owns the
/// permission); this type only removes or moves it, which is all the buttons of the Live Activity need
/// when the app's own services are not available (``RestTimerHeadless``).
enum RestTimerNotificationCenter {
    /// The identifier of the one "rest over" notification.
    static let identifier = "nextset.restTimer.end"

    /// The thread the notification is grouped under in Notification Centre.
    static let threadIdentifier = "nextset.restTimer"

    /// Removes the notification that has not fired yet.
    static func removePending() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    /// Removes the notification from Notification Centre after it fired.
    static func removeDelivered() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    /// Moves the pending notification so that it fires `seconds` from now, with the text and the sound
    /// it already has. Does nothing when no notification is pending (none was allowed, or it fired).
    /// - Returns: `true` when a request was moved.
    @discardableResult
    static func movePending(toFireIn seconds: TimeInterval) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard let current = pending.first(where: { $0.identifier == identifier }) else { return false }
        guard seconds >= 1 else {
            removePending()
            return false
        }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: current.content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}
