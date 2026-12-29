import Foundation
@testable import LiftCore

/// Fixtures for the Session tests: a small exercise library, plan days and deterministic ids.
/// History workouts are built with `ProgressionKit`.
enum SessionKit {
    // MARK: Time

    /// When the workout under test is started.
    static let now = Fixed.now
    /// A later instant, for edits.
    static let later = Fixed.time(600)
    /// An instant after ``later``.
    static let evenLater = Fixed.time(1_200)

    // MARK: Ids

    /// Hands out `Fixed.uuid(start)`, `Fixed.uuid(start + 1)`, … so that the ids of built records
    /// can be predicted.
    final class IDs {
        static let defaultStart = 70_000
        private var number: Int

        init(start: Int = IDs.defaultStart) {
            number = start
        }

        func next() -> UUID {
            defer { number += 1 }
            return Fixed.uuid(number)
        }
    }

    /// The n-th id (counted from 0) handed out by a fresh ``IDs``.
    static func id(_ index: Int) -> UUID { Fixed.uuid(IDs.defaultStart + index) }

    // MARK: Library

    static let chestPress = Fixed.uuid(8001)
    static let inclinePress = Fixed.uuid(8002)
    static let dbBench = Fixed.uuid(8003)
    static let latPulldown = Fixed.uuid(8004)
    static let assistedPullUp = Fixed.uuid(8005)
    static let cableCrunch = Fixed.uuid(8006)
    static let reverseCrunch = Fixed.uuid(8007)
    static let deadlift = Fixed.uuid(8008)
    static let pecFly = Fixed.uuid(8009)
    static let legPress = Fixed.uuid(8010)
    static let lateralRaise = Fixed.uuid(8011)

    static func exercise(
        _ id: UUID,
        _ name: String,
        _ muscleGroup: MuscleGroup,
        loadType: LoadType = .total,
        repMin: Int = 10,
        repMax: Int = 12,
        step: Double = 2.5,
        rest: Int = 120,
        floor: Bool = false,
        archived: Bool = false,
        neverSuggest: Bool = false,
        machine: String? = nil
    ) -> ExerciseRecord {
        ExerciseRecord(
            id: id, name: name, muscleGroup: muscleGroup, equipment: .machine, loadType: loadType,
            repMin: repMin, repMax: repMax, stepKg: step, restSeconds: rest,
            isFloorExercise: floor, isArchived: archived, neverSuggest: neverSuggest,
            machineSetting: machine, updatedAt: Fixed.now
        )
    }

    static let library: [ExerciseRecord] = [
        exercise(chestPress, "Chest Press Machine", .chest, rest: 150, machine: "Seat 4"),
        exercise(inclinePress, "Incline Chest Press Machine", .chest, repMin: 12, repMax: 15, rest: 150),
        exercise(dbBench, "DB Bench Press", .chest, loadType: .perHand, step: 2, rest: 150),
        exercise(latPulldown, "Wide Grip Lat Pulldown", .back, step: 5, rest: 120),
        exercise(assistedPullUp, "Assisted Pull-up", .back, loadType: .assistance, repMin: 6, repMax: 10, step: 5),
        exercise(cableCrunch, "Cable Crunch", .abs, repMin: 10, repMax: 15, rest: 90),
        exercise(reverseCrunch, "Reverse Crunch", .abs, repMin: 10, repMax: 15, step: 1, rest: 90, floor: true),
        exercise(deadlift, "Deadlift", .back, step: 5, rest: 180, neverSuggest: true),
        exercise(pecFly, "Pec Fly", .chest, archived: true),
        exercise(legPress, "Leg Press", .quads, repMin: 12, repMax: 15, step: 5, rest: 180),
        exercise(lateralRaise, "Lateral Raises", .sideDelts, loadType: .perHand, repMin: 15, repMax: 18, step: 1, rest: 90),
    ]

    static func exercise(_ id: UUID) -> ExerciseRecord {
        library.first { $0.id == id }!
    }

    // MARK: Plan days

    static let upperA = Fixed.uuid(8101)
    static let upperB = Fixed.uuid(8102)
    static let otherDay = Fixed.uuid(8103)

    static func item(
        _ exerciseID: UUID,
        order: Int,
        sets: Int,
        repMin: Int? = nil,
        repMax: Int? = nil,
        rest: Int? = nil,
        step: Double? = nil,
        superset: Int? = nil
    ) -> PlanItemRecord {
        PlanItemRecord(
            id: Fixed.uuid(8200 + order),
            exerciseID: exerciseID,
            order: order,
            plannedSets: sets,
            repMinOverride: repMin,
            repMaxOverride: repMax,
            restSecondsOverride: rest,
            stepKgOverride: step,
            supersetGroup: superset,
            updatedAt: Fixed.now
        )
    }

