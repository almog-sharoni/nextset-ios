import Foundation
import LiftCore
import SwiftData

/// Starting, logging, finishing and deleting workouts: everything the Today, logging and History
/// screens do with workout data.
///
/// The store is thin. It reads the stored records, hands them to LiftCore (``WorkoutBuilder``,
/// ``WorkoutEditor``, ``WorkoutFinisher``, ``ProgressionEngine``, ``History``, ``SwapCandidates``)
/// for every decision, writes the result and **saves at once**: nothing is ever left unsaved, so a
/// crash or a force-quit loses nothing (``openWorkout()`` finds the workout again).
///
/// How to use it:
///
/// - Create it where it is needed: `WorkoutStore(context: modelContext)`. It holds no state of its
///   own; the workout history is cached per container in ``StoreChanges``.
/// - Every edit takes the UUID of the workout and returns the workout as it is stored after the
///   edit. The same calls work on the open workout and on a finished one (editing the past).
/// - An edit that names a set or an exercise the workout does not have changes nothing and returns
///   the workout as it is (LiftCore's rule); a workout that does not exist is
///   ``StoreError/notFound(_:_:)``.
/// - `now` is the time of the change, for `updatedAt` and for the done mark. Leave the default in
///   the app; tests pass fixed times.
/// - Deletes take an optional ``UndoService``. When one is given, the delete can be undone.
@MainActor
public struct WorkoutStore {
    /// The context the store reads and writes.
    public let context: ModelContext

    let core: StoreCore

    /// The unit the lifter loads in, for the size of a suggested step (`WeightSteps`).
    public var weightUnit: WeightUnit

    /// Creates a store on a context, normally the container's `mainContext`.
    public init(context: ModelContext, weightUnit: WeightUnit = .kg) {
        self.context = context
        self.weightUnit = weightUnit
        core = StoreCore(context: context)
    }

    /// The change counters of the container (see ``StoreChanges``): observe
    /// ``StoreChanges/openWorkout`` and ``StoreChanges/history`` to know when to read again.
    public var changes: StoreChanges { core.changes }

    // MARK: Reading

    /// The workout that is open now, or `nil`. This is what the app looks for at launch: a workout
    /// that was open when the app was closed or crashed is still open, with every set.
    ///
    /// Only one workout is open at a time. Should the store ever hold several (two devices), the
    /// one started last is returned.
    public func openWorkout() throws(StoreError) -> WorkoutRecord? {
        try core.run {
            try core.records.workoutRecords(status: .open).max(by: History.isOrderedBefore)
        }
    }

    /// The workout to go back to: the same as ``openWorkout()``. Resuming needs no write; the
    /// workout was never closed.
    public func resume() throws(StoreError) -> WorkoutRecord? {
        try openWorkout()
    }

    /// The workout with the given UUID, open or finished; `nil` when there is none.
    public func workout(id: UUID) throws(StoreError) -> WorkoutRecord? {
        try core.run {
            try core.records.record(Workout.self, uuid: id)
        }
    }

    /// The finished workouts with their exercises, sets and cardio, oldest first
    /// (``History/isOrderedBefore(_:_:)``). This is the `history` every LiftCore query takes
    /// (``History``, ``PersonalRecords``, ``Schedule``, ``WeeklyReview``, ``ProgressionEngine``).
    ///
    /// The list is read once and then kept in memory per container; the stores keep it up to date
    /// and ``StoreChanges/history`` moves whenever it changes, so calling this often is cheap.
    public func history() throws(StoreError) -> [WorkoutRecord] {
        try core.run {
            try core.changes.history {
                History.chronological(try core.records.workoutRecords(status: .done))
            }
        }
    }

    /// The cardio entries that are not part of a workout, oldest first.
    public func standaloneCardio() throws(StoreError) -> [CardioRecord] {
        try core.run {
            try core.records.cardioRecords()
        }
    }

