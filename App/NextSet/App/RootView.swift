import LiftCore
import LiftData
import SwiftData
import SwiftUI

/// What the app shows once the store is open: the onboarding on first launch, the tabs afterwards.
struct RootView: View {
    @Environment(SharedSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if settings.onboardingCompleted {
                RootTabView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .foregroundStyle(Theme.ink)
        .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: settings.onboardingCompleted)
        .overlay(alignment: .topLeading) {
            if LaunchEnvironment.isUITesting {
                UITestProbe()
            }
        }
    }
}

/// An invisible accessibility element that tells the UI tests what is in the store and the settings.
/// It exists only when the app was launched with `-uiTesting`.
///
/// Identifier `uitest.probe`; its label reads like
/// `plans=1 activePlans=1 planDays=4 exercises=36 workouts=0 openWorkouts=0 measurements=0 unit=kg
/// firstWeekday=1 timerSound=1 haptics=1 dial=down,up`.
///
/// This is the one place of the app that reads the store with `@Query`: it counts model objects and
/// must notice every write, whoever made it. Feature code reads through `AppServices` instead.
struct UITestProbe: View {
    @Query private var plans: [Plan]
    @Query private var planDays: [PlanDay]
    @Query private var exercises: [Exercise]
    @Query private var workouts: [Workout]
    @Query private var measurements: [BodyMeasurement]
    @Environment(SharedSettings.self) private var settings

    var body: some View {
        Color.clear
            .frame(width: 2, height: 2)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: summary))
            .accessibilityIdentifier("uitest.probe")
    }

    private var dial: String {
        #if DEBUG
        DialTrace.shared.steps.joined(separator: ",")
        #else
        ""
        #endif
    }

    private var summary: String {
        [
            "plans=\(plans.count)",
            "activePlans=\(plans.filter(\.isActive).count)",
            "planDays=\(planDays.count)",
            "exercises=\(exercises.count)",
            "workouts=\(workouts.count)",
            "openWorkouts=\(workouts.filter { $0.status == .open }.count)",
            "measurements=\(measurements.count)",
            "unit=\(settings.weightUnit.rawValue)",
            "firstWeekday=\(settings.firstWeekday)",
            "timerSound=\(settings.timerSoundOn ? 1 : 0)",
            "haptics=\(settings.hapticsOn ? 1 : 0)",
            "dial=\(dial)",
        ].joined(separator: " ")
    }
}
