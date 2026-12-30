import Foundation

// Session: what to offer when an exercise is swapped (ARCHITECTURE 3.2).
//
// SPEC: "Swap offers the same muscle group first, with the last result for each option", "Never
// suggest deadlifts or the hip abduction and adduction machines", and rule 9: "A 'not feeling well'
// switch hides increases and offers alternatives that need no lying on the floor."
//
// "Never suggest" is `ExerciseRecord.isNeverSuggested`: the exercise's own `neverSuggest` flag, or a
// name that falls under the SPEC's rule (`SeedData.isNeverSuggested(name:)`). The name rule is
// enforced here and not left to whoever wrote the record, because records also come from converted
// files and older backups that know nothing about the flag. It cannot be switched off.
//
// The last result shown for a candidate is the session a swap would prefill from: lighter (deload)
// weeks are left out, as in the progression engine.

/// One exercise offered as a replacement, with what was done on it last time.
public struct SwapCandidate: Hashable, Sendable, Identifiable {
    /// The exercise offered.
    public let exercise: ExerciseRecord
    /// `true` when it trains the same muscle group as the exercise being replaced. These come first.
    public let isSameMuscleGroup: Bool
    /// What was done the last time outside a lighter (deload) week (same plan day first, else
    /// anywhere), or `nil` when the exercise has never been done.
    public let lastResult: LastResult?

    /// The exercise's id.
    public var id: UUID { exercise.id }

    /// Creates a candidate.
    public init(exercise: ExerciseRecord, isSameMuscleGroup: Bool, lastResult: LastResult?) {
        self.exercise = exercise
        self.isSameMuscleGroup = isSameMuscleGroup
        self.lastResult = lastResult
    }
}

/// An exercise of a workout that is done lying on the floor, flagged while "not feeling well" is
/// on, with the exercises that can replace it.
public struct FloorExerciseAlternatives: Hashable, Sendable, Identifiable {
    /// The ``WorkoutExerciseRecord/id`` of the flagged entry.
    public let workoutExerciseID: UUID
    /// The floor exercise.
    public let exercise: ExerciseRecord
    /// `true` when sets of the entry are already marked done. Swapping it then keeps the entry and
    /// adds the replacement after it (see ``WorkoutEditor``).
    public let hasDoneSets: Bool
    /// The replacements of the same muscle group that need no lying on the floor, in the order of
    /// ``SwapCandidates/candidates(forExercise:in:exercises:history:)``. Empty when the library has
    /// none.
    public let alternatives: [SwapCandidate]

    /// The id of the flagged entry.
    public var id: UUID { workoutExerciseID }

    /// Creates a flag.
    public init(workoutExerciseID: UUID, exercise: ExerciseRecord, hasDoneSets: Bool, alternatives: [SwapCandidate]) {
        self.workoutExerciseID = workoutExerciseID
        self.exercise = exercise
        self.hasDoneSets = hasDoneSets
        self.alternatives = alternatives
    }
}