    // MARK: Starting

    /// Starts the workout of a plan day (``WorkoutBuilder/start(planDay:exercises:history:now:notFeelingWell:isDeload:idGenerator:)``)
    /// and stores it as the open workout: effective values captured, suggestions computed, sets
    /// prefilled from last time.
    /// - Parameters:
    ///   - planDayID: The plan day to start.
    ///   - notFeelingWell: The "not feeling well" switch.
    ///   - isDeload: `true` in a planned lighter week: pass
    ///     `Schedule.isDeloadWeek(plan:now:calendar:firstWeekday:)`.
    ///   - now: The start time.
    ///   - idGenerator: Supplies the UUIDs of the new records; random by default.
    /// - Returns: The new open workout.
    /// - Throws: ``StoreError/openWorkoutExists(_:)`` when a workout is open already,
    ///   ``StoreError/notFound(_:_:)`` when the plan day does not exist.
    @discardableResult
    public func start(
        planDay planDayID: UUID,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        now: Date = Date(),
        idGenerator: () -> UUID = { UUID() }
    ) throws(StoreError) -> WorkoutRecord {
        try core.run {
            try requireNoOpenWorkout()
            guard let day = try core.records.record(PlanDay.self, uuid: planDayID) else {
                throw StoreError.notFound(.planDay, planDayID)
            }
            let workout = WorkoutBuilder.start(
                planDay: day,
                exercises: try core.library(),
                history: try history(),
                now: now,
                notFeelingWell: notFeelingWell,
                isDeload: isDeload,
                unit: weightUnit,
                idGenerator: idGenerator
            )
            return try write(workout, replacing: nil)
        }
    }

    /// Starts a workout without a plan day and without exercises
    /// (``WorkoutBuilder/startEmpty(name:colorHex:now:notFeelingWell:isDeload:idGenerator:)``).
    /// - Parameters:
    ///   - name: The workout's name (the app passes its localized default).
    ///   - colorHex: The workout's colour as `#RRGGBB`.
    ///   - notFeelingWell: The "not feeling well" switch.
    ///   - isDeload: `true` in a planned lighter week.
    ///   - now: The start time.
    ///   - idGenerator: Supplies the workout's UUID; random by default.
    /// - Returns: The new open workout.
    /// - Throws: ``StoreError/openWorkoutExists(_:)`` when a workout is open already.
    @discardableResult
    public func startEmpty(
        name: String,
        colorHex: String,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        now: Date = Date(),
        idGenerator: () -> UUID = { UUID() }
    ) throws(StoreError) -> WorkoutRecord {
        try core.run {
            try requireNoOpenWorkout()
            let workout = WorkoutBuilder.startEmpty(
                name: name,
                colorHex: colorHex,
                now: now,
                notFeelingWell: notFeelingWell,
                isDeload: isDeload,
                idGenerator: idGenerator
            )
            return try write(workout, replacing: nil)
        }
    }

    /// Starts a new workout with the exercises and the done sets of a past one
    /// (``WorkoutBuilder/repeatWorkout(past:exercises:history:now:notFeelingWell:isDeload:idGenerator:)``).
    /// - Parameters:
    ///   - pastID: The workout to repeat.
    ///   - notFeelingWell: The "not feeling well" switch of the new workout.
    ///   - isDeload: `true` in a planned lighter week.
    ///   - now: The start time.
    ///   - idGenerator: Supplies the UUIDs of the new records; random by default.
    /// - Returns: The new open workout.
    /// - Throws: ``StoreError/openWorkoutExists(_:)`` when a workout is open already,
    ///   ``StoreError/notFound(_:_:)`` when the past workout does not exist.
    @discardableResult
    public func repeatWorkout(
        past pastID: UUID,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        now: Date = Date(),
        idGenerator: () -> UUID = { UUID() }
    ) throws(StoreError) -> WorkoutRecord {
        try core.run {
            try requireNoOpenWorkout()
            let past = try require(pastID)
            let workout = WorkoutBuilder.repeatWorkout(
                past: past,
                exercises: try core.library(),
                history: try history(),
                now: now,
                notFeelingWell: notFeelingWell,
                isDeload: isDeload,
                unit: weightUnit,
                idGenerator: idGenerator
            )
            return try write(workout, replacing: nil)
        }
    }

