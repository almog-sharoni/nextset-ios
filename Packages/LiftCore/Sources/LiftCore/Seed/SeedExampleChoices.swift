import Foundation

// The six example plans a new user can start from: 2, 3 or 4 workouts a week, each for somebody new
// to strength training and for somebody who has lifted before.
//
// The plan for (4, lifted before) is the example plan of `docs/SPEC.md`
// (``SeedData/examplePlan(isActive:sortOrder:updatedAt:)``), with its identifiers and content
// unchanged. The other five follow the same rules: stable identifiers, seeded exercises only, no
// weights and no overrides, so each item uses its exercise's own rep range and rest time.

extension SeedData {

    // MARK: - The two questions

    /// How many workouts a week an example plan has.
    public enum WorkoutsPerWeek: Int, CaseIterable, Hashable, Sendable {
        case two = 2
        case three = 3
        case four = 4
    }

    /// Whether the person has lifted weights before.
    public enum LiftingExperience: String, CaseIterable, Hashable, Sendable {
        case newToIt
        case liftedBefore
    }

    /// The answers that pick an example plan.
    public struct ExampleChoice: Hashable, Sendable, CaseIterable {
        public var workoutsPerWeek: WorkoutsPerWeek
        public var experience: LiftingExperience

        public init(_ workoutsPerWeek: WorkoutsPerWeek, _ experience: LiftingExperience) {
            self.workoutsPerWeek = workoutsPerWeek
            self.experience = experience
        }

        /// What skipping the questions means: 3 workouts a week, new to it.
        public static let whenSkipped = ExampleChoice(.three, .newToIt)

        /// The one example plan the app had before there was a choice: "Upper/Lower", 4 workouts a
        /// week, for somebody who has lifted before.
        public static let original = ExampleChoice(.four, .liftedBefore)

        /// All six, by workouts a week and then experience.
        public static let allCases: [ExampleChoice] = WorkoutsPerWeek.allCases.flatMap { count in
            LiftingExperience.allCases.map { ExampleChoice(count, $0) }
        }
    }

    // MARK: - Weekdays

    /// The weekdays of an example plan, in the order of a week that starts on `firstWeekday`.
    ///
    /// The days keep their distance from the first day of the week: for a Sunday start 2 workouts
    /// are Sunday and Wednesday, 3 are Sunday, Tuesday and Thursday, 4 are Sunday, Monday,
    /// Wednesday and Thursday; for a Monday start each is one day later.
    ///
    /// - Parameters:
    ///   - workoutsPerWeek: How many days.
    ///   - firstWeekday: 1 = Sunday … 7 = Saturday (`Calendar.firstWeekday`).
    /// - Returns: Weekdays in the `Calendar` convention.
    public static func exampleWeekdays(_ workoutsPerWeek: WorkoutsPerWeek, firstWeekday: Int) -> [Int] {
        let daysAfterTheFirst: [Int] = switch workoutsPerWeek {
        case .two: [0, 3]
        case .three: [0, 2, 4]
        case .four: [0, 1, 3, 4]
        }
        return daysAfterTheFirst.map { offset in ((firstWeekday - 1 + offset) % 7 + 7) % 7 + 1 }
    }

    // MARK: - The plans

    /// The stable identifier of the example plan for `choice`.
    public static func examplePlanID(for choice: ExampleChoice) -> UUID {
        if choice == .original { return PlanID.examplePlan }
        return uuid("4E585453-4554-4002-8000-0000000000\(twoDigits(planNumber(for: choice)))")
    }

    /// The name of the example plan for `choice`. Like all plan and day names it is data, not
    /// localized text.
    public static func examplePlanName(for choice: ExampleChoice) -> String {
        switch (choice.workoutsPerWeek, choice.experience) {
        case (.two, _), (.three, .newToIt): "Full Body"
        case (.three, .liftedBefore): "Upper/Lower/Full Body"
        case (.four, _): examplePlanName
        }
    }

