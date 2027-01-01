import Foundation
import LiftCore
import SwiftData

// Logging on the workout screen: every step saves the workout, the open question and the undo steps in one write
// (LiftCore, WorkoutLog.swift).

extension WorkoutStore {
    /// The open question and the undo steps of a workout, as they were saved: read them when the screen opens.
    public func log(of workoutID: UUID) throws(StoreError) -> WorkoutLog {
        try core.run {
            guard let model = try core.records.model(Workout.self, uuid: workoutID) else {
                throw StoreError.notFound(.workout, workoutID)
            }
            return model.log
        }
    }

    /// Logs a set with the values it holds and opens its question.
    /// - Parameter reps: The repetitions that were done, if they are others than the set holds; one step for Undo.
    /// - Parameter rest: The rest timer before the tap (`RestTimerController.state`): Undo gives it back.
    /// - Returns: The stored workout with its log, and what the rest timer should do.
    @discardableResult
    public func logSet(
        _ setID: UUID, in workoutID: UUID, rest: RestTimerState?, isBodyweight: Bool = false, reps: Int? = nil, now: Date = Date()
    ) throws(StoreError) -> (logged: LoggedWorkout, restDecision: RestDecision) {
        var decision = RestDecision.noRest
        let logged = try step(workoutID) { logged in
            let result = WorkoutEditor.logSet(setID, in: logged, rest: rest, isBodyweight: isBodyweight, reps: reps, now: now)
            decision = result.restDecision
            return result.logged
        }
        return (logged, decision)
    }

    /// Answers the open question; `nil` closes it without an answer (the cross).
    @discardableResult
    public func answerQuestion(
        _ rir: Double?, in workoutID: UUID, rest: RestTimerState?, now: Date = Date()
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.answerQuestion(rir, in: $0, rest: rest, now: now) }
    }

    /// "Save" in "change a set": all fields at once, one step for Undo.
    @discardableResult
    public func changeLoggedSet(
        _ setID: UUID, in workoutID: UUID, rest: RestTimerState?, now: Date = Date(), _ edit: (inout SetRecord) -> Void
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.changeLoggedSet(setID, in: $0, rest: rest, now: now, edit) }
    }

    /// "Save" when the open normal sets of the exercise take the new weight too (`WorkoutEditor.changeLoggedSetAndFollowers`).
    @discardableResult
    public func changeLoggedSetAndFollowers(
        _ setID: UUID, in workoutID: UUID, rest: RestTimerState?, now: Date = Date(), _ edit: (inout SetRecord) -> Void
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.changeLoggedSetAndFollowers(setID, in: $0, rest: rest, now: now, edit) }
    }

    /// "Not done" in "change a set".
    @discardableResult
    public func reopenSet(
        _ setID: UUID, in workoutID: UUID, rest: RestTimerState?, now: Date = Date()
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.reopenSet(setID, in: $0, rest: rest, now: now) }
    }

    /// "Delete" in "change a set". Undo stands in the line above the chips, not in the message at the bottom.
    @discardableResult
    public func deleteSet(
        _ setID: UUID, in workoutID: UUID, rest: RestTimerState?, now: Date = Date()
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.deleteSet(setID, in: $0, rest: rest, now: now) }
    }

    /// Takes the newest step back.
    /// - Returns: The workout after it and what was taken back; `undone` is `nil` when there was nothing.
    @discardableResult
    public func undoLastStep(
        in workoutID: UUID, now: Date = Date()
    ) throws(StoreError) -> (logged: LoggedWorkout, undone: WorkoutUndone?) {
        var undone: WorkoutUndone?
        let logged = try step(workoutID) { logged in
            guard let result = WorkoutEditor.undoLastStep(in: logged, now: now) else { return logged }
            undone = result.undone
            return result.logged
        }
        return (logged, undone)
    }

    /// Reads a workout with its log, applies a step and writes both at once when something changed.
    func step(_ workoutID: UUID, _ change: (LoggedWorkout) -> LoggedWorkout) throws(StoreError) -> LoggedWorkout {
        try core.run {
            guard let model = try core.records.model(Workout.self, uuid: workoutID) else {
                throw StoreError.notFound(.workout, workoutID)
            }
            let old = LoggedWorkout(workout: model.record, log: model.log)
            var new = change(old)
            guard new != old else { return old }
            new.workout = try write(new.workout, replacing: old.workout, log: new.log)
            return new
        }
    }
}