    // MARK: Finishing

    /// What the finish screen shows before the user confirms: duration, sets, volume, new records
    /// and how many sets are not marked done and will not be saved
    /// (``WorkoutFinisher/summary(of:exercises:history:now:)``). Nothing is changed.
    /// - Parameters:
    ///   - workoutID: The workout, open or finished.
    ///   - now: The current time, for the duration of a workout without an end.
    public func finishSummary(of workoutID: UUID, now: Date = Date()) throws(StoreError) -> FinishSummary {
        try core.run {
            WorkoutFinisher.summary(
                of: try require(workoutID),
                exercises: try core.library(),
                history: try history(),
                now: now
            )
        }
    }

    /// Finishes a workout (``WorkoutFinisher/finish(_:now:)``): the sets that are not marked done
    /// and the exercises left without sets are removed, the status becomes done, the end time is
    /// `now`. The machine texts of an open workout are remembered on their exercises
    /// (``ExerciseRecord/machineSetting``); finishing an edited past workout leaves them alone.
    ///
    /// Call it again after editing a finished workout: it drops the sets that were added and not
    /// marked done and keeps the end time the workout had.
    /// - Parameters:
    ///   - workoutID: The workout to finish.
    ///   - now: The time of the change.
    ///   - endedAt: The end of the workout when it is not now (`WorkoutTimes.suggestedEnd`).
    /// - Returns: LiftCore's result with the workout as it is stored now.
    @discardableResult
    public func finish(
        _ workoutID: UUID,
        now: Date = Date(),
        endedAt: Date? = nil
    ) throws(StoreError) -> FinishResult {
        try core.run {
            let old = try require(workoutID)
            var result = WorkoutFinisher.finish(old, now: now)
            if old.isOpen, let endedAt {
                result.workout.endedAt = max(endedAt, old.startedAt)
            }
            var libraryChanged = false
            // Editing an old workout never puts its machine setting back on the exercise.
            for (exerciseID, machine) in old.isOpen ? result.machineSettings : [:] {
                guard var exercise = try core.records.record(Exercise.self, uuid: exerciseID),
                      exercise.machineSetting != machine
                else { continue }
                exercise.machineSetting = machine
                exercise.updatedAt = now
                try core.records.upsert(exercise, save: false)
                libraryChanged = true
            }
            if result.workout != old {
                result.workout = try write(result.workout, replacing: old)
            } else if libraryChanged {
                try core.save()
            }
            if libraryChanged {
                core.changes.exercisesChanged()
            }
            return result
        }
    }

    // MARK: Deleting

    /// Discards the open workout: deletes it with everything logged in it. The screen asks for
    /// confirmation first; with `undo` the workout can be brought back from the toast.
    /// - Parameters:
    ///   - workoutID: The open workout.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    /// - Throws: ``StoreError/workoutNotOpen(_:)`` when the workout is finished (use
    ///   ``deleteWorkout(_:now:undo:)``).
    public func discard(_ workoutID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) {
        try core.run {
            let old = try require(workoutID)
            guard old.isOpen else {
                throw StoreError.workoutNotOpen(workoutID)
            }
            try remove(old, now: now, undo: undo)
        }
    }