    static func planDay(_ items: [PlanItemRecord], id: UUID = upperA, name: String = "Upper A") -> PlanDayRecord {
        PlanDayRecord(id: id, name: name, weekday: 1, colorHex: "#C8202F", sortOrder: 0, items: items, updatedAt: Fixed.now)
    }

    /// Chest press 3 × 10–12, lat pulldown 2 × 8–10 (rest 90, step 2.5), cable crunch 2 × 10–15.
    static let standardDay = planDay([
        item(chestPress, order: 0, sets: 3),
        item(latPulldown, order: 1, sets: 2, repMin: 8, repMax: 10, rest: 90, step: 2.5),
        item(cableCrunch, order: 2, sets: 2),
    ])

    /// Only the chest press, 3 × 10–12.
    static let chestDay = planDay([item(chestPress, order: 0, sets: 3)])

    /// Chest press 3 × 10–12, incline press 3 × 12–15, lat pulldown 2 × 8–10 (step 2.5).
    static let increaseDay = planDay([
        item(chestPress, order: 0, sets: 3),
        item(inclinePress, order: 1, sets: 3),
        item(latPulldown, order: 2, sets: 2, repMin: 8, repMax: 10, rest: 90, step: 2.5),
    ])

    static let increaseHistoryID = Fixed.uuid(8301)

    /// One finished Upper A a week ago in which all three exercises of ``increaseDay`` earned a
    /// step: chest press 40 kg, incline press 30 kg, lat pulldown 50 kg, every set at the top of
    /// its range with RIR 2.
    static let increaseHistory: [WorkoutRecord] = [
        ProgressionKit.workout(day: -7, planDay: upperA, id: increaseHistoryID, [
            ProgressionKit.entry(chestPress, ProgressionKit.sets(40, [12, 12, 12])),
            ProgressionKit.entry(inclinePress, ProgressionKit.sets(30, [15, 15, 15]), repMin: 12, repMax: 15),
            ProgressionKit.entry(latPulldown, ProgressionKit.sets(50, [10, 10]), planned: 2, repMin: 8, repMax: 10),
        ]),
    ]

    // MARK: Starting

    /// Starts `day` at ``now`` with predictable ids.
    static func start(
        _ day: PlanDayRecord = standardDay,
        history: [WorkoutRecord] = [],
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        library: [ExerciseRecord] = SessionKit.library
    ) -> WorkoutRecord {
        let ids = IDs()
        return WorkoutBuilder.start(
            planDay: day, exercises: library, history: history, now: now,
            notFeelingWell: notFeelingWell, isDeload: isDeload, idGenerator: ids.next
        )
    }

    /// A finished workout of plan day Upper A, `day` days from ``now``, with the chest press only.
    static func chestHistory(
        day: Int,
        weight: Double?,
        reps: [Int?],
        rir: Double? = 2,
        planDay: UUID? = upperA,
        isDeload: Bool = false,
        id: UUID = UUID()
    ) -> WorkoutRecord {
        ProgressionKit.workout(
            day: day, planDay: planDay, isDeload: isDeload, id: id,
            [ProgressionKit.entry(chestPress, ProgressionKit.sets(weight, reps, rir: rir))]
        )
    }

    // MARK: Reading

    /// `(weight, reps)` of every set of an exercise, in set order.
    static func values(_ exercise: WorkoutExerciseRecord) -> [SetValues] {
        exercise.orderedSets.map { SetValues($0.weightKg, $0.reps) }
    }

    /// The entry of `exerciseID` in a workout (the first one in workout order).
    static func entry(_ exerciseID: UUID, in workout: WorkoutRecord) -> WorkoutExerciseRecord {
        workout.orderedExercises.first { $0.exerciseID == exerciseID }!
    }

    /// The exercise ids of a workout in workout order.
    static func exerciseIDs(_ workout: WorkoutRecord) -> [UUID] {
        workout.orderedExercises.map(\.exerciseID)
    }
}

/// The weight and reps of a set, for comparing prefilled values.
struct SetValues: Hashable, CustomStringConvertible {
    var weightKg: Double?
    var reps: Int?

    init(_ weightKg: Double?, _ reps: Int?) {
        self.weightKg = weightKg
        self.reps = reps
    }

    var description: String {
        "\(weightKg.map { "\($0)" } ?? "-") x \(reps.map { "\($0)" } ?? "-")"
    }
}
