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
private struct ReminderToken: Equatable {
    var openWorkoutID: UUID?
    var history: Int
    var plans: Int
    var body: Int
    var firstWeekday: Int
    var language: String?
}

private struct ReminderLifecycle: ViewModifier {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase

    private var token: ReminderToken {
        ReminderToken(
            openWorkoutID: coordinator.openWorkoutID,
            history: services.changes.history,
            plans: services.changes.plans,
            body: services.changes.body,
            firstWeekday: settings.firstWeekday,
            language: settings.languageCode
        )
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
    }

    private func open() {
        let handler = ReminderTapHandler.shared
        guard let kind = handler.tapped else { return }
        handler.tapped = nil
        guard settings.onboardingCompleted else { return }
        if coordinator.isPresented {
            coordinator.minimise()
        }
        router.popToRoot(.today)
        router.open(ReminderTapHandler.link(for: kind))
    }
}