    /// Deletes a workout, open or finished, with its exercises, sets and cardio.
    /// - Parameters:
    ///   - workoutID: The workout.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    public func deleteWorkout(_ workoutID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) {
        try core.run {
            try remove(try require(workoutID), now: now, undo: undo)
        }
    }

    /// Puts a deleted workout back exactly as it was, with the same UUIDs (undo).
    /// - Parameters:
    ///   - workout: The record as it was before the delete.
    ///   - log: The question and undo steps to put back with an open workout.
    /// - Returns: The workout as stored.
    /// - Throws: ``StoreError/openWorkoutExists(_:)`` when the workout is open and another workout
    ///   was started since.
    @discardableResult
    public func restoreWorkout(_ workout: WorkoutRecord, log: WorkoutLog? = nil) throws(StoreError) -> WorkoutRecord {
        try core.run {
            if workout.isOpen, let open = try openWorkout(), open.id != workout.id {
                throw StoreError.openWorkoutExists(open.id)
            }
            let old = try core.records.record(Workout.self, uuid: workout.id)
            return try write(workout, replacing: old, log: log)
        }
    }

    // MARK: Today previews

    /// What starting a plan day now would give, without creating a workout: for every plan item
    /// the effective values, the suggestion, the prefilled sets and the last result.
    ///
    /// The preview is exactly the workout ``start(planDay:notFeelingWell:isDeload:now:idGenerator:)``
    /// would store (same LiftCore call), so Today never shows a suggestion the logging screen then
    /// does not have.
    /// - Parameters:
    ///   - planDayID: The plan day.
    ///   - notFeelingWell: The "not feeling well" switch.
    ///   - isDeload: `true` in a planned lighter week.
    ///   - now: The current time: only workouts started before it are history.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the plan day does not exist.
    public func preview(
        planDay planDayID: UUID,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        now: Date = Date()
    ) throws(StoreError) -> PlanDayPreview {
        try core.run {
            guard let day = try core.records.record(PlanDay.self, uuid: planDayID) else {
                throw StoreError.notFound(.planDay, planDayID)
            }
            return Self.preview(
                of: day,
                library: try core.library(),
                history: try history(),
                notFeelingWell: notFeelingWell,
                isDeload: isDeload,
                now: now,
                unit: weightUnit
            )
        }
    }

    /// The previews of every day of a plan, in plan order (see
    /// ``preview(planDay:notFeelingWell:isDeload:now:)``).
    /// - Parameters:
    ///   - planID: The plan.
    ///   - notFeelingWell: The "not feeling well" switch.
    ///   - isDeload: `true` in a planned lighter week.
    ///   - now: The current time.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the plan does not exist.
    public func previews(
        plan planID: UUID,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        now: Date = Date()
    ) throws(StoreError) -> [PlanDayPreview] {
        try core.run {
            guard let plan = try core.records.record(Plan.self, uuid: planID) else {
                throw StoreError.notFound(.plan, planID)
            }
            let library = try core.library()
            let done = try history()
            return plan.orderedDays.map { day in
                Self.preview(
                    of: day,
                    library: library,
                    history: done,
                    notFeelingWell: notFeelingWell,
                    isDeload: isDeload,
                    now: now,
                    unit: weightUnit
                )
            }
        }
    }

    /// What was done the last time an exercise was trained
    /// (``History/lastResult(of:planDayID:loadType:in:before:includeDeloads:)``): the same plan day
    /// first, any day otherwise.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - planDayID: The plan day to prefer; `nil` for the last session on any day.
    ///   - date: Only workouts started before this instant count.
    ///   - includeDeloads: `false` to leave lighter weeks out, as the suggestions do.
    /// - Returns: `nil` when the exercise has no history.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the exercise does not exist.
    public func lastResult(
        ofExercise exerciseID: UUID,
        planDayID: UUID? = nil,
        before date: Date = Date(),
        includeDeloads: Bool = true
    ) throws(StoreError) -> LastResult? {
        try core.run {
            History.lastResult(
                of: exerciseID,
                planDayID: planDayID,
                loadType: try core.exercise(exerciseID).loadType,
                in: try history(),
                before: date,
                includeDeloads: includeDeloads
            )
        }
    }

    // MARK: Swap

    /// The exercises that can replace an exercise of a workout, the same muscle group first, each
    /// with its last result
    /// (``SwapCandidates/candidates(forExercise:in:exercises:history:)``).
    /// - Parameters:
    ///   - workoutExerciseID: The ``WorkoutExerciseRecord/id`` to replace.
    ///   - workoutID: The workout.
    public func swapCandidates(
        forExercise workoutExerciseID: UUID,
        in workoutID: UUID
    ) throws(StoreError) -> [SwapCandidate] {
        try core.run {
            SwapCandidates.candidates(
                forExercise: workoutExerciseID,
                in: try require(workoutID),
                exercises: try core.library(),
                history: try history()
            )
        }
    }

    /// The floor exercises of a workout that is marked "not feeling well", each with its
    /// alternatives (``SwapCandidates/floorExercises(in:exercises:history:)``). Empty when the
    /// switch is off.
    /// - Parameter workoutID: The workout.
    public func floorExercises(in workoutID: UUID) throws(StoreError) -> [FloorExerciseAlternatives] {
        try core.run {
            SwapCandidates.floorExercises(
                in: try require(workoutID),
                exercises: try core.library(),
                history: try history()
            )
        }
    }

    // MARK: Internal helpers

    /// The stored workout, or ``StoreError/notFound(_:_:)``.
    func require(_ workoutID: UUID) throws -> WorkoutRecord {
        guard let workout = try core.records.record(Workout.self, uuid: workoutID) else {
            throw StoreError.notFound(.workout, workoutID)
        }
        return workout
    }

    /// Writes a workout, saves and accounts for the change.
    /// - Parameter log: The question and undo steps to save with it; `nil` leaves them as they are.
    /// - Returns: The workout as it is stored.
    func write(_ workout: WorkoutRecord, replacing old: WorkoutRecord?, log: WorkoutLog? = nil) throws -> WorkoutRecord {
        let model = try core.records.upsert(workout, save: false)
        if let log { model.log = log }
        if let old, old.isOpen, workout.isOpen, WorkoutLog.isNewOrder(from: old, to: workout) {
            model.log.noteOrder(from: old, to: workout)
        }
        // The question and the undo steps belong to the logging screen of the open workout.
        if !workout.isOpen, model.logData != nil { model.logData = nil }
        try core.save()
        let stored = model.record
        core.changes.workoutWritten(stored, replacing: old)
        return stored
    }

    /// Reads a workout, applies a LiftCore change and writes the result when it differs.
    func edit(
        _ workoutID: UUID,
        _ change: (WorkoutRecord) throws -> WorkoutRecord
    ) throws(StoreError) -> WorkoutRecord {
        try core.run {
            let old = try require(workoutID)
            let new = try change(old)
            guard new != old else { return old }
            return try write(new, replacing: old)
        }
    }

    private func requireNoOpenWorkout() throws {
        if let open = try openWorkout() {
            throw StoreError.openWorkoutExists(open.id)
        }
    }

    private func remove(_ old: WorkoutRecord, now: Date, undo: UndoService?) throws {
        // The open question and the undo steps of an open workout come back with it.
        let log = old.isOpen ? try core.records.model(Workout.self, uuid: old.id)?.log : nil
        try core.records.delete(Workout.self, uuid: old.id, now: now, save: false)
        try core.save()
        core.changes.workoutDeleted(old)
        undo?.register(kind: old.isOpen ? .discardedWorkout : .workout, snapshots: [.workout(old)], now: now) { _ in
            _ = try restoreWorkout(old, log: log)
        }
    }

    private static func preview(
        of day: PlanDayRecord,
        library: [ExerciseRecord],
        history: [WorkoutRecord],
        notFeelingWell: Bool,
        isDeload: Bool,
        now: Date,
        unit: WeightUnit
    ) -> PlanDayPreview {
        let byID = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let items = day.orderedItems
        // The builder leaves out the items whose exercise is not in the library, in this order.
        let planned = items.filter { byID[$0.exerciseID] != nil }
        var placeholderNumber = 0
        let workout = WorkoutBuilder.start(
            planDay: day,
            exercises: library,
            history: history,
            now: now,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload,
            unit: unit,
            idGenerator: {
                // Placeholder ids, the same for every preview: two previews of the same data are equal.
                placeholderNumber += 1
                let digits = String(placeholderNumber)
                let padded = String(repeating: "0", count: max(0, 12 - digits.count)) + digits
                return UUID(uuidString: "50524556-4945-4000-8000-\(padded)") ?? UUID()
            }
        )
        let references = ProgressionEngine.referenceSessions(
            for: planned.map(\.exerciseID),
            planDayID: day.id,
            history: history,
            before: now
        )
        var previews: [PlanItemPreview] = []
        for (index, entry) in workout.orderedExercises.enumerated() where index < planned.count {
            let item = planned[index]
            guard let exercise = byID[item.exerciseID] else { continue }
            let reference = index < references.count ? references[index] : nil
            previews.append(
                PlanItemPreview(
                    planItem: item,
                    exercise: exercise,
                    entry: entry,
                    lastResult: reference.map { History.lastResult(from: $0, loadType: exercise.loadType) }
                )
            )
        }
        return PlanDayPreview(
            planDay: day,
            items: previews,
            missingExerciseItemIDs: items.filter { byID[$0.exerciseID] == nil }.map(\.id)
        )
    }
}

