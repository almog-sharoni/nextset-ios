import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// Keeps the contexts a ``TestStore`` handed out alive: a model must not outlive its context.
@MainActor
final class ContextBag {
    var contexts: [ModelContext] = []
}

/// An in-memory store for one test. Every instance has its own, empty container.
@MainActor
struct TestStore {
    let container: ModelContainer
    let context: ModelContext
    private let bag = ContextBag()

    init() throws {
        container = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
        context = ModelContext(container)
    }

    /// Creates a store on an existing container, with a new context.
    init(container: ModelContainer) {
        self.container = container
        context = ModelContext(container)
    }

    /// The record store on the test's context.
    var records: RecordStore { RecordStore(context: context) }

    /// A record store on a new context of the same container: it sees only what was saved.
    var saved: RecordStore {
        let fresh = ModelContext(container)
        bag.contexts.append(fresh)
        return RecordStore(context: fresh)
    }

    /// The number of stored models of every class, by class name, as seen by a new context.
    func savedCounts() throws -> [String: Int] {
        let store = saved
        return [
            "Exercise": try store.count(Exercise.self),
            "Plan": try store.count(Plan.self),
            "PlanDay": try store.count(PlanDay.self),
            "PlanItem": try store.count(PlanItem.self),
            "Workout": try store.count(Workout.self),
            "WorkoutExercise": try store.count(WorkoutExercise.self),
            "WorkoutSet": try store.count(WorkoutSet.self),
            "CardioEntry": try store.count(CardioEntry.self),
            "BodyMeasurement": try store.count(BodyMeasurement.self),
            "DailyNutrition": try store.count(DailyNutrition.self),
            "NutritionItem": try store.count(NutritionItem.self),
            "SavedFood": try store.count(SavedFood.self),
            "Goal": try store.count(Goal.self),
        ]
    }

    /// Writes every record of `contents` through ``RecordStore`` and saves.
    func write(_ contents: BackupContents) throws {
        let store = records
        for record in contents.exercises { try store.upsert(record, save: false) }
        for record in contents.plans { try store.upsert(record, save: false) }
        for record in contents.workouts { try store.upsert(record, save: false) }
        for record in contents.cardio { try store.upsert(record, save: false) }
        for record in contents.bodyMeasurements { try store.upsert(record, save: false) }
        for record in contents.dailyNutrition { try store.upsert(record, save: false) }
        for record in contents.savedFoods { try store.upsert(record, save: false) }
        for record in contents.goals { try store.upsert(record, save: false) }
        try store.save()
    }
}

/// Fixed records for the LiftData tests. Every value is deterministic: fixed UUIDs, fixed dates.
enum Sample {
    /// 2027-01-15 08:00:00 UTC.
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    /// `base` plus `seconds`.
    static func time(_ seconds: Double) -> Date {
        base.addingTimeInterval(seconds)
    }

    /// A fixed UUID that ends in `number`.
    static func id(_ number: Int) -> UUID {
        let digits = String(number)
        let padded = String(repeating: "0", count: 12 - digits.count) + digits
        return UUID(uuidString: "00000000-0000-4000-8000-\(padded)")!
    }

    // MARK: Exercises

    static func exercise(_ number: Int, name: String, updatedAt: Date = time(10)) -> ExerciseRecord {
        ExerciseRecord(
            id: id(number),
            name: name,
            muscleGroup: .back,
            equipment: .cable,
            loadType: .perHand,
            repMin: 8,
            repMax: 12,
            stepKg: 2.5,
            restSeconds: 120,
            isFloorExercise: true,
            isArchived: true,
            isCustom: true,
            neverSuggest: true,
            machineSetting: "Seat 4",
            formNotes: "Elbows down, chest up",
            videoURL: "https://example.com/lat-pulldown",
            movementID: "wide-grip-lat-pulldown",
            updatedAt: updatedAt
        )
    }

    static let fullExercise = exercise(1, name: "Lat Pulldown")

    static let bareExercise = ExerciseRecord(
        id: id(2),
        name: "Assisted Dip",
        muscleGroup: .triceps,
        equipment: .machine,
        loadType: .assistance,
        repMin: 6,
        repMax: 10,
        stepKg: 5,
        restSeconds: 90,
        updatedAt: time(11)
    )

