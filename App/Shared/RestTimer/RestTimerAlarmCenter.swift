import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import SwiftUI

/// The loud alert of the rest timer through AlarmKit (iOS 26): an alarm of the system at the end of a
/// rest. Unlike a notification it rings in silent mode and through a Focus, and it rings until it is
/// stopped. It is used only while "Loud alert (alarm)" is on in Settings (off by default) and the user
/// allowed alarms for the app; the notification is the fallback in every other case.
///
/// - The alarm has a fixed date and no countdown of its own: the countdown on the Lock Screen stays
///   the app's Live Activity (`RestTimerLiveActivity`), the alarm adds only the alert at the end.
/// - The app keeps at most ONE alarm: scheduling removes every earlier one first.
/// - Stopping the alarm runs ``StopRestAlarmIntent``, which closes the "Rest over" message of that
///   rest.
/// - AlarmKit needs `NSAlarmKitUsageDescription` in the app's Info.plist and the user's permission;
///   it needs no entitlement, so it works with a free Apple ID.
///
/// `AlarmManager` is not `Sendable`: every call is made here, in functions that belong to no actor
/// and take and return plain values. The file is compiled into the app and into the widget extension (the
/// buttons of the Live Activity need it when the app's services are not available,
/// `RestTimerHeadless`).
enum RestTimerAlarmCenter {
    /// What the alarm carries besides its texts: nothing.
    struct Metadata: AlarmMetadata {}

    /// Whether the user allows the app to schedule alarms.
    enum Permission: Sendable {
        case notDetermined
        case allowed
        case denied
    }

    /// The words of the alert: "Rest over".
    /// - Parameter language: The language chosen inside the app; `nil`: as the iPhone.
    static func title(language: String?) -> LocalizedStringResource {
        var title = LocalizedStringResource("Rest over", comment: "Rest timer bar: the rest time has passed")
        if let language {
            title.locale = Locale(identifier: language)
        }
        return title
    }

    /// The permission as it is now. Never shows a prompt.
    static var permission: Permission {
        permission(for: AlarmManager.shared.authorizationState)
    }

    /// Asks the user (the system prompt, shown once) and returns the answer.
    static func requestPermission() async -> Permission {
        do {
            return permission(for: try await AlarmManager.shared.requestAuthorization())
        } catch {
            return permission
        }
    }

    /// Schedules the one alarm at `date`, replacing every earlier one.
    /// - Parameters:
    ///   - date: When the rest ends.
    ///   - title: The words of the alert ("Rest over").
    ///   - soundName: A sound file in the app bundle; `nil` for the system's alarm sound.
    /// - Returns: `true` when the system took the alarm.
    static func schedule(at date: Date, title: LocalizedStringResource, soundName: String?) async -> Bool {
        removeAll()
        guard permission == .allowed, date.timeIntervalSinceNow >= 1 else { return false }
        let attributes = AlarmAttributes<Metadata>(
            presentation: AlarmPresentation(alert: alert(title: title)),
            tintColor: .accentColor
        )
        let configuration = AlarmManager.AlarmConfiguration<Metadata>.alarm(
            schedule: .fixed(date),
            attributes: attributes,
            stopIntent: StopRestAlarmIntent(restEnd: StopRestAlarmIntent.text(for: date)),
            sound: soundName.map { AlertConfiguration.AlertSound.named($0) } ?? .default
        )
        do {
            _ = try await AlarmManager.shared.schedule(id: UUID(), configuration: configuration)
            return true
        } catch {
            // The limit of alarms, or the system refused: the caller uses the notification.
            return false
        }
    }

    /// Removes every alarm of the app; one that is ringing is stopped.
    static func removeAll() {
        let manager = AlarmManager.shared
        guard let alarms = try? manager.alarms else { return }
        for alarm in alarms {
            if alarm.state == .alerting {
                try? manager.stop(id: alarm.id)
            }
            try? manager.cancel(id: alarm.id)
        }
    }

    /// The alert of the alarm: its title and the system's own stop button.
    private static func alert(title: LocalizedStringResource) -> AlarmPresentation.Alert {
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(title: title)
        }
        // iOS 26.0 asks for the stop button.
        return AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(
                text: LocalizedStringResource("Done", comment: "Button: close a sheet or dismiss a message"),
                textColor: .white,
                systemImageName: "stop.circle"
            )
        )
    }

    private static func permission(for state: AlarmManager.AuthorizationState) -> Permission {
        switch state {
        case .notDetermined:
            .notDetermined
        case .authorized:
            .allowed
        case .denied:
            .denied
        @unknown default:
            .denied
        }
    }
}
