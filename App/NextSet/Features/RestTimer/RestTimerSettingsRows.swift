import SwiftUI
import UIKit

/// Rows for the Settings screen that say when the rest timer cannot reach the user outside the app:
/// notifications refused, or Live Activities switched off. Each hint says what is missing and the
/// button below opens the system settings of the app. Nothing is drawn while all is well.
///
/// Put it into a `Section` of the settings `Form`, after the "Timer sound" toggle:
///
/// ```swift
/// Toggle(isOn: $settings.timerSoundOn) { … }
/// RestTimerSettingsRows()
/// ```
///
/// The values come from `services.restTimer` (`notificationPermission`, `liveActivitiesEnabled`), which
/// looks them up at launch, whenever the app comes to the front and at every rest. The timer inside the
/// app works in every case.
///
/// Identifiers for UI tests: `settings.timerNotificationsOff`, `settings.timerLiveActivitiesOff`,
/// `settings.timerAlerts.openSettings`.
struct RestTimerSettingsRows: View {
    @Environment(AppServices.self) private var services
    @Environment(\.openURL) private var openURL

    /// Creates the rows of `services.restTimer`.
    init() {}

    var body: some View {
        let notificationsOff = services.restTimer.notificationPermission == .denied
        let activitiesOff = !services.restTimer.liveActivitiesEnabled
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
        if notificationsOff || activitiesOff {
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