    // MARK: Plans

    static let fullPlanItem = PlanItemRecord(
        id: id(111),
        exerciseID: id(1),
        order: 0,
        plannedSets: 3,
        repMinOverride: 10,
        repMaxOverride: 15,
        restSecondsOverride: 75,
        stepKgOverride: 1.25,
        supersetGroup: 2,
        updatedAt: time(20)
    )

    static let barePlanItem = PlanItemRecord(id: id(112), exerciseID: id(2), order: 1, plannedSets: 4, updatedAt: time(21))

    static let fullPlanDay = PlanDayRecord(
        id: id(110),
        name: "Upper A",
        weekday: 1,
        colorHex: "#C8202F",
        sortOrder: 0,
        items: [fullPlanItem, barePlanItem],
        updatedAt: time(22)
    )

    static let barePlanDay = PlanDayRecord(id: id(120), name: "Lower A", colorHex: "", sortOrder: 1, updatedAt: time(23))

    static let fullPlan = PlanRecord(
        id: id(100),
        name: "Upper/Lower",
        isActive: true,
        sortOrder: 1,
        days: [fullPlanDay, barePlanDay],
        blockStartDate: time(-86_400),
        blockLengthWeeks: 8,
        deloadEveryWeeks: 4,
        updatedAt: time(24)
    )

    static let barePlan = PlanRecord(id: id(101), name: "Empty", isActive: false, updatedAt: time(25))

    // MARK: Workouts

    static let fullSet = SetRecord(
        id: id(211),
        order: 0,
        type: .drop,
        weightKg: 62.5,
        reps: 9,
        rir: 1.5,
        completedAt: time(1_000.5),
        updatedAt: time(1_001)
    )

    static let bareSet = SetRecord(id: id(212), order: 1, updatedAt: time(1_002))

