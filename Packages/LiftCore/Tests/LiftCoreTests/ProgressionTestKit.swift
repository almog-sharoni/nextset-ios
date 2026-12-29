import Foundation
@testable import LiftCore

/// Small builders for workout histories, shared by the tests of Progression, History, Volume and
/// PersonalRecords. Everything is deterministic: ids and dates derive from `Fixed`.
enum ProgressionKit {
    // MARK: Fixed identities

    static let chestPress = Fixed.uuid(9001)
    static let latPulldown = Fixed.uuid(9002)
    static let dumbbellRow = Fixed.uuid(9003)
    static let assistedPullUp = Fixed.uuid(9004)
    static let legPress = Fixed.uuid(9005)

    static let upperA = Fixed.uuid(9101)
    static let upperB = Fixed.uuid(9102)

    /// "Now": every history workout is placed a whole number of days before or after it.
    static let now = Fixed.now

    /// `now` shifted by a number of days (negative = in the past).
    static func day(_ offset: Int) -> Date { Fixed.time(Double(offset) * 86_400) }

    // MARK: Sets

    /// One set. Done and of type working unless said otherwise.
    static func set(
        _ weightKg: Double?,
        _ reps: Int?,
        rir: Double? = 2,
        type: SetType = .working,
        done: Bool = true,
        id: UUID = UUID()
    ) -> SetRecord {
        SetRecord(
            id: id,
            order: 0,
            type: type,
            weightKg: weightKg,
            reps: reps,
            rir: rir,
            completedAt: done ? Fixed.now : nil,
            updatedAt: Fixed.now
        )
    }

    /// Done working sets at one weight, one per entry of `reps`, all with the same RIR.
    static func sets(_ weightKg: Double?, _ reps: [Int?], rir: Double? = 2) -> [SetRecord] {
        reps.map { set(weightKg, $0, rir: rir) }
    }

    // MARK: Workout exercises

    /// An exercise of a workout. The sets get their `order` from their position in `sets`.
    static func entry(
        _ exerciseID: UUID = chestPress,
        _ sets: [SetRecord],
        planned: Int = 3,
        repMin: Int = 10,
        repMax: Int = 12,
        step: Double = 2.5,
        order: Int = 0,
        machine: String? = nil,
        notes: String = "",
        suggestion: Suggestion? = nil,
        id: UUID = UUID()
    ) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: id,
            exerciseID: exerciseID,
            order: order,
            notes: notes,
            machine: machine,
            plannedSets: planned,
            repMin: repMin,
            repMax: repMax,
            restSeconds: 120,
            stepKg: step,
            isFromPlan: true,
            suggestion: suggestion,
            sets: sets.enumerated().map { offset, set in
                var copy = set
                copy.order = offset
                return copy
            },
            updatedAt: Fixed.now
        )
    }

    // MARK: Workouts

    /// A workout started `day` days from `now` (negative = past) that lasted one hour.
    static func workout(
        day: Int,
        planDay: UUID? = upperA,
        status: WorkoutStatus = .done,
        isDeload: Bool = false,
        notFeelingWell: Bool = false,
        name: String = "Upper A",
        id: UUID = UUID(),
        _ entries: [WorkoutExerciseRecord]
    ) -> WorkoutRecord {
        let start = ProgressionKit.day(day)
        return WorkoutRecord(
            id: id,
            planDayID: planDay,
            name: name,
            colorHex: "#C8202F",
            startedAt: start,
            endedAt: status == .done ? start.addingTimeInterval(3600) : nil,
            status: status,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload,
            exercises: entries.enumerated().map { offset, entry in
                var copy = entry
                if copy.order == 0 { copy.order = offset }
                return copy
            },
            updatedAt: start
        )
    }

    /// A finished workout with one exercise and uniform done working sets.
    static func simple(
        day: Int,
        _ exerciseID: UUID = chestPress,
        weight: Double?,
        reps: [Int?],
        rir: Double? = 2,
        planDay: UUID? = upperA,
        id: UUID = UUID()
    ) -> WorkoutRecord {
        workout(day: day, planDay: planDay, id: id, [entry(exerciseID, sets(weight, reps, rir: rir))])
    }

    // MARK: Targets

    /// The default target of the tests: 3 sets of 10–12 with a 2.5 kg step, total load.
    static func target(
        _ exerciseID: UUID = chestPress,
        loadType: LoadType = .total,
        planned: Int = 3,
        repMin: Int = 10,
        repMax: Int = 12,
        step: Double = 2.5
    ) -> ProgressionTarget {
        ProgressionTarget(
            exerciseID: exerciseID, loadType: loadType, plannedSets: planned, repMin: repMin, repMax: repMax,
            stepKg: step
        )
    }

    /// The suggestion for the default target on plan day Upper A, as of `now`.
    static func suggest(
        _ history: [WorkoutRecord],
        target: ProgressionTarget = target(),
        planDay: UUID? = upperA,
        notFeelingWell: Bool = false,
        isDeload: Bool = false
    ) -> Suggestion {
        ProgressionEngine.suggest(
            for: target, planDayID: planDay, history: history, before: now,
            notFeelingWell: notFeelingWell, isDeload: isDeload
        )
    }

    /// An exercise record for tests that need the library.
    static func exercise(
        _ id: UUID = chestPress,
        name: String = "Chest Press Machine",
        loadType: LoadType = .total,
        repMin: Int = 10,
        repMax: Int = 12,
        step: Double = 2.5
    ) -> ExerciseRecord {
        ExerciseRecord(
            id: id, name: name, muscleGroup: .chest, equipment: .machine, loadType: loadType,
            repMin: repMin, repMax: repMax, stepKg: step, restSeconds: 150, updatedAt: Fixed.now
        )
    }
}
