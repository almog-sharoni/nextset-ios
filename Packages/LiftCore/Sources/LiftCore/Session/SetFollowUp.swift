import Foundation

// Session: changing the weight or reps of a set takes the later sets with it.
//
// When the weight or the reps of a set are changed, before or while logging, every **later** set of
// the same exercise entry that
//
// - is not marked done,
// - has the same set type, and
// - held the same value as the changed set had before (both blank counts as the same)
//
// gets the new value too. Warm-up sets never follow and a change of a warm-up set moves nothing.
// What moved is returned, so that one step puts it back (the edited set keeps its new value).

/// The new value of one field of a set.
public enum SetValueChange: Hashable, Sendable {
    case weight(Double?)
    case reps(Int?)
}

/// One set that followed a change, with what it held before and after.
public struct FollowedSet: Hashable, Sendable {
    public var setID: UUID
    public var previousWeightKg: Double?
    public var previousReps: Int?
    public var weightKg: Double?
    public var reps: Int?
}

/// The sets that followed a change: what "Undo" puts back.
public struct SetFollowUp: Hashable, Sendable {
    /// The ``WorkoutExerciseRecord/id`` the sets belong to.
    public var workoutExerciseID: UUID
    /// The followers, in set order. Never empty.
    public var sets: [FollowedSet]

    /// This follow-up and a later one of the same exercise as one: undoing it restores what the sets
    /// held before the first change. For several taps on + in a row. A follow-up of another exercise
    /// replaces this one.
    public func merging(_ later: SetFollowUp) -> SetFollowUp {
        guard later.workoutExerciseID == workoutExerciseID else { return later }
        var merged = self
        for next in later.sets {
            if let index = merged.sets.firstIndex(where: { $0.setID == next.setID }) {
                merged.sets[index].weightKg = next.weightKg
                merged.sets[index].reps = next.reps
            } else {
                merged.sets.append(next)
            }
        }
        return merged
    }
}

/// The result of ``WorkoutEditor/changeSet(_:to:in:now:)``.
public struct SetChange: Hashable, Sendable {
    public var workout: WorkoutRecord
    /// `nil` when no other set moved.
    public var followUp: SetFollowUp?

    public init(workout: WorkoutRecord, followUp: SetFollowUp?) {
        self.workout = workout
        self.followUp = followUp
    }
}

extension WorkoutEditor {
    /// Changes the weight or reps of a set and lets the later open sets that had the same planned
    /// value follow (see the rules at the top of this file). Values are cleaned as in
    /// ``updateSet(_:in:now:_:)``.
    public static func changeSet(
        _ setID: UUID,
        to change: SetValueChange,
        in workout: WorkoutRecord,
        now: Date
    ) -> SetChange {
        guard let entry = workout.exercises.first(where: { $0.sets.contains { $0.id == setID } }) else {
            return SetChange(workout: workout, followUp: nil)
        }
        let ordered = entry.orderedSets
        guard let index = ordered.firstIndex(where: { $0.id == setID }) else {
            return SetChange(workout: workout, followUp: nil)
        }
        let before = ordered[index]
        var result = updateSet(setID, in: workout, now: now) { apply(change, to: &$0) }
        guard result != workout, before.type != .warmup else {
            return SetChange(workout: result, followUp: nil)
        }
        var followed: [FollowedSet] = []
        for set in ordered[(index + 1)...] where !set.isDone && set.type == before.type {
            let matches: Bool
            switch change {
            case .weight: matches = isSame(set.weightKg, before.weightKg)
            case .reps: matches = set.reps == before.reps
            }
            guard matches else { continue }
            var changed = set
            result = updateSet(set.id, in: result, now: now) {
                apply(change, to: &$0)
                changed = $0
            }
            followed.append(FollowedSet(
                setID: set.id,
                previousWeightKg: set.weightKg, previousReps: set.reps,
                weightKg: changed.weightKg.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil },
                reps: changed.reps.flatMap { $0 >= 0 ? $0 : nil }
            ))
        }
        let followUp = followed.isEmpty ? nil : SetFollowUp(workoutExerciseID: entry.id, sets: followed)
        return SetChange(workout: result, followUp: followUp)
    }

    /// Puts the followers back. A set that was logged or changed again since is left alone.
    public static func revert(_ followUp: SetFollowUp, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        var result = workout
        for followed in followUp.sets {
            result = updateSet(followed.setID, in: result, now: now) { set in
                guard !set.isDone, isSame(set.weightKg, followed.weightKg), set.reps == followed.reps else { return }
                set.weightKg = followed.previousWeightKg
                set.reps = followed.previousReps
            }
        }
        return result
    }

    private static func apply(_ change: SetValueChange, to set: inout SetRecord) {
        switch change {
        case .weight(let weightKg): set.weightKg = weightKg
        case .reps(let reps): set.reps = reps
        }
    }

    private static func isSame(_ lhs: Double?, _ rhs: Double?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (lhs?, rhs?): return Units.isSameWeight(lhs, rhs)
        default: return false
        }
    }
}