    static let fullSuggestion = Suggestion(
        kind: .increase,
        weightKg: 65,
        repsLow: 8,
        repsHigh: 12,
        reason: .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2.5),
        alternativeWeightKg: 62.5,
        exceedsRecommendedIncreases: true,
        basedOnWorkoutID: id(999),
        comparedSameDay: true
    )

    static let fullWorkoutExercise = WorkoutExerciseRecord(
        id: id(210),
        exerciseID: id(1),
        order: 0,
        notes: "Felt strong",
        machine: "Seat 5",
        plannedSets: 3,
        repMin: 8,
        repMax: 12,
        restSeconds: 120,
        stepKg: 2.5,
        supersetGroup: 1,
        isFromPlan: false,
        suggestion: fullSuggestion,
        suggestionAccepted: true,
        sets: [fullSet, bareSet],
        updatedAt: time(1_003)
    )

    static let bareWorkoutExercise = WorkoutExerciseRecord(
        id: id(220),
        exerciseID: id(2),
        order: 1,
        plannedSets: 2,
        repMin: 6,
        repMax: 10,
        restSeconds: 90,
        stepKg: 5,
        isFromPlan: true,
        updatedAt: time(1_004)
    )

    /// A cardio entry inside `fullWorkout`.
    static let workoutCardio = CardioRecord(
        id: id(230),
        workoutID: id(200),
        date: time(2_000),
        type: CardioType.treadmill,
        minutes: 12.5,
        speedKmh: 5.5,
        inclinePercent: 8,
        notes: "Cool down",
        updatedAt: time(2_001)
    )

    static let fullWorkout = WorkoutRecord(
        id: id(200),
        planDayID: id(110),
        name: "Upper A",
        colorHex: "#C8202F",
        startedAt: time(900),
        endedAt: time(4_500),
        status: .done,
        notes: "Good session",
        notFeelingWell: true,
        isDeload: true,
        averageHeartRate: 121.5,
        exercises: [fullWorkoutExercise, bareWorkoutExercise],
        cardio: [workoutCardio],
        updatedAt: time(4_501)
    )

    static let bareWorkout = WorkoutRecord(id: id(201), name: "", colorHex: "", startedAt: time(90_000), updatedAt: time(90_001))

    // MARK: Cardio, body, nutrition, goal

    static let fullCardio = CardioRecord(
        id: id(300),
        date: time(50_000),
        type: "Hill walk",
        minutes: 45,
        speedKmh: 4.8,
        inclinePercent: 3.5,
        notes: "With the dog",
        updatedAt: time(50_001)
    )

    static let bareCardio = CardioRecord(id: id(301), date: time(60_000), type: CardioType.walk, updatedAt: time(60_001))

    static let fullMeasurement = BodyMeasurementRecord(
        id: id(400),
        date: time(100),
        kind: .waist,
        value: 84.5,
        isApproximate: true,
        note: "After breakfast",
        updatedAt: time(101)
    )

    static let bareMeasurement = BodyMeasurementRecord(id: id(401), date: time(200), kind: .weight, value: 78.4, updatedAt: time(201))

    static let fullNutritionItem = NutritionItemRecord(
        id: id(510),
        name: "Chicken and rice",
        proteinGrams: 42.5,
        calories: 610,
        loggedAt: time(3_000),
        updatedAt: time(3_001)
    )

    static let bareNutritionItem = NutritionItemRecord(id: id(511), name: "", loggedAt: time(3_100), updatedAt: time(3_101))

    static let fullNutritionDay = DailyNutritionRecord(
        id: id(500),
        dayKey: "2027-01-15",
        steps: 9_250,
        items: [fullNutritionItem, bareNutritionItem],
        updatedAt: time(3_102)
    )

    static let bareNutritionDay = DailyNutritionRecord(id: id(501), dayKey: "2027-01-16", updatedAt: time(3_200))

    static let fullSavedFood = SavedFoodRecord(id: id(600), name: "Protein shake", proteinGrams: 30, calories: 160, updatedAt: time(300))

    static let bareSavedFood = SavedFoodRecord(id: id(601), name: "Coffee", updatedAt: time(301))

    static let fullGoal = GoalRecord(
        id: id(700),
        startWeightKg: 82.3,
        startDate: time(-1_000_000),
        targetMinKg: 76,
        targetMaxKg: 78,
        targetDate: time(5_000_000),
        dailyProteinGrams: 160,
        dailyCalories: 2_300,
        dailySteps: 9_000,
        weeklyCardioMinutes: 120,
        updatedAt: time(400)
    )

    static let bareGoal = GoalRecord(id: id(701), updatedAt: time(401))

    // MARK: Everything

    /// One or two records of every kind, in normal form.
    static let everything = BackupContents(
        exercises: [fullExercise, bareExercise],
        plans: [fullPlan, barePlan],
        workouts: [fullWorkout, bareWorkout],
        cardio: [fullCardio, bareCardio],
        bodyMeasurements: [fullMeasurement, bareMeasurement],
        dailyNutrition: [fullNutritionDay, bareNutritionDay],
        savedFoods: [fullSavedFood, bareSavedFood],
        goals: [fullGoal, bareGoal]
    ).canonicalized()

    /// The number of stored models of every class after `everything` was written.
    static let everythingCounts: [String: Int] = [
        "Exercise": 2,
        "Plan": 2,
        "PlanDay": 2,
        "PlanItem": 2,
        "Workout": 2,
        "WorkoutExercise": 2,
        "WorkoutSet": 2,
        "CardioEntry": 3,
        "BodyMeasurement": 2,
        "DailyNutrition": 2,
        "NutritionItem": 2,
        "SavedFood": 2,
        "Goal": 2,
    ]
}

/// A `UserDefaults` suite that exists for one test and is removed afterwards.
struct ScratchDefaults {
    let suiteName: String
    let defaults: UserDefaults

    init() throws {
        suiteName = "nextset.tests.\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    /// Deletes everything the suite stored.
    func remove() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

/// A bundle on disk whose Info.plist holds the given values, for the code that reads identifiers
/// from an Info.plist.
struct ScratchBundle {
    let url: URL
    let bundle: Bundle

    init(info: [String: String]) throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("nextset-tests-\(UUID().uuidString).bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: url.appendingPathComponent("Info.plist", isDirectory: false))
        bundle = try #require(Bundle(url: url))
    }

    /// Deletes the bundle folder.
    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
