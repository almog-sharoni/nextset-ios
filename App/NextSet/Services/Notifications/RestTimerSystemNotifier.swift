import Foundation
import LiftData
import UserNotifications

/// The "rest over" notification through `UNUserNotificationCenter`.
///
/// - There is one request (`RestTimerNotificationCenter.identifier`); scheduling again replaces it.
/// - The app sets no notification-centre delegate, so the system shows nothing while the app is in the
///   foreground: there the app plays its own sound and haptic (`RestTimerSystemFeedback`), and the two
///   never happen together.
/// - Nothing here asks for the permission by itself: `RestTimerController` calls
///   ``requestPermission()`` the first time a rest starts.
///
/// The centre and its values are not `Sendable`, so every call is made in a `nonisolated` helper that
/// takes and returns plain values.
@MainActor
final class RestTimerSystemNotifier: RestTimerNotifying {
    /// Creates the notifier.
    init() {}

    func permission() async -> RestTimerNotificationPermission {
        await Self.currentPermission()
    }

    func requestPermission() async -> RestTimerNotificationPermission {
        await Self.askForPermission()
    }

    func schedule(_ request: RestTimerNotificationRequest) async {
        guard request.fireIn >= 1 else {
            // Too close to post: the foreground feedback or nothing at all.
            RestTimerNotificationCenter.removePending()
            return
        }
        let words = Self.words(for: request)
        await Self.add(title: words.title, body: words.body, sound: request.sound, fireIn: request.fireIn)
    }

    /// The words of the notification, in the language the app is shown in.
    static func words(for request: RestTimerNotificationRequest) -> (title: String, body: String) {
        let title = String(
            localized: "Rest over", bundle: .appLanguage,
            comment: "Rest timer bar: the rest time has passed"
        )
        let body = request.exerciseName.isEmpty
            ? String(localized: "Time for the next set", bundle: .appLanguage, comment: "Text of the notification at the end of a rest when the exercise is not known")
            : request.exerciseName
        return (title, body)
    }

    func cancel() async {
        RestTimerNotificationCenter.removePending()
        RestTimerNotificationCenter.removeDelivered()
    }

    // MARK: System calls

    private nonisolated static func currentPermission() async -> RestTimerNotificationPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return permission(for: settings.authorizationStatus)
    }

    private nonisolated static func askForPermission() async -> RestTimerNotificationPermission {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            return granted ? .allowed : .denied
        } catch {
            return await currentPermission()
        }
    }

    private nonisolated static func add(title: String, body: String, sound: RestSound, fireIn: TimeInterval) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = UNNotificationSound(named: UNNotificationSoundName(soundName(for: sound)))
        content.threadIdentifier = RestTimerNotificationCenter.threadIdentifier
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fireIn), repeats: false)
        let request = UNNotificationRequest(
            identifier: RestTimerNotificationCenter.identifier,
            content: content,
            trigger: trigger
        )
        let center = UNUserNotificationCenter.current()
        // The delivered "rest over" of the rest before this one is out of date now.
        center.removeDeliveredNotifications(withIdentifiers: [RestTimerNotificationCenter.identifier])
        do {
            try await center.add(request)
        } catch {
            // Not allowed or not possible: the timer works without the notification.
        }
    }

    /// The file of silence in the app bundle.
    nonisolated static let silentSoundName = "RestSilence.wav"

    /// The name of the notification's sound file. With "None" it is a silent file and not no sound at
    /// all: a notification without a sound does not vibrate on a locked phone.
    nonisolated static func soundName(for sound: RestSound) -> String {
        sound.fileName ?? silentSoundName
    }

    /// Maps the system's status to the three cases the app tells apart.
    nonisolated static func permission(for status: UNAuthorizationStatus) -> RestTimerNotificationPermission {
        switch status {
        case .notDetermined:
            .notDetermined
        case .denied:
            .denied
        case .authorized, .provisional, .ephemeral:
            .allowed
        @unknown default:
            .denied
        }
    }
}
