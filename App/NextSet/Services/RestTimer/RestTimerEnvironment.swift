import Foundation
import LiftCore
import LiftData
import UIKit

// What the rest timer needs from the system, as protocols: the notification at the end, the Live
// Activity and the feedback of the phone. `RestTimerController` talks only to these, so the unit tests
// run it with fakes and a test launch never asks for a permission or posts a notification.

/// Whether the app may show notifications.
enum RestTimerNotificationPermission: Equatable, Sendable {
    /// The user was never asked.
    case notDetermined
    /// Notifications are allowed.
    case allowed
    /// The user said no, or notifications are switched off in the system settings.
    case denied
}

/// The one "rest over" notification, as the controller asks for it.
struct RestTimerNotificationRequest: Equatable, Sendable {
    /// Seconds from now until the notification fires.
    var fireIn: TimeInterval
    /// The exercise the rest belongs to; empty when unknown.
    var exerciseName: String
    /// The sound of the notification (the "Sound" setting).
    var sound: RestSound
}

/// Schedules the notification that says "rest over" when the app is not in front.
@MainActor
protocol RestTimerNotifying: AnyObject {
    /// The permission as it is now.
    func permission() async -> RestTimerNotificationPermission
    /// Asks the user (the system prompt, shown once) and returns the answer.
    func requestPermission() async -> RestTimerNotificationPermission
    /// Schedules the notification, replacing the one that is pending.
    func schedule(_ request: RestTimerNotificationRequest) async
    /// Removes the pending notification and the one that was delivered.
    func cancel() async
}

/// Shows the rest on the Lock Screen and in the Dynamic Island.
@MainActor
protocol RestTimerActivityDriving: AnyObject {
    /// Whether the user allows Live Activities for the app.
    var isEnabled: Bool { get }
    /// Shows `content`: updates the activity that is on screen, or starts one when there is none and
    /// `mayStart` is `true` (only an app in the foreground may start one).
    func show(_ content: RestTimerAttributes.ContentState, staleDate: Date?, mayStart: Bool) async
    /// Ends the activity with `content` as its last state; the Lock Screen keeps it until `removeAfter`.
    func finish(_ content: RestTimerAttributes.ContentState, removeAfter: Date) async
    /// Removes the activity at once.
    func end() async
}

/// Whether the app may schedule alarms (AlarmKit), for the "Loud alert (alarm)" setting.
enum RestTimerAlarmPermission: Equatable, Sendable {
    /// The user was never asked.
    case notDetermined
    /// Alarms are allowed.
    case allowed
    /// The user said no, or alarms are switched off for the app in the system settings.
    case denied
}

/// The loud alert at the end of a rest: an alarm of the system that rings in silent mode and through
/// a Focus until it is stopped ("Loud alert (alarm)" in Settings, off by default).
@MainActor
protocol RestTimerAlarming: AnyObject {
    /// The permission as it is now.
    func permission() -> RestTimerAlarmPermission
    /// Asks the user (the system prompt, shown once) and returns the answer.
    func requestPermission() async -> RestTimerAlarmPermission
    /// Schedules the ONE alarm at `endDate`, replacing an earlier one.
    /// - Parameters:
    ///   - endDate: When the rest ends.
    ///   - exerciseName: The exercise the rest belongs to; empty when unknown.
    ///   - sound: The chosen sound; ``RestSound/silent`` leaves the alarm its system sound.
    /// - Returns: `true` when the alarm is scheduled; `false` when the system refused, so the caller
    ///   falls back to the notification.
    func schedule(at endDate: Date, exerciseName: String, sound: RestSound) async -> Bool
    /// Removes the alarm, also one that is ringing.
    func cancel() async
}

/// What the phone does when a rest ends while the app is in front.
@MainActor
protocol RestTimerFeedbackPlaying: AnyObject {
    /// The rest ended.
    /// - Parameters:
    ///   - exerciseName: The exercise the rest belonged to; empty when unknown.
    ///   - sound: The sound to play; ``RestSound/silent`` for none.
    ///   - ringsLikeAlarm: "Ring like an alarm" is on, so silent mode is not respected.
    ///   - haptic: Play the haptic (the "Haptics" setting).
    func restEnded(exerciseName: String, sound: RestSound, ringsLikeAlarm: Bool, haptic: Bool)
}

/// Everything outside the controller: the three services above, whether the app is in front and how to
/// wait.
@MainActor
struct RestTimerEnvironment {
    /// The notification at the end of the rest.
    var notifier: any RestTimerNotifying
    /// The Live Activity.
    var activity: any RestTimerActivityDriving
    /// The loud alert (an alarm of the system), used only while the setting is on.
    var alarm: any RestTimerAlarming
    /// Sound, haptic and the VoiceOver announcement at the end.
    var feedback: any RestTimerFeedbackPlaying
    /// `true` while the app is on screen (active or inactive), `false` in the background.
    var isAppInForeground: @MainActor () -> Bool
    /// Waits for the given number of seconds of real time; returns early when the task is cancelled.
    var sleep: @Sendable (TimeInterval) async -> Void
    /// How long "rest over" stays on screen before the timer is removed.
    var overMessageDuration: @MainActor () -> TimeInterval
    /// Whether the controller listens to the app's life cycle and to the buttons of the Live Activity.
    /// Off in unit tests, where several controllers exist at once.
    var connectsToSystem: Bool

