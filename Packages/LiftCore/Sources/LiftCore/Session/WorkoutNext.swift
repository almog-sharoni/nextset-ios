import Foundation

// Session: where the workout goes on (docs/DESIGN.md 5.5). One rule for the screen, the Lock Screen and the bar.
//
// 1. A superset of the plan: one set each, the exercise that is furthest behind.
// 2. Taking turns (``TurnTaking``): the other one of the two, while it has a set to do.
// 3. Otherwise the same exercise until its sets are done, then the first one from the top with a set to do.
//
// A warm-up never leads away from its exercise.

/// Which exercise comes after which. Pure functions.
public enum WorkoutNext {
    /// The first other exercise with a set to do: the other one of the pair, those of its superset, then from the top.
    /// `nil`: nothing is left.
    public static func openExercise(
        after entryID: UUID, in workout: WorkoutRecord, turns: TurnTaking? = nil
    ) -> WorkoutExerciseRecord? {
        let partner = turns?.partner(of: entryID).flatMap { id in workout.exercises.first { $0.id == id } }
        return ([partner].compactMap { $0 } + RestTimerRules.supersetMembers(of: entryID, in: workout) + workout.orderedExercises)
            .first { $0.id != entryID && !$0.notDoneSets.isEmpty }
    }

    /// Where to go after a set of `entryID` was logged; `nil`: stay.
    /// - Parameters:
    ///   - decision: What ``RestTimerRules/decision(afterCompletingSet:in:)`` says about that set.
    ///   - turns: ``LoggedWorkout/turns``.
    public static func exercise(
        afterLoggingIn entryID: UUID, wasWarmup: Bool = false, decision: RestDecision, workout: WorkoutRecord, turns: TurnTaking? = nil
    ) -> UUID? {
        guard let entry = workout.exercises.first(where: { $0.id == entryID }) else { return nil }
        if case .continueSuperset(let next) = decision,
           workout.exercises.first(where: { $0.id == next })?.notDoneSets.isEmpty == false {
            return next
        }
        let members = RestTimerRules.supersetMembers(of: entryID, in: workout)
        if members.count > 1, !wasWarmup {
            // The member that is furthest behind, the first of them.
            let open = members.filter { !$0.notDoneSets.isEmpty }
            let next = open.enumerated().min { left, right in
                let a = left.element.countedSets.count(where: \.isDone), b = right.element.countedSets.count(where: \.isDone)
                return (a, left.offset) < (b, right.offset)
            }?.element
            if let next { return next.id == entryID ? nil : next.id }
        }
        if !wasWarmup, let partner = turns?.partner(of: entryID),
           workout.exercises.first(where: { $0.id == partner })?.notDoneSets.isEmpty == false {
            return partner
        }
        if !entry.notDoneSets.isEmpty { return nil }
        return openExercise(after: entryID, in: workout, turns: turns)?.id
    }
}

/// A set that is to be done, with its exercise: "Bench press, set 3".
public struct UpcomingSet: Hashable, Sendable {
    /// ``WorkoutExerciseRecord/id``.
    public var workoutExerciseID: UUID
    /// ``ExerciseRecord/id``.
    public var exerciseID: UUID
    /// ``SetRecord/id``.
    public var setID: UUID
    /// Its number among the sets that are not warm-ups, from 1; `nil` for a warm-up.
    public var number: Int?

    init?(_ entry: WorkoutExerciseRecord) {
        guard let set = entry.notDoneSets.first else { return nil }
        workoutExerciseID = entry.id
        exerciseID = entry.exerciseID
        setID = set.id
        number = entry.countedSets.firstIndex { $0.id == set.id }.map { $0 + 1 }
    }
}
