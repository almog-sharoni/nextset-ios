import Foundation
import LiftCore
import SwiftData

// MARK: - Workout

extension Workout: RecordBacked {
    /// Whether the workout is open or done.
    ///
    /// An unknown stored value (written by a newer version of the app) is read the way LiftCore
    /// decodes a `WorkoutRecord`: `.done` when the workout has an ``endedAt``, else `.open`. A
    /// finished workout is therefore never taken for the open one.
    public var status: WorkoutStatus {
        get {
            if let known = WorkoutStatus(rawValue: statusRaw) {
                return known
            }
            return endedAt != nil ? .done : WorkoutStatus.unknownFallback
        }
        set { statusRaw = newValue.rawValue }
    }

    /// The exercises sorted by ``WorkoutExercise/order`` (ties by UUID).
    public var orderedExercises: [WorkoutExercise] {
        sortedChildren(exercises) { $0.order }
    }

    /// The cardio done in the workout, sorted by ``CardioEntry/date`` (ties by UUID).
    public var orderedCardio: [CardioEntry] {
        sortedChildren(cardio) { $0.date }
    }

    /// The workout as a LiftCore record, with its exercises, their sets and its cardio in order.
    public var record: WorkoutRecord {
        WorkoutRecord(
            id: uuid,
            planDayID: planDayID,
            name: name,
            colorHex: colorHex,
            startedAt: startedAt,
            endedAt: endedAt,
            status: status,
            notes: notes,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload,
            averageHeartRate: averageHeartRate,
            exercises: orderedExercises.map(\.record),
            cardio: orderedCardio.map(\.record),
            updatedAt: updatedAt
        )
    }

    /// Makes the workout equal to `record` (see ``RecordBacked/apply(_:context:)``): exercises, sets
    /// and cardio are inserted or updated by UUID, and those the record does not list are deleted.
    /// A cardio entry that stood on its own and is listed here moves into the workout.
    public func apply(_ record: WorkoutRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the workouts with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<Workout> {
        #Predicate<Workout> { $0.uuid == uuid }
    }

    /// Sets ``planDayID`` and the ``planDay`` link together; `nil` clears both.
    /// Does not change ``updatedAt``; call ``RecordBacked/touch(at:)`` as well.
    public func setPlanDay(_ planDay: PlanDay?) {
        planDayID = planDay?.uuid
        self.planDay = planDay
    }
}

extension Workout: SessionApplicable {
    func apply(_ record: WorkoutRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.planDayID, to: record.planDayID)
        setIfChanged(\.name, to: record.name)
        setIfChanged(\.colorHex, to: record.colorHex)
        setIfChanged(\.startedAt, to: record.startedAt)
        setIfChanged(\.endedAt, to: record.endedAt)
        setIfChanged(\.statusRaw, to: record.status.rawValue)
        setIfChanged(\.notes, to: record.notes)
        setIfChanged(\.notFeelingWell, to: record.notFeelingWell)
        setIfChanged(\.isDeload, to: record.isDeload)
        setIfChanged(\.averageHeartRate, to: record.averageHeartRate)
        let target = try session.planDay(for: record.planDayID, current: planDay)
        if !UpsertSession.isSame(planDay, target) {
            planDay = target
        }
        try session.sync(record.exercises, of: self, current: exercises, link: \WorkoutExercise.workout)
        try session.sync(record.cardio, of: self, current: cardio, link: \CardioEntry.workout)
    }
}

extension Workout {
    /// The open question and the undo steps; an empty log when there is none or it cannot be read.
    public var log: WorkoutLog {
        get { logData.flatMap { try? JSONDecoder().decode(WorkoutLog.self, from: $0) } ?? WorkoutLog() }
        set { logData = newValue == WorkoutLog() ? nil : try? JSONEncoder().encode(newValue) }
    }
}

// MARK: - WorkoutExercise

extension WorkoutExercise: RecordBacked {
    /// The suggestion shown when the workout started; `nil` for none. Stored as JSON in
    /// ``suggestionData``; data that cannot be read gives `nil`.
    public var suggestion: Suggestion? {
        get {
            guard let suggestionData else { return nil }
            return try? JSONDecoder().decode(Suggestion.self, from: suggestionData)
        }
        set {
            guard let newValue else {
                suggestionData = nil
                return
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            suggestionData = try? encoder.encode(newValue)
        }
    }

    /// The sets sorted by ``WorkoutSet/order`` (ties by UUID).
    public var orderedSets: [WorkoutSet] {
        sortedChildren(sets) { $0.order }
    }

    /// The entry as a LiftCore record, with its sets in order.
    public var record: WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: uuid,
            exerciseID: exerciseID,
            order: order,
            notes: notes,
            machine: machine,
            plannedSets: plannedSets,
            repMin: repMin,
            repMax: repMax,
            restSeconds: restSeconds,
            stepKg: stepKg,
            supersetGroup: supersetGroup,
            isFromPlan: isFromPlan,
            suggestion: suggestion,
            suggestionAccepted: suggestionAccepted,
            sets: orderedSets.map(\.record),
            updatedAt: updatedAt
        )
    }

    /// Makes the entry equal to `record` (see ``RecordBacked/apply(_:context:)``): sets are inserted
    /// or updated by UUID, and those the record does not list are deleted. The owning workout is not
    /// changed. ``exercise`` is linked when the store holds the exercise named by `exerciseID`.
    public func apply(_ record: WorkoutExerciseRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the workout exercises with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<WorkoutExercise> {
        #Predicate<WorkoutExercise> { $0.uuid == uuid }
    }

    /// Points the entry at another exercise: sets ``exerciseID`` and the ``exercise`` link together.
    /// Does not change ``updatedAt``; call ``RecordBacked/touch(at:)`` as well.
    public func setExercise(_ exercise: Exercise) {
        exerciseID = exercise.uuid
        self.exercise = exercise
    }
}