    /// The example plan for `choice`, its days on the weekdays ``exampleWeekdays(_:firstWeekday:)``
    /// gives.
    ///
    /// With a Sunday week start, ``ExampleChoice/original`` is exactly
    /// ``examplePlan(isActive:sortOrder:updatedAt:)``.
    ///
    /// - Parameters:
    ///   - choice: The two answers.
    ///   - firstWeekday: 1 = Sunday … 7 = Saturday: the first day of the user's week.
    ///   - isActive: Whether the plan is the active one.
    ///   - sortOrder: The plan's position among the saved plans.
    ///   - updatedAt: Leave it at ``seedUpdatedAt`` (see there for why).
    public static func examplePlan(
        for choice: ExampleChoice,
        firstWeekday: Int,
        isActive: Bool = true,
        sortOrder: Int = 0,
        updatedAt: Date = seedUpdatedAt
    ) -> PlanRecord {
        let weekdays = exampleWeekdays(choice.workoutsPerWeek, firstWeekday: firstWeekday)
        var days = exampleDayDefinitions(for: choice).enumerated().map { index, day in
            day.record(sortOrder: index, updatedAt: updatedAt)
        }
        for index in days.indices {
            days[index].weekday = weekdays[index]
        }
        return PlanRecord(
            id: examplePlanID(for: choice),
            name: examplePlanName(for: choice),
            isActive: isActive,
            sortOrder: sortOrder,
            days: days,
            updatedAt: updatedAt
        )
    }

    // MARK: - Identifiers

    /// The number of a plan inside its identifiers. Part of the data format: never change or reuse
    /// one. The original plan is number 1 and keeps its own scheme (``PlanID``).
    private static func planNumber(for choice: ExampleChoice) -> Int {
        switch (choice.workoutsPerWeek, choice.experience) {
        case (.four, .liftedBefore): 1
        case (.two, .newToIt): 2
        case (.two, .liftedBefore): 3
        case (.three, .newToIt): 4
        case (.three, .liftedBefore): 5
        case (.four, .newToIt): 6
        }
    }

    private static func twoDigits(_ number: Int) -> String {
        number < 10 ? "0\(number)" : "\(number)"
    }

    /// The days of one plan. A day of plan `PP` is `…-4003-…PP0d`, an item `…-4004-…PPddpp`.
    static func exampleDayDefinitions(for choice: ExampleChoice) -> [SeedPlanDayDefinition] {
        if choice == .original { return SeedPlanDayDefinition.all }
        let plan = twoDigits(planNumber(for: choice))
        let colors = examplePlanColors
        return exampleWorkouts(for: choice).enumerated().map { dayIndex, workout in
            let day = twoDigits(dayIndex + 1)
            return SeedPlanDayDefinition(
                id: uuid("4E585453-4554-4003-8000-00000000\(plan)\(day)"),
                name: workout.name,
                weekday: 1,  // Replaced by `examplePlan(for:firstWeekday:)`.
                colorHex: colors[dayIndex],
                items: workout.items.enumerated().map { itemIndex, item in
                    SeedPlanItemDefinition(
                        id: uuid("4E585453-4554-4004-8000-000000\(plan)\(day)\(twoDigits(itemIndex + 1))"),
                        exerciseID: item.exerciseID,
                        plannedSets: item.sets
                    )
                }
            )
        }
    }

    // MARK: - Content

    private typealias Workout = (name: String, items: [(exerciseID: UUID, sets: Int)])

