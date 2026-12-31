import Foundation
import LiftCore
import SwiftData

// Every edit of the logging screen, one call each. All of them work on the open workout and on a
// finished one, save at once and return the workout as it is stored after the edit.

// MARK: - Sets

extension WorkoutStore {
    /// Changes the weight or reps of a set and lets the later open sets that had the same planned
    /// value follow (``WorkoutEditor/changeSet(_:to:in:now:)``), in one write. Keep the returned
    /// follow-up for "Undo" (``revertFollowUp(_:in:now:)``).
    @discardableResult
    public func changeSet(
        _ setID: UUID,
        to change: SetValueChange,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> SetChange {
        var followUp: SetFollowUp?
        let workout = try edit(workoutID) { old in
            let result = WorkoutEditor.changeSet(setID, to: change, in: old, now: now)
            followUp = result.followUp
            return result.workout
        }
        return SetChange(workout: workout, followUp: followUp)
    }

    /// Puts the sets that followed a change back (``WorkoutEditor/revert(_:in:now:)``).
    @discardableResult
    public func revertFollowUp(
        _ followUp: SetFollowUp,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.revert(followUp, in: $0, now: now) }
    }

    /// Sets the weight of a set, in kg; `nil` for blank. A value that is not a finite number or is
    /// negative is stored as blank (``WorkoutEditor/updateSet(_:in:now:_:)``).
    @discardableResult
    public func setWeight(
        _ weightKg: Double?,
        forSet setID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try updateSet(setID, in: workoutID, now: now) { $0.weightKg = weightKg }
    }

    /// Sets the reps of a set; `nil` for blank. Negative reps are stored as blank.
    @discardableResult
    public func setReps(
        _ reps: Int?,
        forSet setID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try updateSet(setID, in: workoutID, now: now) { $0.reps = reps }
    }

    /// Sets the RIR of a set; `nil` for blank. The value goes onto the allowed grid
    /// (``RIR/normalized(_:)``): 0 to 4 in half steps, 4 standing for "4 or more".
    @discardableResult
    public func setRIR(
        _ rir: Double?,
        forSet setID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try updateSet(setID, in: workoutID, now: now) { $0.rir = rir }
    }

    /// Sets the type of a set: warm-up, working, drop or failure.
    @discardableResult
    public func setType(
        _ type: SetType,
        forSet setID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try updateSet(setID, in: workoutID, now: now) { $0.type = type }
    }

