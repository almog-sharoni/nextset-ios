import LiftCore
import LiftData
import SwiftUI
import UIKit

extension View {
    /// Keeps the reminders in step with the app, and opens what a tapped reminder is about.
    func reminderLifecycle() -> some View {
        modifier(ReminderLifecycle())
    }
}

/// What a reminder depends on. The open workout is told apart by its identity, not by every change in it:
/// a set tap does not read the history again.
struct ReminderToken: Equatable {
    var openWorkoutID: UUID?
    var history: Int
    var plans: Int
    var body: Int
    var firstWeekday: Int
    var language: String?

    @MainActor
    init(services: AppServices, settings: SharedSettings, openWorkoutID: UUID?) {
        self.openWorkoutID = openWorkoutID
        history = services.changes.history
        plans = services.changes.plans
        body = services.changes.body
        firstWeekday = settings.firstWeekday
        language = settings.languageCode
    }
}

/// Goes where a tapped reminder leads.
@MainActor
enum ReminderTap {
    /// An open workout is minimised first, and a finished one that still shows its end is closed. While the
    /// workout screen is on its way out nothing can be presented over Today, so the tap has to wait.
    /// - Returns: `false` when the tap has to be given again once the workout screen is gone.
    static func open(
        _ kind: ReminderKind, coordinator: ActiveWorkoutCoordinator, router: AppRouter,
        finder: any OpenWorkoutFinding
    ) -> Bool {
        // Also at a cold start, where the shell may not have looked for the open workout yet: looking here
        // first means it is not presented over what the tap opens.
        if coordinator.restoreOpenWorkout(using: finder) {
            coordinator.minimise()
        }
        guard !coordinator.isCoverOnScreen else { return false }
        router.popToRoot(.today)
        router.open(ReminderTapHandler.link(for: kind))
        return true
    }
}

private struct ReminderLifecycle: ViewModifier {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase

    private var token: ReminderToken {
        ReminderToken(services: services, settings: settings, openWorkoutID: coordinator.openWorkoutID)
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: token, initial: true) {
                services.reminders.refresh(services)
            }
            // In front: the permission may have changed in iPhone Settings, and days have passed. Leaving: the
            // last chance to hand over what changed.
            .onChange(of: scenePhase) { _, phase in
                if phase != .inactive {
                    services.reminders.refresh(services)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
                services.reminders.refresh(services)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                services.reminders.refresh(services)
            }
            .onChange(of: ReminderTapHandler.shared.tapped, initial: true) {
                open()
            }
            .onChange(of: coordinator.isCoverOnScreen) {
                open()
            }
    }

    private func open() {
        let handler = ReminderTapHandler.shared
        guard let kind = handler.tapped else { return }
        guard settings.onboardingCompleted else {
            handler.tapped = nil
            return
        }
        if ReminderTap.open(kind, coordinator: coordinator, router: router, finder: services.workouts) {
            handler.tapped = nil
        }
    }
}
