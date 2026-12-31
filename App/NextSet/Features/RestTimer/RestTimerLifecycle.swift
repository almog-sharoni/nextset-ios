import LiftData
import SwiftUI

extension View {
    /// Keeps the rest timer in step with the data of the app. Attached once, to the root view:
    ///
    /// - the timer is removed when the workout it belongs to is no longer the open one (finished,
    ///   discarded or deleted, on any screen);
    /// - the pending "rest over" notification is written again when "Timer sound" is switched;
    /// - it and the Live Activity are written again when the language of the app changes.
    ///
    /// The view must have `AppServices` and `SharedSettings` in its environment.
    func restTimerLifecycle() -> some View {
        modifier(RestTimerLifecycle())
    }
}

private struct RestTimerLifecycle: ViewModifier {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings

    func body(content: Content) -> some View {
        content
            // Runs at the start and again whenever the open workout changed, whoever changed it.
            .task(id: services.changes.openWorkout) {
                do {
                    let open = try services.workouts.openWorkout()
                    services.restTimer.reconcile(openWorkoutID: open?.id)
                } catch {
                    // The store cannot say which workout is open: the timer stays as it is.
                }
            }
            .onChange(of: settings.timerSoundOn) {
                services.restTimer.alertSettingsDidChange()
            }
            .onChange(of: settings.languageCode) {
                services.restTimer.languageDidChange()
            }
    }
}