// MARK: - Previews

/// One plan item as Today shows it: what starting the workout now would give for it.
public struct PlanItemPreview: Hashable, Sendable, Identifiable {
    /// The plan item.
    public var planItem: PlanItemRecord
    /// The exercise the item names.
    public var exercise: ExerciseRecord
    /// The workout entry that starting the day now would create: effective rep range, rest time,
    /// weight step and planned sets, the suggestion and the prefilled sets. Its UUIDs are
    /// throw-away values: nothing is stored.
    public var entry: WorkoutExerciseRecord
    /// The session the suggestion is computed from and the sets are prefilled from (the same plan
    /// day first, lighter weeks left out); `nil` when the exercise has no history. Because it is
    /// that session, the line "last time" and the suggestion next to it never contradict each other.
    public var lastResult: LastResult?

    /// The plan item's UUID.
    public var id: UUID { planItem.id }

    /// The suggestion for the next session; `nil` only for records written by older versions.
    public var suggestion: Suggestion? { entry.suggestion }

    /// Creates a preview. Normally produced by ``WorkoutStore/preview(planDay:notFeelingWell:isDeload:now:)``.
    public init(
        planItem: PlanItemRecord,
        exercise: ExerciseRecord,
        entry: WorkoutExerciseRecord,
        lastResult: LastResult?
    ) {
        self.planItem = planItem
        self.exercise = exercise
        self.entry = entry
        self.lastResult = lastResult
    }
}

/// One plan day as Today shows it.
public struct PlanDayPreview: Hashable, Sendable, Identifiable {
    /// The plan day.
    public var planDay: PlanDayRecord
    /// The items of the day in plan order. Items whose exercise is not in the library are left
    /// out, as they are when the workout is started.
    public var items: [PlanItemPreview]
    /// The plan items that were left out because their exercise is not in the library.
    public var missingExerciseItemIDs: [UUID]

    /// The plan day's UUID.
    public var id: UUID { planDay.id }

    /// Creates a preview. Normally produced by ``WorkoutStore/preview(planDay:notFeelingWell:isDeload:now:)``.
    public init(planDay: PlanDayRecord, items: [PlanItemPreview], missingExerciseItemIDs: [UUID] = []) {
        self.planDay = planDay
        self.items = items
        self.missingExerciseItemIDs = missingExerciseItemIDs
    }
}