    /// The workouts of the five plans besides the original one. An item's identifier comes from its
    /// position, so append rather than reorder once a plan has shipped.
    private static func exampleWorkouts(for choice: ExampleChoice) -> [Workout] {
        typealias ID = SeedData.ExerciseID
        switch (choice.workoutsPerWeek, choice.experience) {
        case (.two, .newToIt):
            return [
                ("Full Body A", [
                    (ID.legPress, 2), (ID.chestPressMachine, 2), (ID.wideGripLatPulldown, 2),
                    (ID.legExtension, 2), (ID.shoulderPressMachine, 2), (ID.totalAbdominal, 2),
                ]),
                ("Full Body B", [
                    (ID.legPress, 2), (ID.seatedCableRow, 2), (ID.inclineChestPressMachine, 2),
                    (ID.seatedLegCurl, 2), (ID.neutralGripLatPulldown, 2), (ID.totalAbdominal, 2),
                ]),
            ]
        case (.two, .liftedBefore):
            return [
                ("Full Body A", [
                    (ID.inclineLegPress45, 3), (ID.chestPressMachine, 3), (ID.wideGripLatPulldown, 3),
                    (ID.seatedLegCurl, 3), (ID.seatedDBShoulderPress, 2), (ID.standingLateralRaises, 2),
                    (ID.tricepsPushdownBar, 2), (ID.totalAbdominal, 2),
                ]),
                ("Full Body B", [
                    (ID.legPress, 3), (ID.inclineChestPressMachine, 3), (ID.seatedCableRow, 3),
                    (ID.seatedLegCurl, 3), (ID.neutralGripLatPulldown, 2), (ID.hammerCurl, 2),
                    (ID.standingCalfRaises, 2), (ID.totalAbdominal, 2),
                ]),
            ]
        case (.three, .newToIt):
            return [
                ("Full Body A", [
                    (ID.legPress, 2), (ID.chestPressMachine, 2), (ID.wideGripLatPulldown, 2),
                    (ID.seatedLegCurl, 2), (ID.shoulderPressMachine, 2), (ID.totalAbdominal, 2),
                ]),
                ("Full Body B", [
                    (ID.gobletSquat, 2), (ID.inclineChestPressMachine, 2), (ID.seatedCableRow, 2),
                    (ID.seatedLegCurl, 2), (ID.neutralGripLatPulldown, 2), (ID.standingCalfRaises, 2),
                ]),
                ("Full Body C", [
                    (ID.legPress, 2), (ID.chestPressMachine, 2), (ID.wideGripLatPulldown, 2),
                    (ID.legExtension, 2), (ID.seatedCableRow, 2), (ID.totalAbdominal, 2),
                ]),
            ]
        case (.three, .liftedBefore):
            return [
                ("Upper", [
                    (ID.chestPressMachine, 3), (ID.wideGripLatPulldown, 3), (ID.seatedDBShoulderPress, 2),
                    (ID.seatedCableRow, 3), (ID.standingLateralRaises, 2), (ID.dbBicepsCurl, 2),
                    (ID.tricepsPushdownBar, 2),
                ]),
                ("Lower", [
                    (ID.inclineLegPress45, 3), (ID.seatedLegCurl, 3), (ID.legExtension, 3),
                    (ID.gobletSquat, 2), (ID.standingCalfRaises, 3), (ID.totalAbdominal, 3),
                ]),
                ("Full Body", [
                    (ID.legPress, 3), (ID.inclineChestPressMachine, 3), (ID.neutralGripLatPulldown, 3),
                    (ID.seatedLegCurl, 3), (ID.oneArmDBRow, 3), (ID.standingLateralRaises, 2),
                    (ID.hammerCurl, 2),
                ]),
            ]
        case (.four, .newToIt):
            return [
                ("Upper A", [
                    (ID.chestPressMachine, 2), (ID.wideGripLatPulldown, 2), (ID.shoulderPressMachine, 2),
                    (ID.seatedCableRow, 2), (ID.standingLateralRaises, 2),
                ]),
                ("Lower A", [
                    (ID.legPress, 2), (ID.seatedLegCurl, 2), (ID.legExtension, 2),
                    (ID.standingCalfRaises, 2), (ID.totalAbdominal, 2),
                ]),
                ("Upper B", [
                    (ID.inclineChestPressMachine, 2), (ID.neutralGripLatPulldown, 2), (ID.seatedCableRow, 2),
                    (ID.dbBicepsCurl, 2), (ID.tricepsPushdownBar, 2),
                ]),
                ("Lower B", [
                    (ID.gobletSquat, 2), (ID.legPress, 2), (ID.seatedLegCurl, 2),
                    (ID.standingCalfRaises, 2), (ID.totalAbdominal, 2),
                ]),
            ]
        case (.four, .liftedBefore):
            return []  // The original plan: `SeedPlanDayDefinition.all`.
        }
    }
}
