import SwiftUI
import UIKit

/// Rows of the rest timer for the Settings screen:
///
/// - the switch "Loud alert (alarm)" (off by default): the end of a rest rings as an alarm of the
///   system, also in silent mode and through a Focus. Switching it on asks for the permission to
///   schedule alarms;
/// - hints that say when the rest timer cannot reach the user outside the app: notifications
///   refused, Live Activities switched off, or alarms not allowed while the loud alert is on. Each
///   hint says what is missing and the button below opens the system settings of the app. No hint is
///   drawn while all is well.
///
/// Put it into a `Section` of the settings `Form`, after the "Timer sound" toggle:
///
/// ```swift
/// Toggle(isOn: $settings.timerSoundOn) { … }
/// RestTimerSettingsRows()
/// ```
///
/// The values come from `services.restTimer` (`notificationPermission`, `liveActivitiesEnabled`,
/// `isLoudAlertOn`, `alarmPermission`), which looks them up at launch, whenever the app comes to the
/// front and at every rest. The timer inside the app works in every case.
///
/// Identifiers for UI tests: `settings.timerLoudAlert` (the switch), `settings.timerNotificationsOff`,
/// `settings.timerLiveActivitiesOff`, `settings.timerAlarmsOff`, `settings.timerAlerts.openSettings`.
struct RestTimerSettingsRows: View {
    @Environment(AppServices.self) private var services
    @Environment(\.openURL) private var openURL

    /// Creates the rows of `services.restTimer`.
    init() {}

    var body: some View {
        let notificationsOff = services.restTimer.notificationPermission == .denied
        let activitiesOff = !services.restTimer.liveActivitiesEnabled
        let alarmsOff = services.restTimer.isLoudAlertOn && services.restTimer.alarmPermission == .denied
        loudAlertSwitch
        if alarmsOff {
            hint(
                title: Text("Alarms are not allowed", comment: "Settings: hint that the app may not schedule alarms"),
                message: Text(
                    "Until alarms are allowed for the app, the end of a rest uses the normal notification.",
                    comment: "Settings: what it means for the loud alert of the rest timer that alarms are not allowed"
                ),
                symbol: "alarm"
            )
            .accessibilityIdentifier("settings.timerAlarmsOff")
        }
        if notificationsOff {
            hint(
                title: Text("Notifications are off", comment: "Settings: hint that the app may not show notifications"),
                message: Text(
                    "While the app is in the background, you get no alert when a rest is over.",
                    comment: "Settings: what it means for the rest timer that notifications are off"
                ),
                symbol: "bell.slash"
            )
            .accessibilityIdentifier("settings.timerNotificationsOff")
        }
        if activitiesOff {
            hint(
                title: Text("Live Activities are off", comment: "Settings: hint that Live Activities are switched off for the app"),
                message: Text(
                    "The rest timer is not shown on the Lock Screen.",
                    comment: "Settings: what it means for the rest timer that Live Activities are off"
                ),
                symbol: "lock.slash"
            )
            .accessibilityIdentifier("settings.timerLiveActivitiesOff")
        }
        if notificationsOff || activitiesOff || alarmsOff {
            Button {
                let address = notificationsOff
                    ? UIApplication.openNotificationSettingsURLString
                    : UIApplication.openSettingsURLString
                if let url = URL(string: address) {
                    openURL(url)
                }
            } label: {
                HStack(spacing: Theme.Spacing.xs) {
                    Text("Open Settings", comment: "Button: opens the system settings of the app")
                    Image(systemName: "arrow.up.forward")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                .contentShape(.rect)
            }
            .accessibilityHint(Text("Opens the system settings", comment: "VoiceOver hint of the language row"))
            .accessibilityIdentifier("settings.timerAlerts.openSettings")
        }
    }

    /// "Loud alert (alarm)" with a line that says what it does.
    private var loudAlertSwitch: some View {
        Toggle(isOn: Binding(
            get: { services.restTimer.isLoudAlertOn },
            set: { isOn in
                // Saved at once; the permission prompt (the first time) follows.
                Task { await services.restTimer.setLoudAlert(isOn) }
            }
        )) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("Loud alert (alarm)", comment: "Settings: the end of a rest rings as an alarm")
                Text(
                    "The end of a rest rings like an alarm, even in silent mode or a Focus, until you stop it.",
                    comment: "Settings: explanation of the loud alert of the rest timer"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("settings.timerLoudAlert")
    }

    private func hint(title: Text, message: Text, symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                title
                message
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
        }
        // One element: VoiceOver reads the title and the explanation together.
        .accessibilityElement(children: .combine)
    }
}

#Preview("Rest timer settings rows") {
    Form {
        Section {
            RestTimerSettingsRows()
        }
    }
    .shellPreviewEnvironment()
}
