import Foundation
import LiftCore
import LiftData
import SwiftData

/// What the user chose for a plan on the second onboarding step.
enum OnboardingPlanChoice: String, CaseIterable, Sendable {
    /// "Start with the example plan": the Upper/Lower plan of the spec becomes the active plan.
    case examplePlan
    /// "Build my own plan": an empty active plan.
    case ownPlan
}

/// Applies the onboarding choices to the store and the settings (docs/DESIGN.md 4.7).
///
/// - The exercise library is always seeded.
/// - "Example plan" makes the chosen example plan the active plan; "build my own" creates an empty
///   active plan, unless the store already has a plan (a restored backup, a second run after an error).
///   `SeedData.exampleSetup` says what a changed choice replaces; nothing of the user's own goes.
/// - The unit is saved, the first weekday is taken from the calendar unless one is already stored,
///   and the onboarding is marked as done, so it is shown once.
///
/// Running it twice adds nothing twice.
@MainActor
struct OnboardingSetup {
    /// The store to seed.
    let context: ModelContext
    /// The settings to write.
    let settings: SharedSettings

    /// Creates the setup for a store and settings.
    init(context: ModelContext, settings: SharedSettings) {
        self.context = context
        self.settings = settings
    }

    /// Applies the choices. On an error nothing is marked as done: the onboarding stays on screen.
    /// - Parameters:
    ///   - plan: The plan choice.
    ///   - unit: The weight unit.
    ///   - ownPlanName: The name of the empty plan for "build my own" (the app passes a localized name).
    ///   - example: Which example plan (`SeedData.ExampleChoice.whenSkipped` for skipped questions),
    ///     on the weekdays of the user's week. `nil`, for a caller that does not ask: the original
    ///     4-day plan on its own weekdays, whatever day the week starts on. Ignored for "build my own".
    ///   - calendar: Supplies the first weekday when none is stored yet.
    ///   - now: The `updatedAt` of a newly created empty plan.
    func complete(
        plan: OnboardingPlanChoice,
        unit: WeightUnit,
        ownPlanName: String,
        example: SeedData.ExampleChoice? = nil,
        calendar: Calendar = .current,
        now: Date = Date()
    ) throws {
        let hasFirstWeekday = settings.defaults.object(forKey: SharedSettings.Key.firstWeekday.rawValue) != nil
        let firstWeekday = hasFirstWeekday ? settings.firstWeekday : calendar.firstWeekday
        let choice: SeedData.ExampleChoice? = plan == .examplePlan ? example ?? .original : nil
        try SeedStore(context: context).setUpPlan(
            example: choice,
            // 1 = Sunday, the week the original plan is written for.
            firstWeekday: example == nil ? 1 : firstWeekday,
            ownPlanName: ownPlanName,
            now: now
        )
        settings.weightUnit = unit
        if !hasFirstWeekday {
            settings.firstWeekday = firstWeekday
        }
        settings.onboardingCompleted = true
    }

    /// The unit to preselect on the units step: pounds where the region uses US measures, else kilograms.
    static func suggestedUnit(for locale: Locale) -> WeightUnit {
        locale.measurementSystem == .us ? .lb : .kg
    }
}
