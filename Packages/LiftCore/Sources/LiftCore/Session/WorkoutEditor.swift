import Foundation

// Session: editing a workout (ARCHITECTURE 3.2).
//
// Every function takes a workout and returns the changed workout; nothing is edited in place and
// nothing outside the workout (plan, library, history) is ever changed. The same functions serve
// the workout being logged and a past workout being edited.
//
// `updatedAt` (the backup merge relies on it, see `MergePlan`):
//
// - A record whose own fields change gets `updatedAt = now`.
// - A parent gets `updatedAt = now` when a child is added to it or removed from it: the workout
//   exercise for its sets, the workout for its exercises.
// - Nothing else is touched. Editing a set does not touch its exercise or the workout.
// - A call that changes nothing (unknown id, same value again) returns the workout exactly as it
//   was given, `updatedAt` included.
//
// Order:
//
// - Removing an exercise or a set leaves the `order` of the others alone (a gap is harmless and
//   putting the removed record back restores its place: that is how "undo" works).
// - Inserting in the middle or moving renumbers the exercises `0, 1, 2 …`; only the exercises whose
//   `order` really changes are touched.
// - `order` values are unique among the sets of an exercise and among the exercises of a workout
//   after every function here. Putting a removed record back when its old `order` has been taken
//   in the meantime (something was added or moved after the removal) inserts it at its old place
//   and renumbers its siblings `0, 1, 2 …`.
//
// Rule 7 (at most two increases recommended per workout) depends on which exercises a workout has
// and in which order, so it is applied again after every change of that kind. An exercise whose
// notice flag changes because of it counts as changed. What has started comes first and keeps its
// flag: it counts when it went up, and not when it stayed at last time's weight. So an exercise that
// moves ahead because it was logged early (`logSet`) does not take the notice, or a prefilled
// increase, to another one unless it really went up.
//
// Who writes an increase into a set: only the building of an entry (start of the workout, add,
// swap) and `applySuggestion`. Every later automatic change of sets ("not feeling well", lighter
// week, rule 7 after a swap) moves them only to conservative values: last time's, or the lighter
// week's. So an increase the lifter did not see prefilled or take is never one tap from the log.
//
// Suggestions of exercises added later look at the history **before the workout's start**, not
// before `now`, so that editing a past workout compares with what came before it.

// MARK: - Results

/// The result of ``WorkoutEditor/addExercise(_:to:history:now:plannedSets:idGenerator:)``.
public struct ExerciseAddition: Hashable, Sendable {
    /// The workout with the exercise added.
    public var workout: WorkoutRecord
    /// The ``WorkoutExerciseRecord/id`` of the exercise that was added.
    public var workoutExerciseID: UUID

    /// Creates the result.
    public init(workout: WorkoutRecord, workoutExerciseID: UUID) {
        self.workout = workout
        self.workoutExerciseID = workoutExerciseID
    }
}

/// The result of ``WorkoutEditor/swapExercise(_:with:in:history:now:idGenerator:)``.
public struct ExerciseSwap: Hashable, Sendable {
    /// The workout after the swap.
    public var workout: WorkoutRecord
    /// The ``WorkoutExerciseRecord/id`` of the exercise that was put in.
    public var newWorkoutExerciseID: UUID
    /// `true` when the exercise that was swapped out had sets marked done and therefore stays in
    /// the workout, with the new exercise right after it. `false` when it was replaced.
    public var keptOriginal: Bool

    /// Creates the result.
    public init(workout: WorkoutRecord, newWorkoutExerciseID: UUID, keptOriginal: Bool) {
        self.workout = workout
        self.newWorkoutExerciseID = newWorkoutExerciseID
        self.keptOriginal = keptOriginal
    }
}

/// The result of ``WorkoutEditor/markSetDone(_:in:now:)``.
public struct SetCompletion: Hashable, Sendable {
    /// The workout with the set marked done.
    public var workout: WorkoutRecord
    /// What to do about the rest timer (``RestTimerRules``, superset rule included).
    /// ``RestDecision/noRest`` when nothing was marked: the set is not in the workout or was
    /// already done.
    public var restDecision: RestDecision

    /// Creates the result.
    public init(workout: WorkoutRecord, restDecision: RestDecision) {
        self.workout = workout
        self.restDecision = restDecision
    }
}

// MARK: - WorkoutEditor

/// Edits a workout: exercises, sets, done marks, suggestions and the "not feeling well" switch.
///
/// Pure functions over ``WorkoutRecord``. See the top of this file for how `updatedAt` and `order`
/// are kept. Fields that have no rule (the workout's notes, name, heart rate, cardio) are plain
/// assignments by the caller, who then sets the workout's `updatedAt`.
public enum WorkoutEditor {
    // MARK: Exercises