    /// An environment that does nothing: no notification, no Live Activity, no sound. For unit tests,
    /// previews and test launches.
    static var inert: RestTimerEnvironment {
        RestTimerEnvironment(
            notifier: InertRestTimerNotifier(permission: .notDetermined),
            activity: InertRestTimerActivity(),
            alarm: InertRestTimerAlarm(permission: .allowed),
            feedback: InertRestTimerFeedback(),
            isAppInForeground: { true },
            sleep: Self.systemSleep,
            overMessageDuration: { RestTimerController.overMessageDuration },
            connectsToSystem: false
        )
    }

    /// The real thing: `UNUserNotificationCenter`, ActivityKit, sound and haptics.
    static var system: RestTimerEnvironment {
        RestTimerEnvironment(
            notifier: RestTimerSystemNotifier(),
            activity: RestTimerLiveActivityDriver(),
            alarm: RestTimerSystemAlarm(),
            feedback: RestTimerSystemFeedback(),
            isAppInForeground: { UIApplication.shared.applicationState != .background },
            sleep: Self.systemSleep,
            overMessageDuration: {
                UIAccessibility.isVoiceOverRunning
                    ? RestTimerController.voiceOverOverMessageDuration
                    : RestTimerController.overMessageDuration
            },
            connectsToSystem: true
        )
    }

    /// The environment of a launch.
    ///
    /// A normal launch gets ``system``. A test launch (`LaunchOptions.usesEphemeralData`) stays away
    /// from permission prompts and notifications and gets ``inert``, unless the UI test asks for more
    /// with `-uiTestingTimerAlerts`: `system` for the real services, `denied` for a notifier and an
    /// alarm that report that the user refused them.
    static func forLaunch(_ options: LaunchOptions = LaunchEnvironment.options) -> RestTimerEnvironment {
        guard options.usesEphemeralData else { return .system }
        switch options.timerAlerts {
        case .system:
            return .system
        case .denied:
            var environment = RestTimerEnvironment.inert
            environment.notifier = InertRestTimerNotifier(permission: .denied)
            environment.alarm = InertRestTimerAlarm(permission: .denied)
            return environment
        case nil:
            return .inert
        }
    }

    /// `Task.sleep`, ignoring cancellation (the caller checks it).
    static let systemSleep: @Sendable (TimeInterval) async -> Void = { seconds in
        try? await Task.sleep(for: .seconds(max(0, seconds)))
    }
}

/// A notifier that schedules nothing and reports a fixed permission.
@MainActor
final class InertRestTimerNotifier: RestTimerNotifying {
    private let fixedPermission: RestTimerNotificationPermission

    /// Creates the notifier.
    /// - Parameter permission: What ``permission()`` and ``requestPermission()`` report.
    init(permission: RestTimerNotificationPermission) {
        fixedPermission = permission
    }

    func permission() async -> RestTimerNotificationPermission { fixedPermission }
    func requestPermission() async -> RestTimerNotificationPermission { fixedPermission }
    func schedule(_ request: RestTimerNotificationRequest) async {}
    func cancel() async {}
}

/// An alarm that never rings and reports a fixed permission.
@MainActor
final class InertRestTimerAlarm: RestTimerAlarming {
    private let fixedPermission: RestTimerAlarmPermission

    /// Creates the alarm.
    /// - Parameter permission: What ``permission()`` and ``requestPermission()`` report.
    init(permission: RestTimerAlarmPermission) {
        fixedPermission = permission
    }

    func permission() -> RestTimerAlarmPermission { fixedPermission }
    func requestPermission() async -> RestTimerAlarmPermission { fixedPermission }
    func schedule(at endDate: Date, exerciseName: String, sound: RestSound) async -> Bool { fixedPermission == .allowed }
    func cancel() async {}
}

/// A Live Activity driver that shows nothing.
@MainActor
final class InertRestTimerActivity: RestTimerActivityDriving {
    /// Creates the driver.
    init() {}

    var isEnabled: Bool { true }
    func show(_ content: RestTimerAttributes.ContentState, staleDate: Date?, mayStart: Bool) async {}
    func finish(_ content: RestTimerAttributes.ContentState, removeAfter: Date) async {}
    func end() async {}
}

/// Feedback that plays nothing.
@MainActor
final class InertRestTimerFeedback: RestTimerFeedbackPlaying {
    /// Creates the feedback.
    init() {}

    func restEnded(exerciseName: String, sound: RestSound, ringsLikeAlarm: Bool, haptic: Bool) {}
}