    /// Changes several fields of a set in one write (``WorkoutEditor/updateSet(_:in:now:_:)``):
    /// weight, reps, RIR, type. Changes to `id`, `order` and `updatedAt` are discarded.
    /// - Parameters:
    ///   - setID: The set.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the set.
    @discardableResult
    public func updateSet(
        _ setID: UUID,
        in workoutID: UUID,
        now: Date = Date(),
        _ change: (inout SetRecord) -> Void
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.updateSet(setID, in: $0, now: now, change) }
    }

    /// Marks a set done with the values it holds: the one tap that logs a prefilled set
    /// (``WorkoutEditor/markSetDone(_:in:now:)``).
    /// - Parameters:
    ///   - setID: The set.
    ///   - workoutID: The workout.
    ///   - now: The time the set was completed.
    /// - Returns: The stored workout and what the rest timer should do: start with the exercise's
    ///   rest time, continue with the next exercise of a superset, or nothing. A set that is done
    ///   already changes nothing and gives ``RestDecision/noRest``. The decision is for the open
    ///   workout; ignore it while editing a finished one.
    @discardableResult
    public func markSetDone(
        _ setID: UUID,
        in workoutID: UUID,
        now: Date = Date(),
        previousCompletion: Date? = nil
    ) throws(StoreError) -> SetCompletion {
        try core.run {
            let old = try require(workoutID)
            var completion = WorkoutEditor.markSetDone(setID, in: old, now: now, previousCompletion: previousCompletion)
            if completion.workout != old {
                completion.workout = try write(completion.workout, replacing: old)
            }
            return completion
        }
    }

    /// Takes the done mark off a set (``WorkoutEditor/markSetUndone(_:in:now:)``). Its values stay.
    @discardableResult
    public func markSetUndone(
        _ setID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.markSetUndone(setID, in: $0, now: now) }
    }

    /// Adds a set to the end of an exercise, copying the weight, reps and type of its last set
    /// (``WorkoutEditor/addSet(toExercise:in:now:type:idGenerator:)``).
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to add the set to.
    ///   - workoutID: The workout.
    ///   - type: The set type; `nil` copies the type of the last set.
    ///   - now: The time of the change.
    ///   - idGenerator: Supplies the set's UUID; random by default.
    @discardableResult
    public func addSet(
        toExercise workoutExerciseID: UUID,
        in workoutID: UUID,
        type: SetType? = nil,
        now: Date = Date(),
        idGenerator: () -> UUID = { UUID() }
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) {
            WorkoutEditor.addSet(toExercise: workoutExerciseID, in: $0, now: now, type: type, idGenerator: idGenerator)
        }
    }

    /// Removes a set (``WorkoutEditor/removeSet(_:in:now:)``).
    /// - Parameters:
    ///   - setID: The set.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    @discardableResult
    public func removeSet(
        _ setID: UUID,
        in workoutID: UUID,
        now: Date = Date(),
        undo: UndoService? = nil
    ) throws(StoreError) -> WorkoutRecord {
        try core.run {
            let old = try require(workoutID)
            let new = WorkoutEditor.removeSet(setID, in: old, now: now)
            guard new != old else { return old }
            let stored = try write(new, replacing: old)
            for entry in old.exercises {
                guard let removed = entry.sets.first(where: { $0.id == setID }) else { continue }
                undo?.register(
                    kind: .set,
                    snapshots: [.set(removed, workoutExerciseID: entry.id, workoutID: workoutID)],
                    now: now
                ) { undoTime in
                    // The entry itself may be gone by now (finished or swapped): bring it back too.
                    _ = try edit(workoutID) { WorkoutEditor.restoreSet(removed, from: entry, in: $0, now: undoTime) }
                }
                break
            }
            return stored
        }
    }

    /// Puts a removed set back with its UUID, values, done mark and place
    /// (``WorkoutEditor/restoreSet(_:toExercise:in:now:)``).
    /// - Parameters:
    ///   - set: The record as it was before the removal.
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` it belonged to.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    @discardableResult
    public func restoreSet(
        _ set: SetRecord,
        toExercise workoutExerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.restoreSet(set, toExercise: workoutExerciseID, in: $0, now: now) }
    }
}

// MARK: - The numbers of the next set

extension WorkoutStore {
    /// Enters a weight on an open set; the other open normal sets of the exercise take it too (`WorkoutEditor.enterWeight`).
    @discardableResult
    public func enterWeight(
        _ weightKg: Double?, forSet setID: UUID, in workoutID: UUID, now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.enterWeight(weightKg, forSet: setID, in: $0, now: now) }
    }

    /// "Warm-up first" (`WorkoutEditor.addWarmup`).
    @discardableResult
    public func addWarmup(
        toExercise workoutExerciseID: UUID, in workoutID: UUID, now: Date = Date()
    ) throws(StoreError) -> (workout: WorkoutRecord, setID: UUID?) {
        var setID: UUID?
        let workout = try edit(workoutID) {
            guard let result = WorkoutEditor.addWarmup(toExercise: workoutExerciseID, in: $0, history: try history(), now: now)
            else { return $0 }
            setID = result.setID
            return result.workout
        }
        return (workout, setID)
    }

    /// Takes a taken offer back (`WorkoutEditor.withdrawOffer`).
    @discardableResult
    public func withdrawOffer(
        forExercise workoutExerciseID: UUID, in workoutID: UUID, now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) {
            WorkoutEditor.withdrawOffer(
                forExercise: workoutExerciseID, in: $0, history: try history(), startOrder: try log(of: workoutID).startOrder, now: now
            )
        }
    }
}

// MARK: - Exercises

extension WorkoutStore {
    /// Adds an exercise of the library to the end of a workout, with its suggestion and prefilled
    /// sets (``WorkoutEditor/addExercise(_:to:history:now:plannedSets:idGenerator:)``). The plan is
    /// not changed.
    /// - Parameters:
    ///   - exerciseID: The library exercise to add.
    ///   - workoutID: The workout.
    ///   - plannedSets: The number of working sets; `nil` lets LiftCore choose (as many as last
    ///     time, or ``WorkoutBuilder/defaultPlannedSets``).
    ///   - now: The time of the change.
    ///   - idGenerator: Supplies the UUIDs of the entry and its sets; random by default.
    /// - Returns: The stored workout and the UUID of the new entry.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the workout or the exercise does not exist.
    @discardableResult
    public func addExercise(
        _ exerciseID: UUID,
        to workoutID: UUID,
        plannedSets: Int? = nil,
        now: Date = Date(),
        idGenerator: () -> UUID = { UUID() }
    ) throws(StoreError) -> ExerciseAddition {
        try core.run {
            let old = try require(workoutID)
            var addition = WorkoutEditor.addExercise(
                try core.exercise(exerciseID),
                to: old,
                history: try history(),
                now: now,
                plannedSets: plannedSets,
                unit: weightUnit,
                idGenerator: idGenerator
            )
            if addition.workout != old {
                addition.workout = try write(addition.workout, replacing: old)
            }
            return addition
        }
    }

    /// Swaps an exercise of a workout for another one, keeping its place
    /// (``WorkoutEditor/swapExercise(_:with:in:history:now:idGenerator:)``). An entry with done
    /// sets stays, with those sets; the new entry follows it. The plan is not changed.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to swap out.
    ///   - exerciseID: The library exercise to put in.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    ///   - idGenerator: Supplies the UUIDs of the new entry and its sets; random by default.
    /// - Returns: The stored workout, the UUID of the new entry and whether the old entry was
    ///   kept; `nil` when the workout has no entry with that id (nothing was changed).
    /// - Throws: ``StoreError/notFound(_:_:)`` when the workout or the exercise does not exist.
    @discardableResult
    public func swapExercise(
        _ workoutExerciseID: UUID,
        with exerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date(),
        idGenerator: () -> UUID = { UUID() }
    ) throws(StoreError) -> ExerciseSwap? {
        try core.run { () throws -> ExerciseSwap? in
            let old = try require(workoutID)
            let swapped = WorkoutEditor.swapExercise(
                workoutExerciseID,
                with: try core.exercise(exerciseID),
                in: old,
                history: try history(),
                now: now,
                unit: weightUnit,
                idGenerator: idGenerator
            )
            guard var swap = swapped else { return nil }
            if swap.workout != old {
                swap.workout = try write(swap.workout, replacing: old)
            }
            return swap
        }
    }

    /// Moves exercises the way a list's drag-and-drop reports it
    /// (``WorkoutEditor/moveExercises(fromOffsets:toOffset:in:now:)``).
    /// - Parameters:
    ///   - offsets: Positions in workout order.
    ///   - destination: The position to insert before.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    @discardableResult
    public func moveExercises(
        fromOffsets offsets: IndexSet,
        toOffset destination: Int,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) {
            WorkoutEditor.moveExercises(fromOffsets: offsets, toOffset: destination, in: $0, now: now)
        }
    }

    /// Moves one exercise to a position (``WorkoutEditor/moveExercise(_:toIndex:in:now:)``).
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to move.
    ///   - index: The position it should have afterwards, counted from 0.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    @discardableResult
    public func moveExercise(
        _ workoutExerciseID: UUID,
        toIndex index: Int,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.moveExercise(workoutExerciseID, toIndex: index, in: $0, now: now) }
    }

    /// Puts the exercises of a workout into the given order
    /// (``WorkoutEditor/reorderExercises(in:order:now:)``).
    /// - Parameters:
    ///   - workoutID: The workout.
    ///   - ids: The ``WorkoutExerciseRecord/id`` values in the wanted order.
    ///   - now: The time of the change.
    @discardableResult
    public func reorderExercises(
        in workoutID: UUID,
        order ids: [UUID],
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.reorderExercises(in: $0, order: ids, now: now) }
    }

    /// Removes an exercise with all its sets from a workout
    /// (``WorkoutEditor/removeExercise(_:from:now:)``). The plan is not changed.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to remove.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    @discardableResult
    public func removeExercise(
        _ workoutExerciseID: UUID,
        from workoutID: UUID,
        now: Date = Date(),
        undo: UndoService? = nil
    ) throws(StoreError) -> WorkoutRecord {
        try core.run {
            let old = try require(workoutID)
            let new = WorkoutEditor.removeExercise(workoutExerciseID, from: old, now: now)
            guard new != old else { return old }
            let stored = try write(new, replacing: old)
            if let removed = old.exercises.first(where: { $0.id == workoutExerciseID }) {
                undo?.register(
                    kind: .workoutExercise,
                    snapshots: [.workoutExercise(removed, workoutID: workoutID)],
                    now: now
                ) { undoTime in
                    _ = try restoreExercise(removed, to: workoutID, now: undoTime)
                }
            }
            return stored
        }
    }

    /// Puts a removed exercise back with its UUID, its sets and its place
    /// (``WorkoutEditor/restoreExercise(_:to:now:)``).
    /// - Parameters:
    ///   - exercise: The record as it was before the removal.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    @discardableResult
    public func restoreExercise(
        _ exercise: WorkoutExerciseRecord,
        to workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.restoreExercise(exercise, to: $0, now: now) }
    }

    /// Sets the notes of an exercise of a workout.
    @discardableResult
    public func setNotes(
        _ notes: String,
        forExercise workoutExerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try updateExercise(workoutExerciseID, in: workoutID, now: now) { $0.notes = notes }
    }

    /// Sets the machine name or seat setting of an exercise of a workout; `nil` or blank text for
    /// none. The text is remembered on the exercise when the workout is finished
    /// (``finish(_:now:)``); an empty text never erases what was remembered.
    @discardableResult
    public func setMachine(
        _ machine: String?,
        forExercise workoutExerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        let stored = try updateExercise(workoutExerciseID, in: workoutID, now: now) { $0.machine = machine }
        try remember(machineOf: workoutExerciseID, in: stored, now: now)
        return stored
    }

    /// A setting corrected in a finished workout is remembered only when no later workout has the
    /// exercise: an old workout never overwrites what is set now.
    private func remember(machineOf entryID: UUID, in workout: WorkoutRecord, now: Date) throws(StoreError) {
        guard workout.isDone,
              let entry = workout.exercises.first(where: { $0.id == entryID }),
              let machine = entry.machine, !machine.isEmpty
        else { return }
        try core.run {
            let later = try history().contains { other in
                other.id != workout.id && other.startedAt > workout.startedAt
                    && other.exercises.contains { $0.exerciseID == entry.exerciseID }
            }
            guard !later,
                  var exercise = try core.records.record(Exercise.self, uuid: entry.exerciseID),
                  exercise.machineSetting != machine
            else { return }
            exercise.machineSetting = machine
            exercise.updatedAt = now
            try core.records.upsert(exercise, save: false)
            try core.save()
            core.changes.exercisesChanged()
        }
    }

    /// Changes fields of an exercise of a workout in one write
    /// (``WorkoutEditor/updateExercise(_:in:now:_:)``): notes, machine, planned sets, rep range,
    /// rest time, weight step, superset group. Changes to `id`, `exerciseID`, `order`, `sets` and
    /// `updatedAt` are discarded.
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to edit.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the entry.
    @discardableResult
    public func updateExercise(
        _ workoutExerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date(),
        _ change: (inout WorkoutExerciseRecord) -> Void
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.updateExercise(workoutExerciseID, in: $0, now: now, change) }
    }

    /// Takes the suggestion of an exercise: writes the suggested weight into its working sets that
    /// are not done and records that it was accepted
    /// (``WorkoutEditor/applySuggestion(toExercise:in:now:)``).
    @discardableResult
    public func applySuggestion(
        toExercise workoutExerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.applySuggestion(toExercise: workoutExerciseID, in: $0, now: now) }
    }

    /// Takes the alternative of a suggestion (the previous weight) and records that the suggestion
    /// was not accepted (``WorkoutEditor/acceptAlternative(forExercise:in:now:)``).
    @discardableResult
    public func acceptAlternative(
        forExercise workoutExerciseID: UUID,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { WorkoutEditor.acceptAlternative(forExercise: workoutExerciseID, in: $0, now: now) }
    }
}

// MARK: - The workout itself

extension WorkoutStore {
    /// Switches "not feeling well" on or off for a workout: the suggestions are computed again and
    /// the prefilled sets nobody touched follow them
    /// (``WorkoutEditor/setNotFeelingWell(_:in:exercises:history:now:)``).
    @discardableResult
    public func setNotFeelingWell(
        _ isOn: Bool,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) {
            WorkoutEditor.setNotFeelingWell(
                isOn,
                in: $0,
                exercises: try core.library(),
                history: try history(),
                startOrder: $0.isOpen ? try log(of: workoutID).startOrder : [],
                now: now,
                unit: weightUnit
            )
        }
    }

    /// Marks a workout as part of a planned lighter week, or not; the suggestions are computed
    /// again (``WorkoutEditor/setDeload(_:in:exercises:history:now:)``).
    @discardableResult
    public func setDeload(
        _ isDeload: Bool,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) {
            WorkoutEditor.setDeload(
                isDeload,
                in: $0,
                exercises: try core.library(),
                history: try history(),
                startOrder: $0.isOpen ? try log(of: workoutID).startOrder : [],
                now: now,
                unit: weightUnit
            )
        }
    }

    /// Sets the notes of a workout.
    @discardableResult
    public func setNotes(_ notes: String, in workoutID: UUID, now: Date = Date()) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { old in
            guard old.notes != notes else { return old }
            var new = old
            new.notes = notes
            new.updatedAt = now
            return new
        }
    }

    /// Sets the name of a workout. The plan day it came from is not renamed.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the name is blank.
    @discardableResult
    public func setName(_ name: String, in workoutID: UUID, now: Date = Date()) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { old in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw StoreError.invalidValue(field: "name")
            }
            guard old.name != trimmed else { return old }
            var new = old
            new.name = trimmed
            new.updatedAt = now
            return new
        }
    }

    /// Sets the average heart rate of a workout in beats per minute; `nil` for unknown. A value
    /// that is not a positive finite number is stored as unknown.
    @discardableResult
    public func setAverageHeartRate(
        _ beatsPerMinute: Double?,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { old in
            let value = beatsPerMinute.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            guard old.averageHeartRate != value else { return old }
            var new = old
            new.averageHeartRate = value
            new.updatedAt = now
            return new
        }
    }

    /// Changes when a workout started and, for a finished workout, when it ended (editing the
    /// past). An open workout has no end: `endedAt` is ignored for it.
    /// - Parameters:
    ///   - startedAt: The new start.
    ///   - endedAt: The new end; `nil` keeps the end the workout has.
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the end would be before the start.
    @discardableResult
    public func setTimes(
        startedAt: Date,
        endedAt: Date? = nil,
        in workoutID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> WorkoutRecord {
        try edit(workoutID) { old in
            var new = old
            new.startedAt = startedAt
            if old.isDone {
                new.endedAt = endedAt ?? old.endedAt
                if let end = new.endedAt, end < startedAt {
                    throw StoreError.invalidValue(field: "endedAt")
                }
            }
            guard new != old else { return old }
            new.updatedAt = now
            return new
        }
    }
}

// MARK: - Cardio

extension WorkoutStore {
    /// Adds a cardio entry, inside a workout or on its own.
    /// - Parameters:
    ///   - workoutID: The workout the cardio belongs to; `nil` for cardio logged on its own.
    ///   - type: A ``CardioType`` raw value or a name the user typed. Blank text is stored as
    ///     `"other"`.
    ///   - date: When the cardio was done; `nil` for `now`.
    ///   - minutes: The duration; `nil` for unknown.
    ///   - speedKmh: The speed in km/h; `nil` for unknown.
    ///   - inclinePercent: The incline in percent; `nil` for unknown.
    ///   - notes: Free text.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new entry; random by default.
    /// - Returns: The entry as stored. Numbers that are not finite or are negative are stored as
    ///   unknown.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the workout does not exist.
    @discardableResult
    public func addCardio(
        toWorkout workoutID: UUID?,
        type: String,
        date: Date? = nil,
        minutes: Double? = nil,
        speedKmh: Double? = nil,
        inclinePercent: Double? = nil,
        notes: String = "",
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> CardioRecord {
        let entry = Self.cleaned(
            CardioRecord(
                id: id,
                workoutID: workoutID,
                date: date ?? now,
                type: type,
                minutes: minutes,
                speedKmh: speedKmh,
                inclinePercent: inclinePercent,
                notes: notes,
                updatedAt: now
            )
        )
        return try putCardio(entry, now: now)
    }

    /// Changes a cardio entry: type, date, minutes, speed, incline, notes. Changes to `id`,
    /// `workoutID` and `updatedAt` are discarded.
    /// - Parameters:
    ///   - cardioID: The entry.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the entry.
    /// - Returns: The entry as stored.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the entry does not exist.
    @discardableResult
    public func updateCardio(
        _ cardioID: UUID,
        now: Date = Date(),
        _ change: (inout CardioRecord) -> Void
    ) throws(StoreError) -> CardioRecord {
        try core.run {
            guard let old = try core.records.record(CardioEntry.self, uuid: cardioID) else {
                throw StoreError.notFound(.cardio, cardioID)
            }
            var new = old
            change(&new)
            new.id = old.id
            new.workoutID = old.workoutID
            new.updatedAt = old.updatedAt
            new = Self.cleaned(new)
            guard new != old else { return old }
            new.updatedAt = now
            if let workoutID = old.workoutID {
                // The entry's own fields changed: the entry is stamped, the workout is not.
                _ = try edit(workoutID) { workout in
                    var changed = workout
                    changed.cardio = workout.cardio.map { $0.id == cardioID ? new : $0 }
                    return changed
                }
            } else {
                try core.records.upsert(new, save: false)
                try core.save()
                core.changes.cardioChanged()
            }
            return new
        }
    }

    /// Deletes a cardio entry.
    /// - Parameters:
    ///   - cardioID: The entry.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the entry does not exist.
    public func removeCardio(_ cardioID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) {
        try core.run {
            guard let old = try core.records.record(CardioEntry.self, uuid: cardioID) else {
                throw StoreError.notFound(.cardio, cardioID)
            }
            if let workoutID = old.workoutID {
                _ = try edit(workoutID) { workout in
                    var changed = workout
                    changed.cardio.removeAll { $0.id == cardioID }
                    changed.updatedAt = now
                    return changed
                }
            } else {
                try core.records.delete(CardioEntry.self, uuid: cardioID, now: now, save: false)
                try core.save()
                core.changes.cardioChanged()
            }
            undo?.register(kind: .cardio, snapshots: [.cardio(old)], now: now) { undoTime in
                _ = try restoreCardio(old, now: undoTime)
            }
        }
    }

    /// Puts a deleted cardio entry back with its UUID and values (undo): into its workout when it
    /// had one, on its own otherwise.
    /// - Parameters:
    ///   - cardio: The record as it was before the delete.
    ///   - now: The time of the change (the workout it goes back into is stamped with it).
    /// - Returns: The entry as stored.
    /// - Throws: ``StoreError/notFound(_:_:)`` when its workout does not exist any more.
    @discardableResult
    public func restoreCardio(_ cardio: CardioRecord, now: Date = Date()) throws(StoreError) -> CardioRecord {
        try putCardio(cardio, now: now)
    }

    /// Writes a cardio entry where its `workoutID` says. A workout that gains the entry is stamped.
    private func putCardio(_ entry: CardioRecord, now: Date) throws(StoreError) -> CardioRecord {
        try core.run {
            if let workoutID = entry.workoutID {
                _ = try edit(workoutID) { workout in
                    var changed = workout
                    if let index = workout.cardio.firstIndex(where: { $0.id == entry.id }) {
                        guard workout.cardio[index] != entry else { return workout }
                        changed.cardio[index] = entry
                    } else {
                        changed.cardio.append(entry)
                        changed.updatedAt = now
                    }
                    return changed
                }
            } else {
                try core.records.upsert(entry, save: false)
                try core.save()
                core.changes.cardioChanged()
            }
            return entry
        }
    }

    /// The entry with values that cannot be right taken out: a number that is not finite or is
    /// negative becomes unknown, a blank type becomes `"other"`.
    private static func cleaned(_ entry: CardioRecord) -> CardioRecord {
        func number(_ value: Double?) -> Double? {
            value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        }
        var cleaned = entry
        let type = entry.type.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.type = type.isEmpty ? CardioType.other.rawValue : type
        cleaned.minutes = number(entry.minutes)
        cleaned.speedKmh = number(entry.speedKmh)
        cleaned.inclinePercent = number(entry.inclinePercent)
        return cleaned
    }
}