extension WorkoutExercise: SessionApplicable {
    func apply(_ record: WorkoutExerciseRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.exerciseID, to: record.exerciseID)
        setIfChanged(\.order, to: record.order)
        setIfChanged(\.notes, to: record.notes)
        setIfChanged(\.machine, to: record.machine)
        setIfChanged(\.plannedSets, to: record.plannedSets)
        setIfChanged(\.repMin, to: record.repMin)
        setIfChanged(\.repMax, to: record.repMax)
        setIfChanged(\.restSeconds, to: record.restSeconds)
        setIfChanged(\.stepKg, to: record.stepKg)
        setIfChanged(\.supersetGroup, to: record.supersetGroup)
        setIfChanged(\.isFromPlan, to: record.isFromPlan)
        if suggestion != record.suggestion {
            suggestion = record.suggestion
        }
        setIfChanged(\.suggestionAccepted, to: record.suggestionAccepted)
        let target = try session.exercise(for: record.exerciseID, current: exercise)
        if !UpsertSession.isSame(exercise, target) {
            exercise = target
        }
        try session.sync(record.sets, of: self, current: sets, link: \WorkoutSet.workoutExercise)
    }

    var owner: (any RecordBacked)? { workout }
}

// MARK: - WorkoutSet

extension WorkoutSet: RecordBacked {
    /// The kind of set. An unknown stored value reads as `.working`.
    public var type: SetType {
        get { SetType(lenient: typeRaw) }
        set { typeRaw = newValue.rawValue }
    }

    /// `true` when the set was marked done.
    public var isDone: Bool { completedAt != nil }

    /// The set as a LiftCore record.
    public var record: SetRecord {
        SetRecord(
            id: uuid,
            order: order,
            type: type,
            weightKg: weightKg,
            reps: reps,
            rir: rir,
            completedAt: completedAt,
            updatedAt: updatedAt
        )
    }

    /// Makes the set equal to `record` (see ``RecordBacked/apply(_:context:)``). The owning workout
    /// exercise is not changed.
    public func apply(_ record: SetRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the sets with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<WorkoutSet> {
        #Predicate<WorkoutSet> { $0.uuid == uuid }
    }
}

extension WorkoutSet: SessionApplicable {
    func apply(_ record: SetRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.order, to: record.order)
        setIfChanged(\.typeRaw, to: record.type.rawValue)
        setIfChanged(\.weightKg, to: record.weightKg)
        setIfChanged(\.reps, to: record.reps)
        setIfChanged(\.rir, to: record.rir)
        setIfChanged(\.completedAt, to: record.completedAt)
    }

    var owner: (any RecordBacked)? { workoutExercise }
}

// MARK: - CardioEntry

extension CardioEntry: RecordBacked {
    /// The known cardio type; `nil` when ``type`` is a custom name.
    public var knownType: CardioType? { CardioType(rawValue: type) }

    /// `true` when the entry is not part of a workout.
    public var isStandalone: Bool { workout == nil }

    /// The entry as a LiftCore record. `workoutID` is the UUID of the owning workout, `nil` for an
    /// entry on its own.
    public var record: CardioRecord {
        CardioRecord(
            id: uuid,
            workoutID: workout?.uuid,
            date: date,
            type: type,
            minutes: minutes,
            speedKmh: speedKmh,
            inclinePercent: inclinePercent,
            notes: notes,
            updatedAt: updatedAt
        )
    }

    /// Makes the entry equal to `record` (see ``RecordBacked/apply(_:context:)``), including where
    /// it sits: it moves into the workout named by `workoutID`, and stands on its own when
    /// `workoutID` is `nil` or names no workout of the store.
    public func apply(_ record: CardioRecord, context: ModelContext) throws {
        let session = UpsertSession(context: context)
        let isNew = modelContext == nil
        if isNew {
            context.insert(self)
        }
        setIfChanged(\.uuid, to: record.id)
        session.adopt(self, isNew: isNew)
        try session.upsertCardio(record)
        try session.finish()
    }

    /// A predicate that matches the cardio entries with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<CardioEntry> {
        #Predicate<CardioEntry> { $0.uuid == uuid }
    }
}

extension CardioEntry: SessionApplicable {
    /// Writes the fields only. Where the entry sits is decided by the caller: the owning workout
    /// when it is applied as a child, `UpsertSession.upsertCardio(_:)` otherwise.
    func apply(_ record: CardioRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.date, to: record.date)
        setIfChanged(\.type, to: record.type)
        setIfChanged(\.minutes, to: record.minutes)
        setIfChanged(\.speedKmh, to: record.speedKmh)
        setIfChanged(\.inclinePercent, to: record.inclinePercent)
        setIfChanged(\.notes, to: record.notes)
    }

    var owner: (any RecordBacked)? { workout }
}
