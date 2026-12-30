import Foundation
@testable import LiftCore

/// Fully populated records: every field, optional ones included, has a non-default value.
enum Fixtures {
    /// One suggestion per ``SuggestionReason`` case, with every other field populated.
    static let allReasons: [SuggestionReason] = [
        .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2.5),
        .repsBelowTop(setsAtTop: 1, sets: 3, topReps: 12),
        .lowRIR(lowestRIR: 1.5),
        .missingRIR(missing: 2, sets: 3),
        .missingSets(done: 2, planned: 3),
        .missingWeight(missing: 1, sets: 3),
        .missingReps(missing: 2, sets: 3),
        .increaseTooHard(lowestRIR: 0.5),
        .noHistory,
        .notFeelingWell,
        .deloadWeek,
        .unspecified,
    ]

    static func fullSuggestion(reason: SuggestionReason = .increaseTooHard(lowestRIR: 1)) -> Suggestion {
        Suggestion(
            kind: .increase,
            weightKg: 42.5,
            repsLow: 10,
            repsHigh: 12,
            reason: reason,
            alternativeWeightKg: 40,
            exceedsRecommendedIncreases: true,
            basedOnWorkoutID: Fixed.uuid(900),
            comparedSameDay: true
        )
    }

    static func fullSet(_ number: Int, type: SetType = .working) -> SetRecord {
        SetRecord(
            id: Fixed.uuid(100 + number),
            order: number,
            type: type,
            weightKg: 40 + Double(number) * 2.5,
            reps: 10 + number,
            rir: 2.5,
            completedAt: Fixed.time(Double(number) * 180),
            updatedAt: Fixed.time(Double(number) * 181)
        )
    }

    static func fullCardio(_ number: Int, workoutID: UUID? = Fixed.uuid(1)) -> CardioRecord {
        CardioRecord(
            id: Fixed.uuid(300 + number),
            workoutID: workoutID,
            date: Fixed.time(3600),
            type: number == 0 ? CardioType.treadmill.rawValue : "Stair sprints",
            minutes: 12.5,
            speedKmh: 5.5,
            inclinePercent: 8,
            notes: "הליכה מהירה",
            updatedAt: Fixed.time(3700)
        )
    }

    static func fullWorkoutExercise(_ number: Int, reason: SuggestionReason) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: Fixed.uuid(200 + number),
            exerciseID: Fixed.uuid(500 + number),
            order: number,
            notes: "Left shoulder felt tight",
            machine: "Seat 4",
            plannedSets: 3,
            repMin: 10,
            repMax: 12,
            restSeconds: 150,
            stepKg: 2.5,
            supersetGroup: 1,
            isFromPlan: false,
            suggestion: fullSuggestion(reason: reason),
            suggestionAccepted: true,
            sets: [
                fullSet(number * 10, type: .warmup),
                fullSet(number * 10 + 1, type: .working),
                fullSet(number * 10 + 2, type: .drop),
                fullSet(number * 10 + 3, type: .failure),
            ],
            updatedAt: Fixed.time(50)
        )
    }

    /// A finished workout with one exercise per suggestion reason, sets of every type and cardio.
    static func fullWorkout() -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(1),
            planDayID: Fixed.uuid(2),
            name: "Upper A",
            colorHex: "#C8202F",
            startedAt: Fixed.now,
            endedAt: Fixed.time(3900),
            status: .done,
            notes: "Gym was busy. אימון טוב",
            notFeelingWell: true,
            isDeload: true,
            averageHeartRate: 118.5,
            exercises: allReasons.enumerated().map { fullWorkoutExercise($0.offset, reason: $0.element) },
            cardio: [fullCardio(0), fullCardio(1)],
            updatedAt: Fixed.time(4000)
        )
    }

    static func fullPlanItem(_ number: Int) -> PlanItemRecord {
        PlanItemRecord(
            id: Fixed.uuid(700 + number),
            exerciseID: Fixed.uuid(500 + number),
            order: number,
            plannedSets: 3,
            repMinOverride: 8,
            repMaxOverride: 10,
            restSecondsOverride: 200,
            stepKgOverride: 1.25,
            supersetGroup: 2,
            updatedAt: Fixed.time(10)
        )
    }

    static func fullPlanDay(_ number: Int) -> PlanDayRecord {
        PlanDayRecord(
            id: Fixed.uuid(600 + number),
            name: "Lower \(number)",
            weekday: number + 1,
            colorHex: "#1550C0",
            sortOrder: number,
            items: [fullPlanItem(number * 10), fullPlanItem(number * 10 + 1)],
            updatedAt: Fixed.time(20)
        )
    }

    /// A plan with every field populated, including the Release 3 block fields.
    static func fullPlan() -> PlanRecord {
        PlanRecord(
            id: Fixed.uuid(3),
            name: "Upper/Lower",
            isActive: true,
            sortOrder: 4,
            days: [fullPlanDay(0), fullPlanDay(1), fullPlanDay(2), fullPlanDay(3)],
            blockStartDate: Fixed.time(-86_400 * 14),
            blockLengthWeeks: 6,
            deloadEveryWeeks: 5,
            updatedAt: Fixed.time(30)
        )
    }

    static func fullExercise() -> ExerciseRecord {
        ExerciseRecord(
            id: Fixed.uuid(500),
            name: "45° Incline Leg Press",
            muscleGroup: .quads,
            equipment: .machine,
            loadType: .platesOnly,
            repMin: 12,
            repMax: 15,
            stepKg: 5,
            restSeconds: 180,
            isFloorExercise: true,
            isArchived: true,
            isCustom: true,
            neverSuggest: true,
            machineSetting: "Seat 3, back 2",
            formNotes: "Feet high and wide",
            videoURL: "https://example.com/leg-press",
            movementID: "leg-press",
            updatedAt: Fixed.time(5)
        )
    }

    static func fullBodyMeasurement() -> BodyMeasurementRecord {
        BodyMeasurementRecord(
            id: Fixed.uuid(800),
            date: Fixed.time(-86_400),
            kind: .waist,
            value: 92.5,
            isApproximate: true,
            note: "After breakfast",
            updatedAt: Fixed.time(6)
        )
    }

    static func fullNutritionItem(_ number: Int) -> NutritionItemRecord {
        NutritionItemRecord(
            id: Fixed.uuid(810 + number),
            name: "Chicken breast",
            proteinGrams: 31.5,
            calories: 165,
            loggedAt: Fixed.time(Double(number) * 60),
            updatedAt: Fixed.time(7)
        )
    }

    static func fullDailyNutrition() -> DailyNutritionRecord {
        DailyNutritionRecord(
            id: Fixed.uuid(820),
            dayKey: "2026-05-28",
            steps: 9123,
            items: [fullNutritionItem(0), fullNutritionItem(1)],
            updatedAt: Fixed.time(8)
        )
    }

    static func fullSavedFood() -> SavedFoodRecord {
        SavedFoodRecord(
            id: Fixed.uuid(830),
            name: "Protein shake",
            proteinGrams: 24,
            calories: 120.5,
            updatedAt: Fixed.time(9)
        )
    }

    static func fullGoal() -> GoalRecord {
        GoalRecord(
            id: Fixed.uuid(840),
            startWeightKg: 96.4,
            startDate: Fixed.time(-86_400 * 60),
            targetMinKg: 84,
            targetMaxKg: 86,
            targetDate: Fixed.time(86_400 * 90),
            dailyProteinGrams: 160,
            dailyCalories: 2100,
            dailySteps: 9000,
            weeklyCardioMinutes: 120,
            updatedAt: Fixed.time(11)
        )
    }
}
