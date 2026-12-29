import Foundation

// When does completing a set start the rest timer, and for how long?
//
// Plain exercise (SPEC, Release 1): every set that is marked done starts the timer with that
// exercise's rest time, whatever the set type.
//
// Superset (SPEC, Release 2: "Supersets that share one rest timer"). Exercises of one workout that
// share a `supersetGroup` are done in rounds: one set of each, then rest.
//
// - The members of a group are ordered by `order`. A group with a single member is a plain exercise.
// - Round r is made of the r-th set of every member, counting only sets that are not warm-ups, in
//   set order. Warm-up sets are not part of rounds: a warm-up set follows the plain rule.
// - Completing a set starts the rest only when its exercise is the LAST member that has a set in
//   that round. So in a group A, B the rest starts after B's set; and when A has three sets and B
//   two, A's third set is alone in round 3 and starts the rest itself.
// - Completing a set of any earlier member starts nothing: the lifter moves straight on, and the
//   decision names the member that comes next in the round.
// - The rule looks only at the set that was just completed. It does not check that the earlier
//   members' sets of the round are done, so doing the exercises out of order cannot leave the
//   lifter without a timer.
// - The shared rest is the LONGEST rest time of the group's members.
// - A rest time of zero or less starts no timer.

/// What to do about the rest timer after a set was marked done.
public enum RestDecision: Hashable, Sendable {
    /// Start the rest timer with this many seconds.
    case start(seconds: Int)
    /// A superset round is not finished: start no timer and go on with the given workout exercise
    /// (a ``WorkoutExerciseRecord/id``).
    case continueSuperset(nextWorkoutExerciseID: UUID)
    /// Start no timer: the rest time is zero, or the set is not part of the workout.
    case noRest

    /// The seconds to rest when the decision is ``start(seconds:)``, otherwise `nil`.
    public var seconds: Int? {
        if case let .start(seconds) = self { return seconds }
        return nil
    }

    /// `true` when the decision is ``start(seconds:)``.
    public var startsTimer: Bool { seconds != nil }
}

/// The rules that connect logging a set with the rest timer. Pure functions.
public enum RestTimerRules {
    /// Decides whether completing the set `setID` should start the rest timer, and for how long.
    /// See the rules at the top of this file.
    /// - Parameters:
    ///   - setID: The ``SetRecord/id`` that was just marked done.
    ///   - workout: The workout that holds the set.
    public static func decision(afterCompletingSet setID: UUID, in workout: WorkoutRecord) -> RestDecision {
        let exercises = workout.orderedExercises
        guard let exercise = exercises.first(where: { $0.sets.contains { $0.id == setID } }),
              let set = exercise.sets.first(where: { $0.id == setID })
        else { return .noRest }

        let members = supersetMembers(of: exercise, among: exercises)
        guard members.count > 1, set.type != .warmup,
              let round = roundSets(of: exercise).firstIndex(where: { $0.id == setID }),
              let position = members.firstIndex(where: { $0.id == exercise.id })
        else {
            return rest(seconds: exercise.restSeconds)
        }
        // The members after this one that still have a set in this round.
        let laterInRound = members[(position + 1)...].filter { roundSets(of: $0).count > round }
        if let next = laterInRound.first {
            return .continueSuperset(nextWorkoutExerciseID: next.id)
        }
        return rest(seconds: members.map(\.restSeconds).max() ?? exercise.restSeconds)
    }

    /// The exercises that form a superset with the workout exercise `workoutExerciseID`, itself
    /// included, ordered by `order`. A single element when the exercise has no `supersetGroup` or
    /// nobody shares it; empty when the workout has no such exercise.
    public static func supersetMembers(of workoutExerciseID: UUID, in workout: WorkoutRecord) -> [WorkoutExerciseRecord] {
        let exercises = workout.orderedExercises
        guard let exercise = exercises.first(where: { $0.id == workoutExerciseID }) else { return [] }
        return supersetMembers(of: exercise, among: exercises)
    }

    /// The rest timer to start after completing the set `setID`, or `nil` when the rules start none.
    ///
    /// The timer is labelled with the exercise of the completed set.
    /// - Parameters:
    ///   - setID: The ``SetRecord/id`` that was just marked done.
    ///   - workout: The workout that holds the set.
    ///   - exerciseName: The name of the set's exercise, for the Lock Screen.
    ///   - now: The current time.
    public static func timer(
        afterCompletingSet setID: UUID,
        in workout: WorkoutRecord,
        exerciseName: String,
        now: Date
    ) -> RestTimerState? {
        guard let seconds = decision(afterCompletingSet: setID, in: workout).seconds,
              let exercise = workout.exercises.first(where: { $0.sets.contains { $0.id == setID } })
        else { return nil }
        return RestTimerState.start(
            duration: TimeInterval(seconds),
            now: now,
            exerciseName: exerciseName,
            exerciseID: exercise.exerciseID,
            workoutID: workout.id,
            workoutExerciseID: exercise.id,
            setID: setID
        )
    }

    // MARK: Internals

    private static func rest(seconds: Int) -> RestDecision {
        seconds > 0 ? .start(seconds: seconds) : .noRest
    }

    private static func supersetMembers(
        of exercise: WorkoutExerciseRecord,
        among exercises: [WorkoutExerciseRecord]
    ) -> [WorkoutExerciseRecord] {
        guard let group = exercise.supersetGroup else { return [exercise] }
        return exercises.filter { $0.supersetGroup == group }
    }

    /// The sets that take part in superset rounds: every set that is not a warm-up, in set order.
    private static func roundSets(of exercise: WorkoutExerciseRecord) -> [SetRecord] {
        exercise.orderedSets.filter { $0.type != .warmup }
    }
}