    /// Adds an exercise that is not part of the plan to the end of a workout. The plan is not
    /// changed; the new entry has ``WorkoutExerciseRecord/isFromPlan`` `false`.
    ///
    /// The entry takes the exercise's own rep range, rest time, weight step and remembered machine
    /// setting. Its suggestion is computed like at the start of a workout (same plan day first,
    /// else anywhere) from the history before the workout's start, and its sets are prefilled the
    /// same way (see ``WorkoutBuilder``).
    ///
    /// When that makes the entry the third increase of the workout (rule 7), its suggestion carries
    /// the notice and its sets hold last time's values, not the increase.
    ///
    /// Adding an exercise the workout already has is allowed: it becomes a second entry.
    ///
    /// - Parameters:
    ///   - exercise: The exercise to add.
    ///   - workout: The workout.
    ///   - history: All workouts, in any order. Only finished ones started before the workout are read.
    ///   - now: The current time, for `updatedAt`.
    ///   - plannedSets: The number of working sets. `nil` takes the number planned the last time the
    ///     exercise was done, or ``WorkoutBuilder/defaultPlannedSets`` when it was never done.
    ///   - idGenerator: Supplies the id of the entry, then of its sets; random ids by default.
    /// - Returns: The changed workout and the id of the new entry.
    public static func addExercise(
        _ exercise: ExerciseRecord,
        to workout: WorkoutRecord,
        history: [WorkoutRecord],
        now: Date,
        plannedSets: Int? = nil,
        unit: WeightUnit = .kg,
        idGenerator: () -> UUID = { UUID() }
    ) -> ExerciseAddition {
        let order = (workout.exercises.map(\.order).max() ?? -1) + 1
        let sequence = workout.orderedExercises.map(\.exerciseID) + [exercise.id]
        let entry = newEntry(
            of: exercise, order: order, plannedSets: plannedSets, supersetGroup: nil,
            at: sequence.count - 1, among: sequence,
            in: workout, history: history, now: now, unit: unit, idGenerator: idGenerator
        )
        var result = workout
        result.exercises.append(entry)
        result.updatedAt = now
        return ExerciseAddition(
            workout: applyingIncreaseLimit(to: result, from: workout, history: history, now: now),
            workoutExerciseID: entry.id
        )
    }