/// The exercises offered when one is swapped. Pure functions.
public enum SwapCandidates {
    /// The exercises to offer in place of an exercise of a workout.
    ///
    /// **Left out:** archived exercises; exercises that are never suggested
    /// (``ExerciseRecord/isNeverSuggested``: the `neverSuggest` flag, or a deadlift or hip
    /// abduction/adduction machine by name); every exercise the workout already has (the one being
    /// replaced included); and, while the workout's "not feeling well" switch is on, floor
    /// exercises (``ExerciseRecord/isFloorExercise``).
    ///
    /// **Order:** exercises of the same muscle group as the one being replaced come first, by name.
    /// The others follow, grouped by muscle group in the order of ``MuscleGroup``'s cases and by
    /// name inside a group. Names are compared without regard to case; equal names are ordered by
    /// id, so the order never depends on the order of the library.
    ///
    /// **Last result:** from
    /// ``History/lastResult(of:planDayID:loadType:in:before:includeDeloads:)`` with the workout's
    /// plan day and the history before the workout's start, **without lighter (deload) weeks**. It
    /// is the session ``WorkoutEditor/swapExercise(_:with:in:history:now:idGenerator:)`` prefills
    /// the new sets from, so the list and the sets after the swap show the same numbers.
    ///
    /// When the exercise being replaced is not in the library its muscle group is not known: every
    /// candidate is then listed as another muscle group.
    ///
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to replace.
    ///   - workout: The workout.
    ///   - exercises: The exercise library.
    ///   - history: All workouts, in any order.
    /// - Returns: The candidates in the order to show them; empty when the workout has no exercise
    ///   with that id.
    public static func candidates(
        forExercise workoutExerciseID: UUID,
        in workout: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord]
    ) -> [SwapCandidate] {
        guard let entry = workout.exercises.first(where: { $0.id == workoutExerciseID }) else { return [] }
        let muscleGroup = exercises.first { $0.id == entry.exerciseID }?.muscleGroup
        return candidates(
            replacing: muscleGroup,
            in: workout,
            exercises: exercises,
            history: History.chronological(history, before: workout.startedAt)
        )
    }

    /// The floor exercises of a workout with what can replace them, for rule 9.
    ///
    /// While the workout's "not feeling well" switch is on, every entry whose exercise is done
    /// lying on the floor is listed, in workout order, with the candidates of the same muscle group
    /// (none of which is a floor exercise). While the switch is off the list is empty.
    ///
    /// - Parameters:
    ///   - workout: The workout.
    ///   - exercises: The exercise library.
    ///   - history: All workouts, in any order.
    public static func floorExercises(
        in workout: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord]
    ) -> [FloorExerciseAlternatives] {
        guard workout.notFeelingWell else { return [] }
        let library = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let done = History.chronological(history, before: workout.startedAt)
        return workout.orderedExercises.compactMap { entry in
            guard let exercise = library[entry.exerciseID], exercise.isFloorExercise else { return nil }
            let alternatives = candidates(replacing: exercise.muscleGroup, in: workout, exercises: exercises, history: done)
                .filter(\.isSameMuscleGroup)
            return FloorExerciseAlternatives(
                workoutExerciseID: entry.id,
                exercise: exercise,
                hasDoneSets: !entry.doneSets.isEmpty,
                alternatives: alternatives
            )
        }
    }

    // MARK: Internals

    /// The candidates for replacing an exercise of `muscleGroup` (`nil`: not known) in `workout`.
    /// `history` holds the finished workouts started before the workout.
    private static func candidates(
        replacing muscleGroup: MuscleGroup?,
        in workout: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord]
    ) -> [SwapCandidate] {
        let inWorkout = Set(workout.exercises.map(\.exerciseID))
        var seen: Set<UUID> = []
        let offered = exercises.filter { exercise in
            guard !exercise.isArchived, !exercise.isNeverSuggested, !inWorkout.contains(exercise.id) else {
                return false
            }
            guard !(workout.notFeelingWell && exercise.isFloorExercise) else { return false }
            return seen.insert(exercise.id).inserted
        }
        let groupRank = Dictionary(
            MuscleGroup.allCases.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first }
        )
        func rank(_ exercise: ExerciseRecord) -> Int {
            exercise.muscleGroup == muscleGroup ? -1 : (groupRank[exercise.muscleGroup] ?? Int.max)
        }
        let sorted = offered.sorted { lhs, rhs in
            let lhsRank = rank(lhs)
            let rhsRank = rank(rhs)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            let lhsName = lhs.name.lowercased()
            let rhsName = rhs.name.lowercased()
            if lhsName != rhsName { return lhsName < rhsName }
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return sorted.map { exercise in
            SwapCandidate(
                exercise: exercise,
                isSameMuscleGroup: exercise.muscleGroup == muscleGroup,
                lastResult: History.lastResult(
                    of: exercise.id,
                    planDayID: workout.planDayID,
                    loadType: exercise.loadType,
                    in: history,
                    before: workout.startedAt,
                    includeDeloads: false
                )
            )
        }
    }
}
