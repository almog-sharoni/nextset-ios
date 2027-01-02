import Foundation
import LiftCore
import SwiftData

// The rest of each exercise of the open workout (LiftCore, WorkoutRests.swift). The rests follow from the logged sets; saved
// here is only what was changed by hand, in the log of the workout.

extension WorkoutStore {
    /// The workout with its log, as stored: what the rest, the next set and the waiting set are read from.
    public func logged(_ workoutID: UUID) throws(StoreError) -> LoggedWorkout {
        LoggedWorkout(workout: try core.run { try require(workoutID) }, log: try log(of: workoutID))
    }

    /// "Did it earlier?": takes a choice of ``LiftCore/LateLog``. It corrects the time of the newest set and with it the rest. One
    /// step for Undo.
    /// - Parameter rest: The rest timer before the tap: Undo gives it back.
    @discardableResult
    public func setEnded(
        _ choice: LateLog.Choice, in workoutID: UUID, rest: RestTimerState? = nil, now: Date = Date()
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.setEnded(choice, in: $0, rest: rest, now: now) }
    }

    /// "Set ended: now, 1, 2, 3 min ago" for the newest set (`WorkoutEditor.setEnded(minutesAgo:in:now:)`).
    @discardableResult
    public func setEnded(
        minutesAgo minutes: Int, in workoutID: UUID, rest: RestTimerState? = nil, now: Date = Date()
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.setEnded(minutesAgo: minutes, in: $0, rest: rest, now: now) }
    }

    /// "Start now": the rest after this set ends by hand, without a sound. One step for Undo.
    @discardableResult
    public func endRest(afterSet setID: UUID, in workoutID: UUID, now: Date = Date()) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.endRest(afterSet: setID, in: $0, now: now) }
    }

    /// "Only now": the rest after this set, running or to come, lasts `seconds` (`WorkoutEditor.setRest(_:afterSet:in:now:)`).
    @discardableResult
    public func setRest(
        _ seconds: Int, afterSet setID: UUID, in workoutID: UUID, now: Date = Date()
    ) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.setRest(seconds, afterSet: setID, in: $0, now: now) }
    }

    /// Saves what "+30 s" or "Skip" did with a rest, so that it is still so when the exercise is opened again.
    @discardableResult
    public func keepRest(_ rest: RestTimerState, in workoutID: UUID) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { $0.workout.isOpen ? WorkoutEditor.keepRest(rest, in: $0) : $0 }
    }

    /// Ends taking turns for this workout.
    @discardableResult
    public func stopTakingTurns(in workoutID: UUID) throws(StoreError) -> LoggedWorkout {
        try step(workoutID) { WorkoutEditor.stopTakingTurns(in: $0) }
    }

    /// "Always for this exercise": the rest time becomes the one of the exercise in the library, of all its sets today and of
    /// every plan (the exceptions of its plan items go), and the running rest changes at once. One write, one Undo.
    ///
    /// In a superset the exercises share the longest rest: those that rest longer get the new time too.
    /// - Parameter undo: Offers to put all of it back.
    @discardableResult
    public func setRestForGood(
        _ seconds: Int, afterSet setID: UUID, in workoutID: UUID, now: Date = Date(), undo: UndoService? = nil
    ) throws(StoreError) -> LoggedWorkout {
        try core.run {
            let old = try logged(workoutID)
            let result = WorkoutEditor.setRestForGood(seconds, afterSet: setID, in: old, now: now)
            guard !result.exerciseIDs.isEmpty else { return old }
            let length = RestLimits.clamped(seconds)
            let exercises = try result.exerciseIDs.compactMap { try core.records.record(Exercise.self, uuid: $0) }
            let items = try core.records.planRecords().flatMap { plan in
                plan.days.flatMap { day in day.items.map { (item: $0, dayID: day.id) } }
            }.filter { result.exerciseIDs.contains($0.item.exerciseID) && $0.item.restSecondsOverride != nil }
            let snapshots: [UndoSnapshot] = exercises.map { .exercise($0) } + items.map { .planItem($0.item, planDayID: $0.dayID) }
            var new = result.logged
            new.workout = try writeRest(
                exercises: Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, length) }),
                overrides: Dictionary(items.map { ($0.item.id, Int?.none) }, uniquingKeysWith: { first, _ in first }),
                workout: new, replacing: old, now: now
            )?.workout ?? new.workout
            undo?.register(
                kind: .restTime,
                snapshots: snapshots,
                now: now
            ) { undoTime in
                let current = try? logged(workoutID)
                let isOpen = current?.workout.isOpen == true
                _ = try writeRest(
                    exercises: Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0.restSeconds) }),
                    overrides: Dictionary(items.map { ($0.item.id, $0.item.restSecondsOverride) }, uniquingKeysWith: { first, _ in first }),
                    workout: isOpen ? current.map {
                        WorkoutEditor.undoRestForGood(of: result.exerciseIDs, from: old, in: $0, now: undoTime)
                    } : nil,
                    replacing: current, now: undoTime
                )
            }
            return new
        }
    }

    /// Writes rest times into the library, exceptions into the plans and the open workout, all in one save.
    private func writeRest(
        exercises: [UUID: Int], overrides: [UUID: Int?], workout: LoggedWorkout?, replacing old: LoggedWorkout?, now: Date
    ) throws -> LoggedWorkout? {
        do {
            for (id, seconds) in exercises {
                guard var record = try core.records.record(Exercise.self, uuid: id), record.restSeconds != seconds else { continue }
                record.restSeconds = seconds
                record.updatedAt = now
                try core.records.upsert(record, save: false)
            }
            for plan in try core.records.planRecords() {
                var changed = plan
                for day in changed.days.indices {
                    for item in changed.days[day].items.indices {
                        guard let seconds = overrides[changed.days[day].items[item].id],
                              changed.days[day].items[item].restSecondsOverride != seconds
                        else { continue }
                        changed.days[day].items[item].restSecondsOverride = seconds
                        changed.days[day].items[item].updatedAt = now
                    }
                }
                if changed != plan { try core.records.upsert(changed, save: false) }
            }
            var written = workout
            if let workout, let old {
                written?.workout = try write(workout.workout, replacing: old.workout, log: workout.log)
            } else {
                try core.save()
            }
            core.changes.exercisesChanged()
            if !overrides.isEmpty { core.changes.plansChanged() }
            return written
        } catch {
            // Half of it must not be saved with the next set.
            // When the save failed this is already another context, with nothing in it.
            context.rollback()
            throw error
        }
    }
}