    /// Swaps an exercise of a workout for another one, keeping its place.
    ///
    /// The new entry takes the place (`order`), the planned sets and the superset group of the old
    /// one. Rep range, rest time, weight step and machine setting are the new exercise's own, its
    /// suggestion and prefilled sets are computed as in
    /// ``addExercise(_:to:history:now:plannedSets:idGenerator:)``, and it is not from the plan
    /// (``WorkoutExerciseRecord/isFromPlan`` `false`). The plan is not changed.
    ///
    /// What happens to the old entry depends on whether work was logged on it:
    ///
    /// - **No set marked done:** it is removed and the new entry replaces it.
    /// - **At least one set marked done:** it stays, with its done sets exactly as they are, so
    ///   that nothing logged is lost, and the new entry is inserted right after it. The exercises
    ///   after it move down one place. The old entry's sets that are **not done** are removed: the
    ///   lifter has moved on to the new exercise, and in a superset the rounds that are left belong
    ///   to the new entry (``RestTimerRules`` sends the lifter there, not back to the old one).
    ///
    /// Rule 7 is applied again over the workout. An exercise further down whose increase thereby
    /// becomes the third one, and whose sets still hold the prefilled increase, goes back to last
    /// time's values.
    ///
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to swap out.
    ///   - exercise: The exercise to put in.
    ///   - workout: The workout.
    ///   - history: All workouts, in any order.
    ///   - now: The current time, for `updatedAt`.
    ///   - idGenerator: Supplies the id of the new entry, then of its sets; random ids by default.
    /// - Returns: The changed workout, the id of the new entry and whether the old entry was kept;
    ///   `nil` when the workout has no exercise with that id (nothing was changed).
    public static func swapExercise(
        _ workoutExerciseID: UUID,
        with exercise: ExerciseRecord,
        in workout: WorkoutRecord,
        history: [WorkoutRecord],
        now: Date,
        unit: WeightUnit = .kg,
        idGenerator: () -> UUID = { UUID() }
    ) -> ExerciseSwap? {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }) else { return nil }
        let old = workout.exercises[index]
        let keepOriginal = !old.doneSets.isEmpty
        let ordered = workout.orderedExercises
        let position = ordered.firstIndex { $0.id == old.id } ?? ordered.count - 1
        // The exercises of the workout as they will be, to tell which occurrence the new entry is.
        var exerciseIDs = ordered.map(\.exerciseID)
        let place = keepOriginal ? position + 1 : position
        if keepOriginal {
            exerciseIDs.insert(exercise.id, at: place)
        } else {
            exerciseIDs[place] = exercise.id
        }
        let entry = newEntry(
            of: exercise, order: old.order, plannedSets: old.plannedSets, supersetGroup: old.supersetGroup,
            at: place, among: exerciseIDs,
            in: workout, history: history, now: now, unit: unit, idGenerator: idGenerator
        )
        var result = workout
        result.updatedAt = now
        if keepOriginal {
            if old.sets.contains(where: { !$0.isDone }) {
                result.exercises[index].sets.removeAll { !$0.isDone }
                result.exercises[index].updatedAt = now
            }
            var sequence = ordered.map(\.id)
            sequence.insert(entry.id, at: position + 1)
            result.exercises.insert(entry, at: index + 1)
            renumber(&result, sequence: sequence, now: now)
        } else {
            result.exercises[index] = entry
        }
        return ExerciseSwap(
            workout: applyingIncreaseLimit(to: result, from: workout, history: history, now: now),
            newWorkoutExerciseID: entry.id,
            keptOriginal: keepOriginal
        )
    }

    /// Removes an exercise, with all its sets, from a workout. The other exercises keep their
    /// `order`. To undo, put the removed record back with ``restoreExercise(_:to:now:)``.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to remove.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such exercise.
    public static func removeExercise(_ workoutExerciseID: UUID, from workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        guard workout.exercises.contains(where: { $0.id == workoutExerciseID }) else { return workout }
        var result = workout
        result.exercises.removeAll { $0.id == workoutExerciseID }
        result.updatedAt = now
        return applyingIncreaseLimit(to: result, now: now)
    }

    /// Puts back an exercise that was removed (undo): the record returns as it was, with its id,
    /// its `order` and its sets, so it takes its old place.
    ///
    /// When another exercise has taken its `order` since the removal (one was added, swapped in or
    /// moved), the record is inserted **before** the first exercise whose `order` is not smaller
    /// than its own, and the exercises are renumbered `0, 1, 2 …` (only those whose `order` changes
    /// are touched). `order` values therefore stay unique, and the result does not depend on the
    /// order of the array.
    ///
    /// Rule 7 is applied again, which only moves the notice flag: sets are not changed here.
    /// - Parameters:
    ///   - exercise: The removed record, as it was before
    ///     ``removeExercise(_:from:now:)``.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it already has an exercise with
    ///   that id.
    public static func restoreExercise(_ exercise: WorkoutExerciseRecord, to workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        guard !workout.exercises.contains(where: { $0.id == exercise.id }) else { return workout }
        var restored = exercise
        restored.updatedAt = now
        var result = workout
        if workout.exercises.contains(where: { $0.order == exercise.order }) {
            let ordered = workout.orderedExercises
            var sequence = ordered.map(\.id)
            sequence.insert(exercise.id, at: ordered.firstIndex { $0.order >= exercise.order } ?? ordered.count)
            result.exercises.append(restored)
            renumber(&result, sequence: sequence, now: now)
        } else {
            result.exercises.append(restored)
        }
        result.updatedAt = now
        return applyingIncreaseLimit(to: result, now: now)
    }

    /// Moves one exercise to another place in the workout.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to move.
    ///   - index: The place the exercise has afterwards, counted from 0 in workout order. Values
    ///     outside the list are clamped to its ends.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such exercise or the
    ///   exercise is already there.
    public static func moveExercise(_ workoutExerciseID: UUID, toIndex index: Int, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        var sequence = workout.orderedExercises.map(\.id)
        guard let from = sequence.firstIndex(of: workoutExerciseID) else { return workout }
        sequence.remove(at: from)
        sequence.insert(workoutExerciseID, at: min(max(0, index), sequence.count))
        return reordered(workout, sequence: sequence, now: now)
    }

    /// Moves exercises the way a list's drag-and-drop reports it (`onMove` in SwiftUI): the
    /// exercises at `offsets` are taken out and inserted, in their order, before the exercise that
    /// was at `destination`.
    /// - Parameters:
    ///   - offsets: Positions in workout order (``WorkoutRecord/orderedExercises``). Positions
    ///     outside the list are ignored.
    ///   - destination: The position to insert before, `0 … count`. Clamped to that range.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when the order stays the same.
    public static func moveExercises(
        fromOffsets offsets: IndexSet,
        toOffset destination: Int,
        in workout: WorkoutRecord,
        now: Date
    ) -> WorkoutRecord {
        let sequence = workout.orderedExercises.map(\.id)
        let valid = offsets.filter { sequence.indices.contains($0) }
        guard !valid.isEmpty else { return workout }
        let target = min(max(0, destination), sequence.count)
        let moving = valid.map { sequence[$0] }
        let movingIDs = Set(moving)
        var remaining = sequence.filter { !movingIDs.contains($0) }
        let insertion = target - valid.count { $0 < target }
        remaining.insert(contentsOf: moving, at: min(max(0, insertion), remaining.count))
        return reordered(workout, sequence: remaining, now: now)
    }

    /// Puts the exercises of a workout into a given order.
    /// - Parameters:
    ///   - workout: The workout.
    ///   - ids: ``WorkoutExerciseRecord/id`` values in the wanted order. Exercises that are not
    ///     listed follow after the listed ones, in their present order. Unknown ids and repeats are
    ///     ignored.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when the order stays the same.
    public static func reorderExercises(in workout: WorkoutRecord, order ids: [UUID], now: Date) -> WorkoutRecord {
        let present = workout.orderedExercises.map(\.id)
        let known = Set(present)
        var seen: Set<UUID> = []
        var sequence = ids.filter { known.contains($0) && seen.insert($0).inserted }
        sequence.append(contentsOf: present.filter { !seen.contains($0) })
        return reordered(workout, sequence: sequence, now: now)
    }

    /// Changes fields of an exercise of a workout: notes, machine, planned sets, rep range, rest
    /// time, weight step, superset group, or whether the suggestion was accepted.
    ///
    /// The closure edits a copy. Its changes to `id`, `exerciseID`, `order`, `sets` and `updatedAt`
    /// are discarded: identity never changes here, and order and sets have their own functions. A
    /// blank machine text is stored as `nil`.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to edit.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    ///   - edit: The change to make.
    /// - Returns: The changed workout; the workout as given when it has no such exercise or the
    ///   closure changed nothing.
    public static func updateExercise(
        _ workoutExerciseID: UUID,
        in workout: WorkoutRecord,
        now: Date,
        _ edit: (inout WorkoutExerciseRecord) -> Void
    ) -> WorkoutRecord {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }) else { return workout }
        let original = workout.exercises[index]
        var edited = original
        edit(&edited)
        edited.id = original.id
        edited.exerciseID = original.exerciseID
        edited.order = original.order
        edited.sets = original.sets
        edited.updatedAt = original.updatedAt
        edited.machine = SessionPrefill.nonEmpty(edited.machine)
        guard edited != original else { return workout }
        edited.updatedAt = now
        var result = workout
        result.exercises[index] = edited
        return result
    }

    // MARK: Sets

    /// Adds a set to the end of an exercise. It copies the weight, reps and type of the exercise's
    /// last set (in set order), so that one more set of the same takes one tap. RIR is `nil` and the
    /// set is not done. An exercise without sets gets a blank working set.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to add the set to.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    ///   - type: The set type; `nil` copies the type of the last set (working when there is none).
    ///   - idGenerator: Supplies the set's id; a random id by default.
    /// - Returns: The changed workout (the new set is the last of
    ///   ``WorkoutExerciseRecord/orderedSets``); the workout as given when it has no such exercise.
    public static func addSet(
        toExercise workoutExerciseID: UUID,
        in workout: WorkoutRecord,
        now: Date,
        type: SetType? = nil,
        idGenerator: () -> UUID = { UUID() }
    ) -> WorkoutRecord {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }) else { return workout }
        let previous = workout.exercises[index].orderedSets.last
        let set = SetRecord(
            id: idGenerator(),
            order: (workout.exercises[index].sets.map(\.order).max() ?? -1) + 1,
            type: type ?? previous?.type ?? .working,
            weightKg: previous?.weightKg,
            reps: previous?.reps,
            rir: nil,
            completedAt: nil,
            updatedAt: now
        )
        var result = workout
        result.exercises[index].sets.append(set)
        result.exercises[index].updatedAt = now
        return result
    }

    /// Removes a set. The other sets keep their `order`. To undo, put the removed record back with
    /// ``restoreSet(_:toExercise:in:now:)``.
    /// - Parameters:
    ///   - setID: The ``SetRecord/id`` to remove.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such set.
    public static func removeSet(_ setID: UUID, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        guard let location = location(ofSet: setID, in: workout) else { return workout }
        var result = workout
        result.exercises[location.exercise].sets.remove(at: location.set)
        result.exercises[location.exercise].updatedAt = now
        return result
    }

    /// Puts back a set that was removed (undo): the record returns as it was, with its id, `order`,
    /// values and done mark, so it takes its old place.
    ///
    /// When another set has taken its `order` since the removal (a set was added), the record is
    /// inserted **before** the first set whose `order` is not smaller than its own, and the sets of
    /// the exercise are renumbered `0, 1, 2 …` (only those whose `order` changes are touched).
    /// `order` values therefore stay unique.
    /// - Parameters:
    ///   - set: The removed record, as it was before ``removeSet(_:in:now:)``.
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` it belonged to.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such exercise or already
    ///   holds a set with that id.
    public static func restoreSet(
        _ set: SetRecord,
        toExercise workoutExerciseID: UUID,
        in workout: WorkoutRecord,
        now: Date
    ) -> WorkoutRecord {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }),
              location(ofSet: set.id, in: workout) == nil
        else { return workout }
        var restored = set
        restored.updatedAt = now
        var result = workout
        if workout.exercises[index].sets.contains(where: { $0.order == set.order }) {
            let ordered = workout.exercises[index].orderedSets
            var sequence = ordered.map(\.id)
            sequence.insert(set.id, at: ordered.firstIndex { $0.order >= set.order } ?? ordered.count)
            result.exercises[index].sets.append(restored)
            for setIndex in result.exercises[index].sets.indices {
                let id = result.exercises[index].sets[setIndex].id
                guard let place = sequence.firstIndex(of: id), result.exercises[index].sets[setIndex].order != place else {
                    continue
                }
                result.exercises[index].sets[setIndex].order = place
                result.exercises[index].sets[setIndex].updatedAt = now
            }
        } else {
            result.exercises[index].sets.append(restored)
        }
        result.exercises[index].updatedAt = now
        return result
    }

    /// Puts back a removed set even when its exercise entry is gone (the workout was finished or the
    /// exercise swapped while the undo was offered): the entry comes back with this set alone.
    /// - Parameters:
    ///   - set: The removed record.
    ///   - entry: The exercise entry as it was before the removal.
    public static func restoreSet(
        _ set: SetRecord,
        from entry: WorkoutExerciseRecord,
        in workout: WorkoutRecord,
        now: Date
    ) -> WorkoutRecord {
        guard location(ofSet: set.id, in: workout) == nil else { return workout }
        if workout.exercises.contains(where: { $0.id == entry.id }) {
            return restoreSet(set, toExercise: entry.id, in: workout, now: now)
        }
        var rebuilt = entry
        var restored = set
        restored.updatedAt = now
        rebuilt.sets = [restored]
        return restoreExercise(rebuilt, to: workout, now: now)
    }

    /// Changes fields of a set: weight, reps, RIR, type.
    ///
    /// The closure edits a copy. Its changes to `id`, `order` and `updatedAt` are discarded. The
    /// values are cleaned: RIR goes onto the allowed grid (``RIR/normalized(_:)``), and a weight
    /// that is not a finite number or is negative, or negative reps, become `nil` (blank): a value
    /// that cannot be right is never stored as a number.
    ///
    /// The done mark can be changed here too, but ``markSetDone(_:in:now:)`` is the function that
    /// also says what the rest timer should do.
    /// - Parameters:
    ///   - setID: The ``SetRecord/id`` to edit.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    ///   - edit: The change to make.
    /// - Returns: The changed workout; the workout as given when it has no such set or the closure
    ///   changed nothing.
    public static func updateSet(
        _ setID: UUID,
        in workout: WorkoutRecord,
        now: Date,
        _ edit: (inout SetRecord) -> Void
    ) -> WorkoutRecord {
        guard let location = location(ofSet: setID, in: workout) else { return workout }
        let original = workout.exercises[location.exercise].sets[location.set]
        var edited = original
        edit(&edited)
        edited.id = original.id
        edited.order = original.order
        edited.updatedAt = original.updatedAt
        edited.rir = RIR.normalized(edited.rir)
        edited.weightKg = edited.weightKg.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        edited.reps = edited.reps.flatMap { $0 >= 0 ? $0 : nil }
        guard edited != original else { return workout }
        edited.updatedAt = now
        var result = workout
        result.exercises[location.exercise].sets[location.set] = edited
        return result
    }

    /// Marks a set done at `now` and says what the rest timer should do.
    ///
    /// The decision comes from ``RestTimerRules/decision(afterCompletingSet:in:)``: a plain exercise
    /// starts its rest time; in a superset the rest starts only after the last exercise of the
    /// round, with the longest rest time of the group, and until then the decision names the
    /// exercise to go on with.
    ///
    /// The set's weight, reps and RIR are stored as they are: a set that matches the prefilled
    /// values is logged with this one call. A set that is already done is left alone (its time is
    /// not moved) and no timer is started. When a past workout is edited the caller ignores the
    /// decision.
    /// - Parameters:
    ///   - setID: The ``SetRecord/id`` to mark.
    ///   - workout: The workout.
    ///   - now: The current time: the set's `completedAt` and `updatedAt`.
    /// - Returns: The changed workout and the rest decision.
    public static func markSetDone(
        _ setID: UUID,
        in workout: WorkoutRecord,
        now: Date,
        previousCompletion: Date? = nil
    ) -> SetCompletion {
        guard let location = location(ofSet: setID, in: workout),
              !workout.exercises[location.exercise].sets[location.set].isDone
        else {
            return SetCompletion(workout: workout, restDecision: .noRest)
        }
        var result = workout
        // A set of a finished workout was not lifted now: it keeps its time, or gets one from
        // inside the workout.
        result.exercises[location.exercise].sets[location.set].completedAt = workout.isDone
            ? previousCompletion ?? timeInside(workout, forSet: setID)
            : now
        result.exercises[location.exercise].sets[location.set].updatedAt = now
        return SetCompletion(
            workout: result,
            restDecision: RestTimerRules.decision(afterCompletingSet: setID, in: result)
        )
    }

    /// A completion time for a set ticked in a finished workout: that of the done set before it in
    /// workout order, else of the first done set after it, else the end (or start) of the workout.
    private static func timeInside(_ workout: WorkoutRecord, forSet setID: UUID) -> Date {
        let sets = workout.orderedExercises.flatMap(\.orderedSets)
        let index = sets.firstIndex { $0.id == setID } ?? sets.count
        return sets[..<index].reversed().lazy.compactMap(\.completedAt).first
            ?? sets[index...].lazy.compactMap(\.completedAt).first
            ?? workout.endedAt ?? workout.startedAt
    }

    /// Takes the done mark off a set. Its weight, reps and RIR stay.
    /// - Parameters:
    ///   - setID: The ``SetRecord/id`` to change.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such set or the set is
    ///   not done.
    public static func markSetUndone(_ setID: UUID, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        guard let location = location(ofSet: setID, in: workout),
              workout.exercises[location.exercise].sets[location.set].isDone
        else { return workout }
        var result = workout
        result.exercises[location.exercise].sets[location.set].completedAt = nil
        result.exercises[location.exercise].sets[location.set].updatedAt = now
        return result
    }

    // MARK: Suggestions

    /// Takes the suggestion of an exercise: writes it into the working sets that are not done yet
    /// and records ``WorkoutExerciseRecord/suggestionAccepted`` `true`.
    ///
    /// - An increase, and the lighter weight of a planned lighter week, set the suggested weight
    ///   and the bottom of the rep range on those sets (what ``WorkoutBuilder`` prefills). This is
    ///   also how an increase beyond the two recommended per workout (rule 7) is taken: it is never
    ///   prefilled, but it is allowed.
    /// - Any other suggestion with a weight (keep the weight) sets the weight and leaves the reps.
    /// - A suggestion without a weight (no history) changes no set.
    ///
    /// Sets that are done, and warm-up, drop and failure sets, are never changed.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id``.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such exercise or the
    ///   exercise has no suggestion.
    public static func applySuggestion(toExercise workoutExerciseID: UUID, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }),
              let suggestion = workout.exercises[index].suggestion
        else { return workout }
        let target = SessionPrefill.target(of: suggestion, beyondRecommended: true)
        let weightKg = target?.weightKg ?? suggestion.weightKg.flatMap { $0.isFinite ? $0 : nil }
        return settingOpenWorkingSets(
            ofExerciseAt: index, in: workout, weightKg: weightKg, reps: target?.reps, accepted: true, now: now
        )
    }

    /// Takes the alternative weight of a suggestion instead of the suggestion itself (rule 6: after
    /// an increase that was too hard, the previous weight is offered as well). Writes
    /// ``Suggestion/alternativeWeightKg`` into the working sets that are not done yet, leaves their
    /// reps, and records ``WorkoutExerciseRecord/suggestionAccepted`` `false`.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id``.
    ///   - workout: The workout.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when it has no such exercise or its
    ///   suggestion offers no alternative.
    public static func acceptAlternative(forExercise workoutExerciseID: UUID, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }),
              let alternative = workout.exercises[index].suggestion?.alternativeWeightKg, alternative.isFinite
        else { return workout }
        return settingOpenWorkingSets(
            ofExerciseAt: index, in: workout, weightKg: alternative, reps: nil, accepted: false, now: now
        )
    }

    // MARK: Not feeling well and lighter week

    /// Switches "not feeling well" on or off for a workout (rule 9) and brings the suggestions and
    /// the untouched prefilled sets in line with it.
    ///
    /// - **Every** exercise of the workout gets its suggestion computed again from the history
    ///   before the workout's start, with rule 7 applied over the workout. When a suggestion really
    ///   changes, ``WorkoutExerciseRecord/suggestionAccepted`` goes back to `nil`.
    /// - A working or warm-up set that is **not done** and still holds a value the app put there
    ///   (the value it was prefilled with under the suggestion so far, or last time's value) is
    ///   moved to the **conservative** value for the new suggestion: the lighter weight in a
    ///   planned lighter week, otherwise the weight and reps of last time. Switching on therefore
    ///   replaces a prefilled increase with last time's values.
    /// - Switching **off** never writes an increase into a set. The increase comes back as a
    ///   suggestion, and the lifter takes it with ``applySuggestion(toExercise:in:now:)``. The
    ///   switch cannot know whether a set that holds last time's values was put there by it or
    ///   typed by the lifter, so it does not guess. Switching on and off again leaves a workout
    ///   that never held an increase (a repeated workout, an increase beyond rule 7) exactly as it
    ///   was.
    /// - A set that is done, or that holds any other value, is never touched.
    ///
    /// Which alternatives to offer for floor exercises is answered by ``SwapCandidates``.
    /// - Parameters:
    ///   - isOn: The new value of the switch.
    ///   - workout: The workout.
    ///   - exercises: The exercise library (for the load types). An exercise of the workout that
    ///     is not in it is read as ``LoadType/total``, the enum's fallback: the switch works on
    ///     every exercise, whatever the caller happened to load.
    ///   - history: All workouts, in any order.
    ///   - startOrder: ``WorkoutLog/startOrder``, for an exercise that is listed twice.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when the switch already has that value.
    public static func setNotFeelingWell(
        _ isOn: Bool,
        in workout: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        startOrder: [UUID] = [],
        now: Date,
        unit: WeightUnit = .kg
    ) -> WorkoutRecord {
        settingConditions(
            of: workout, notFeelingWell: isOn, isDeload: workout.isDeload,
            exercises: exercises, history: history, startOrder: startOrder, now: now, unit: unit
        )
    }

    /// Marks a workout as part of a planned lighter week, or takes the mark off, and brings the
    /// suggestions and the untouched prefilled sets in line with it, exactly as
    /// ``setNotFeelingWell(_:in:exercises:history:now:)`` does: switching on moves the untouched
    /// sets to the lighter weight; switching off moves the sets that still hold the lighter weight
    /// back to last time's values (never to an increase).
    /// - Parameters:
    ///   - isDeload: The new value.
    ///   - workout: The workout.
    ///   - exercises: The exercise library (for the load types).
    ///   - history: All workouts, in any order.
    ///   - startOrder: ``WorkoutLog/startOrder``, for an exercise that is listed twice.
    ///   - now: The current time, for `updatedAt`.
    /// - Returns: The changed workout; the workout as given when the mark already has that value.
    public static func setDeload(
        _ isDeload: Bool,
        in workout: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        startOrder: [UUID] = [],
        now: Date,
        unit: WeightUnit = .kg
    ) -> WorkoutRecord {
        settingConditions(
            of: workout, notFeelingWell: workout.notFeelingWell, isDeload: isDeload,
            exercises: exercises, history: history, startOrder: startOrder, now: now, unit: unit
        )
    }

    // MARK: Internals

    /// Where a set is: the index of its exercise in `workout.exercises` and its index in that
    /// exercise's `sets`.
    private static func location(ofSet setID: UUID, in workout: WorkoutRecord) -> (exercise: Int, set: Int)? {
        for (exerciseIndex, exercise) in workout.exercises.enumerated() {
            if let setIndex = exercise.sets.firstIndex(where: { $0.id == setID }) {
                return (exerciseIndex, setIndex)
            }
        }
        return nil
    }

    /// A new entry for an exercise that joins an existing workout (added or swapped in), with its
    /// suggestion and prefilled sets. The suggestion is not yet checked against rule 7.
    /// - Parameters:
    ///   - position: The place of the new entry in `exerciseIDs`.
    ///   - exerciseIDs: The exercises of the workout in workout order as they will be, the new
    ///     entry included (decides which block of last time the entry is compared with).
    private static func newEntry(
        of exercise: ExerciseRecord,
        order: Int,
        plannedSets: Int?,
        supersetGroup: Int?,
        at position: Int,
        among exerciseIDs: [UUID],
        in workout: WorkoutRecord,
        history: [WorkoutRecord],
        now: Date,
        unit: WeightUnit = .kg,
        idGenerator: () -> UUID
    ) -> WorkoutExerciseRecord {
        let basis = ProgressionEngine.bases(
            for: exerciseIDs, planDayID: workout.planDayID, history: history, before: workout.startedAt
        )[position]
        let planned = max(1, plannedSets ?? basis.reference?.plannedSets ?? WorkoutBuilder.defaultPlannedSets)
        var target = ProgressionTarget(exercise: exercise, plannedSets: planned)
        target.unit = unit
        let suggestion = ProgressionEngine.suggest(
            for: target, basis: basis, notFeelingWell: workout.notFeelingWell, isDeload: workout.isDeload
        )
        return SessionPrefill.entry(
            exerciseID: exercise.id,
            order: order,
            machine: exercise.machineSetting,
            plannedSets: planned,
            repMin: target.effectiveRepMin,
            repMax: target.effectiveRepMax,
            restSeconds: exercise.restSeconds,
            stepKg: exercise.stepKg,
            supersetGroup: supersetGroup,
            isFromPlan: false,
            suggestion: suggestion,
            sets: SessionPrefill.sets(plannedSets: planned, suggestion: suggestion, reference: basis.reference),
            now: now,
            idGenerator: idGenerator
        )
    }

    /// Rule 7 over the workout as it is now. An exercise whose notice flag changes is touched.
    ///
    /// With `history`, an exercise whose increase has just become one beyond the recommended two
    /// also has its untouched sets moved from the prefilled increase back to last time's values
    /// (see the top of this file). Without it only the flag moves.
    /// - Parameter previous: The workout before the change. An increase that was beyond the
    ///   recommended two there already keeps its sets: this change is not the reason.
    private static func applyingIncreaseLimit(
        to workout: WorkoutRecord,
        from previous: WorkoutRecord? = nil,
        history: [WorkoutRecord]? = nil,
        now: Date
    ) -> WorkoutRecord {
        let limited = limitingIncreases(in: workout.exercises)
        let alreadyBeyond = Set(
            limitingIncreases(in: previous?.exercises ?? [])
                .filter { $0.suggestion?.exceedsRecommendedIncreases == true }.map(\.id)
        )
        var result = workout
        var bases: [ProgressionEngine.Basis]?
        for index in limited.indices where limited[index].suggestion != workout.exercises[index].suggestion {
            let old = workout.exercises[index].suggestion
            let new = limited[index].suggestion
            result.exercises[index].suggestion = new
            result.exercises[index].updatedAt = now
            guard let history, new?.exceedsRecommendedIncreases == true,
                  !alreadyBeyond.contains(workout.exercises[index].id)
            else { continue }
            if bases == nil { bases = SessionPrefill.bases(of: workout, history: history) }
            result.exercises[index].sets = realignedSets(
                of: workout.exercises[index], from: old, to: new, reference: bases?[index].reference, now: now
            )
        }
        return result
    }

    /// ``ProgressionEngine/limitIncreases(in:max:)`` for a workout that is going on. An exercise with
    /// a done set comes first and keeps its flag: what it says is decided. It counts when its
    /// increase was a recommended one, was taken, or is in one of its working sets.
    private static func limitingIncreases(in exercises: [WorkoutExerciseRecord]) -> [WorkoutExerciseRecord] {
        let ordered = exercises.indices.sorted { lhs, rhs in
            exercises[lhs].order == exercises[rhs].order ? lhs < rhs : exercises[lhs].order < exercises[rhs].order
        }
        let started = ordered.filter { !exercises[$0].doneSets.isEmpty }
        var increases = started.count { index in
            let entry = exercises[index]
            guard let suggestion = entry.suggestion, suggestion.isIncrease else { return false }
            return !suggestion.exceedsRecommendedIncreases || entry.suggestionAccepted == true
                || entry.workingSets.contains { isSameWeight($0.weightKg, suggestion.weightKg) }
        }
        var result = exercises
        for index in ordered where exercises[index].doneSets.isEmpty {
            guard let suggestion = exercises[index].suggestion else { continue }
            if suggestion.isIncrease { increases += 1 }
            result[index].suggestion?.exceedsRecommendedIncreases =
                suggestion.isIncrease && increases > ProgressionEngine.recommendedMaxIncreases
        }
        return result
    }

    /// The sets of an entry after its suggestion changed from `old` to `new`: every working or
    /// warm-up set that is not done and still holds a value the app put there (its prefill under
    /// `old`, or last time's value) gets the conservative value for `new`
    /// (``SessionPrefill/conservativeSets(plannedSets:suggestion:reference:)``). Sets are matched
    /// by their position in set order; a set whose value changes gets `updatedAt = now`.
    private static func realignedSets(
        of entry: WorkoutExerciseRecord,
        from old: Suggestion?,
        to new: Suggestion?,
        reference: ExerciseSession?,
        now: Date
    ) -> [SetRecord] {
        let prefilled = SessionPrefill.sets(plannedSets: entry.plannedSets, suggestion: old, reference: reference)
        let lastTime = SessionPrefill.sets(plannedSets: entry.plannedSets, suggestion: nil, reference: reference)
        let wanted = SessionPrefill.conservativeSets(plannedSets: entry.plannedSets, suggestion: new, reference: reference)
        func holds(_ set: SetRecord, _ value: PrefilledSet) -> Bool {
            set.type == value.type && isSameWeight(set.weightKg, value.weightKg) && set.reps == value.reps
        }
        var sets = entry.sets
        for (position, setID) in entry.orderedSets.map(\.id).enumerated() where position < wanted.count {
            guard let setIndex = sets.firstIndex(where: { $0.id == setID }) else { continue }
            var set = sets[setIndex]
            guard !set.isDone, set.type == wanted[position].type,
                  holds(set, prefilled[position]) || holds(set, lastTime[position])
            else { continue }
            let untouched = set
            set.weightKg = wanted[position].weightKg
            set.reps = wanted[position].reps
            guard set != untouched else { continue }
            set.updatedAt = now
            sets[setIndex] = set
        }
        return sets
    }

    /// Numbers the exercises `0, 1, 2 …` in the order of `sequence`, touching only those whose
    /// `order` changes.
    private static func renumber(_ workout: inout WorkoutRecord, sequence: [UUID], now: Date) {
        var position: [UUID: Int] = [:]
        for (index, id) in sequence.enumerated() where position[id] == nil { position[id] = index }
        for index in workout.exercises.indices {
            guard let place = position[workout.exercises[index].id], workout.exercises[index].order != place else {
                continue
            }
            workout.exercises[index].order = place
            workout.exercises[index].updatedAt = now
        }
    }

    /// The workout with its exercises in the order of `sequence`; unchanged when that is the order
    /// they already have.
    private static func reordered(_ workout: WorkoutRecord, sequence: [UUID], now: Date) -> WorkoutRecord {
        guard sequence != workout.orderedExercises.map(\.id) else { return workout }
        var result = workout
        renumber(&result, sequence: sequence, now: now)
        result.updatedAt = now
        return applyingIncreaseLimit(to: result, now: now)
    }

    /// Writes a weight (and reps, when given) into the working sets of an exercise that are not
    /// done, and records whether the suggestion was accepted.
    private static func settingOpenWorkingSets(
        ofExerciseAt index: Int,
        in workout: WorkoutRecord,
        weightKg: Double?,
        reps: Int?,
        accepted: Bool,
        now: Date
    ) -> WorkoutRecord {
        var result = workout
        if result.exercises[index].suggestionAccepted != accepted {
            result.exercises[index].suggestionAccepted = accepted
            result.exercises[index].updatedAt = now
        }
        guard let weightKg else { return result }
        for setIndex in result.exercises[index].sets.indices {
            var set = result.exercises[index].sets[setIndex]
            guard set.type == .working, !set.isDone else { continue }
            let before = set
            set.weightKg = weightKg
            if let reps { set.reps = reps }
            guard set != before else { continue }
            set.updatedAt = now
            result.exercises[index].sets[setIndex] = set
        }
        return result
    }

    /// `true` when two optional weights are the same for the lifter (both blank, or equal within
    /// the weight tolerance).
    private static func isSameWeight(_ lhs: Double?, _ rhs: Double?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (lhs?, rhs?): return Units.isSameWeight(lhs, rhs)
        default: return false
        }
    }

    /// Sets the two switches that change suggestions, recomputes the suggestions and moves the
    /// untouched prefilled sets to their conservative values (see
    /// ``setNotFeelingWell(_:in:exercises:history:now:)``).
    private static func settingConditions(
        of workout: WorkoutRecord,
        notFeelingWell: Bool,
        isDeload: Bool,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        startOrder: [UUID],
        now: Date,
        unit: WeightUnit = .kg
    ) -> WorkoutRecord {
        guard workout.notFeelingWell != notFeelingWell || workout.isDeload != isDeload else { return workout }
        let loadTypes = LoadType.table(for: exercises)
        let bases = SessionPrefill.bases(of: workout, history: history, startOrder: startOrder)

        var result = workout
        result.notFeelingWell = notFeelingWell
        result.isDeload = isDeload
        result.updatedAt = now

        // Step 1: the new suggestions of every exercise, with rule 7 over the workout. An exercise
        // the library does not have is not skipped: an increase must not survive the switch
        // because the caller loaded an incomplete library.
        for index in result.exercises.indices {
            let entry = result.exercises[index]
            var target = ProgressionTarget(
                workoutExercise: entry, loadType: loadTypes[entry.exerciseID] ?? .unknownFallback
            )
            target.unit = unit
            result.exercises[index].suggestion = ProgressionEngine.suggest(
                for: target, basis: bases[index], notFeelingWell: notFeelingWell, isDeload: isDeload
            )
        }
        result.exercises = ProgressionEngine.limitIncreases(in: result.exercises)

        // Step 2: the sets that still hold a value the app put there, and what really changed.
        for index in result.exercises.indices {
            let old = workout.exercises[index].suggestion
            let new = result.exercises[index].suggestion
            guard old != new else { continue }
            result.exercises[index].sets = realignedSets(
                of: workout.exercises[index], from: old, to: new, reference: bases[index].reference, now: now
            )
            result.exercises[index].updatedAt = now
            var oldPlain = old
            var newPlain = new
            oldPlain?.exceedsRecommendedIncreases = false
            newPlain?.exceedsRecommendedIncreases = false
            if oldPlain != newPlain {
                result.exercises[index].suggestionAccepted = nil
            }
        }
        return result
    }
}
