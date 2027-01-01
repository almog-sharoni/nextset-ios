import LiftCore
import Observation
import UserNotifications

/// Takes the tap on a reminder. It has no `willPresent` method on purpose: as without a delegate, the
/// system shows nothing while the app is in front (D-300).
@MainActor
@Observable
final class ReminderTapHandler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderTapHandler()

    /// A tapped reminder that the app has not opened yet: it also waits here during a cold start.
    var tapped: ReminderKind?

    /// Call before the app has finished launching, or the tap that launched it is lost.
    func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// Where a tap on the notification with this identifier leads; `nil` for another notification.
    static func link(for kind: ReminderKind) -> DeepLink {
        switch kind {
        case .training: .tab(.today)
        case .weighIn: .weighIn
        }
    }

    func take(_ identifier: String) {
        if let kind = PlannedReminder.kind(ofIdentifier: identifier) {
            tapped = kind
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        if Thread.isMainThread {
            MainActor.assumeIsolated { take(identifier) }
        } else {
            DispatchQueue.main.async { self.take(identifier) }
        }
        completionHandler()
    }
}
