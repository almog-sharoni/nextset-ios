import Foundation
import LiftData

/// The loud alert through AlarmKit (`RestTimerAlarmCenter`, shared with the buttons of the Live
/// Activity). `RestTimerController` uses it only while "Loud alert (alarm)" is on.
@MainActor
final class RestTimerSystemAlarm: RestTimerAlarming {
    /// Creates the alarm service.
    init() {}

    func permission() -> RestTimerAlarmPermission {
        Self.permission(for: RestTimerAlarmCenter.permission)
    }

    func requestPermission() async -> RestTimerAlarmPermission {
        Self.permission(for: await RestTimerAlarmCenter.requestPermission())
    }

    func schedule(at endDate: Date, exerciseName: String, sound: RestSound) async -> Bool {
        // The exercise is on the Live Activity next to the alert; the alert says what happened.
        await RestTimerAlarmCenter.schedule(
            at: endDate,
            title: RestTimerAlarmCenter.title(language: AppLanguage.override ?? AppLanguage.processCode),
            soundName: sound.alarmFileName
        )
    }

    func cancel() async {
        RestTimerAlarmCenter.removeAll()
    }

    /// Maps the shared permission to the one the controller uses.
    nonisolated static func permission(for permission: RestTimerAlarmCenter.Permission) -> RestTimerAlarmPermission {
        switch permission {
        case .notDetermined:
            .notDetermined
        case .allowed:
            .allowed
        case .denied:
            .denied
        }
    }
}
