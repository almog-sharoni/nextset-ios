import Foundation
import LiftCore
import SwiftData

/// Why a ``RecordStore`` operation could not be done.
public enum RecordStoreError: Error, Hashable, Sendable {
    /// A child record was to be written under a parent that is not in the store.
    /// - Parameters:
    ///   - kind: The kind of the missing parent.
    ///   - uuid: The UUID that was looked for.
    case parentNotFound(kind: MergeEntity, uuid: UUID)
}

/// What ``RecordStore/removeExercise(uuid:now:save:)`` did.
public enum ExerciseRemoval: String, Hashable, Sendable {
    /// The exercise had no history and was deleted.
    case deleted
    /// The exercise has history, so it was archived instead (`isArchived = true`).
    case archived
    /// No exercise with that UUID is in the store.
    case notFound
}

/// Reads and writes LiftCore records in a `ModelContext`, by UUID.
///
/// This is the one place where records and models meet: the feature stores and view models build
/// and change records with LiftCore and hand them to a `RecordStore`.
///
/// Writing:
/// - `upsert` makes the stored model equal to the record: it is inserted when its UUID is not in
///   the store and updated otherwise; children are inserted or updated by UUID and children that
///   the record does not list are deleted. `updatedAt` is written as given.
/// - Every write saves the context unless `save: false` is passed; call ``save()`` afterwards to
///   group several writes into one save.
/// - Writing a single child (`upsert(_:inPlan:)`, …) or deleting one moves the parent's
///   `updatedAt` forward when the child is new to the parent, leaves it or moves to another one.
///
/// There is no unique constraint on `uuid` (CloudKit does not allow one). Should a sync ever leave
/// two models with the same UUID, reads return the one with the newest `updatedAt`.
@MainActor
public struct RecordStore {
    /// The context the store reads and writes.
    public let context: ModelContext

    /// Creates a store on a context, normally the container's `mainContext`.
    public init(context: ModelContext) {
        self.context = context
    }

    // MARK: Models

    /// The model with the given UUID; `nil` when there is none.
    /// - Parameters:
    ///   - type: The model class, for example `Workout.self`.
    ///   - uuid: The UUID to look for.
    public func model<Model: RecordBacked>(_ type: Model.Type, uuid: UUID) throws -> Model? {
        try context.fetch(FetchDescriptor<Model>(predicate: Model.predicate(uuid: uuid)))
            .filter { !$0.isDeleted }
            .max { $0.updatedAt < $1.updatedAt }
    }

    /// All models of a class.
    /// - Parameters:
    ///   - type: The model class.
    ///   - predicate: Limits the result; `nil` for all.
    ///   - sortBy: The order of the result; unspecified when empty.
    public func models<Model: RecordBacked>(
        _ type: Model.Type,
        where predicate: Predicate<Model>? = nil,
        sortBy: [SortDescriptor<Model>] = []
    ) throws -> [Model] {
        try context.fetch(FetchDescriptor<Model>(predicate: predicate, sortBy: sortBy))
    }

    /// The number of stored models of a class.
    public func count<Model: RecordBacked>(_ type: Model.Type) throws -> Int {
        try context.fetchCount(FetchDescriptor<Model>())
    }

    // MARK: Records

    /// The record with the given UUID, children included; `nil` when there is none.
    public func record<Model: RecordBacked>(_ type: Model.Type, uuid: UUID) throws -> Model.Record? {
        try model(type, uuid: uuid)?.record
    }

    /// All models of a class as records, in no particular order, one per UUID.
    /// - Parameters:
    ///   - type: The model class.
    ///   - predicate: Limits the result; `nil` for all.
    public func records<Model: RecordBacked>(
        _ type: Model.Type,
        where predicate: Predicate<Model>? = nil
    ) throws -> [Model.Record] {
        var newest: [UUID: Model.Record] = [:]
        var order: [UUID] = []
        for model in try context.fetch(FetchDescriptor<Model>(predicate: predicate)) where !model.isDeleted {
            let record = model.record
            if let known = newest[record.id] {
                if known.updatedAt >= record.updatedAt { continue }
            } else {
                order.append(record.id)
            }
            newest[record.id] = record
        }
        return order.compactMap { newest[$0] }
    }

    /// The exercise library, archived exercises included, sorted by name.
    public func exerciseRecords() throws -> [ExerciseRecord] {
        try BackupContents(exercises: records(Exercise.self)).canonicalized().exercises
    }

    /// All plans with their days and items, sorted by `sortOrder`.
    public func planRecords() throws -> [PlanRecord] {
        try BackupContents(plans: records(Plan.self)).canonicalized().plans
    }

    /// The workouts with their exercises, sets and cardio, oldest first (by `startedAt`).
    /// - Parameter status: `.open` or `.done` to get only those; `nil` (the default) for all.
    ///   This is the history that the LiftCore queries take. A workout whose stored status is
    ///   unknown counts as what ``Workout/status`` reads it as (done when it has an end time).
    public func workoutRecords(status: WorkoutStatus? = nil) throws -> [WorkoutRecord] {
        let workouts: [WorkoutRecord]
        if let status, status == .open {
            let raw = status.rawValue
            let openRaw = WorkoutStatus.open.rawValue
            let doneRaw = WorkoutStatus.done.rawValue
            // The fetch narrows by the stored text and lets rows with an unknown status through;
            // the typed status of the record then decides.
            workouts = try records(Workout.self, where: #Predicate<Workout> {
                $0.statusRaw == raw || ($0.statusRaw != openRaw && $0.statusRaw != doneRaw)
            }).filter { $0.status == status }
        } else {
            // The whole history: load the children in a few fetches, not one by one while mapping.
            var exercises = FetchDescriptor<WorkoutExercise>()
            exercises.relationshipKeyPathsForPrefetching = [\.sets]
            _ = try context.fetch(exercises)
            var all = FetchDescriptor<Workout>()
            all.relationshipKeyPathsForPrefetching = [\.exercises, \.cardio]
            _ = try context.fetch(all)
            workouts = try records(Workout.self).filter { status == nil || $0.status == status }
        }
        return BackupContents(workouts: workouts).canonicalized().workouts
    }

    /// The cardio entries that are not part of a workout, oldest first. Cardio done in a workout is
    /// in that workout's record.
    public func cardioRecords() throws -> [CardioRecord] {
        let standalone = try context.fetch(FetchDescriptor<CardioEntry>())
            .filter { !$0.isDeleted && $0.workout == nil }
            .map(\.record)
        return BackupContents(cardio: standalone).canonicalized().cardio
    }

    /// All body measurements, oldest first.
    /// - Parameter kind: `.weight`, `.waist` or `.other` (measurements of a kind this version does
    ///   not know) to get only those; `nil` (the default) for all.
    public func bodyMeasurementRecords(kind: MeasurementKind? = nil) throws -> [BodyMeasurementRecord] {
        let all = try BackupContents(bodyMeasurements: records(BodyMeasurement.self)).canonicalized().bodyMeasurements
        guard let kind else { return all }
        return all.filter { $0.kind == kind }
    }

    /// All nutrition days with their items, sorted by `dayKey`.
    public func dailyNutritionRecords() throws -> [DailyNutritionRecord] {
        try BackupContents(dailyNutrition: records(DailyNutrition.self)).canonicalized().dailyNutrition
    }

    /// The saved foods, sorted by name.
    public func savedFoodRecords() throws -> [SavedFoodRecord] {
        try BackupContents(savedFoods: records(SavedFood.self)).canonicalized().savedFoods
    }

    /// The goals, sorted by UUID. The app keeps one.
    public func goalRecords() throws -> [GoalRecord] {
        try BackupContents(goals: records(Goal.self)).canonicalized().goals
    }

    /// Everything in the store as records, in the normal form of `BackupContents.canonicalized()`.
    /// - Parameter settings: The settings snapshot to put next to the records; empty by default.
    public func contents(settings: [String: String] = [:]) throws -> BackupContents {
        let standaloneCardio = try context.fetch(FetchDescriptor<CardioEntry>())
            .filter { !$0.isDeleted && $0.workout == nil }
            .map(\.record)
        return try BackupContents(
            exercises: records(Exercise.self),
            plans: records(Plan.self),
            workouts: records(Workout.self),
            cardio: standaloneCardio,
            bodyMeasurements: records(BodyMeasurement.self),
            dailyNutrition: records(DailyNutrition.self),
            savedFoods: records(SavedFood.self),
            goals: records(Goal.self),
            settings: settings
        ).canonicalized()
    }

    // MARK: Writing top-level records

    /// Inserts or updates an exercise. Plan items and workout exercises that name a newly inserted
    /// exercise by UUID are linked to it.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: ExerciseRecord, save: Bool = true) throws -> Exercise {
        try write(save: save) { try $0.upsert(Exercise.self, record) }
    }

    /// Inserts or updates a plan with its days and items. Days and items the record does not list
    /// are deleted.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: PlanRecord, save: Bool = true) throws -> Plan {
        try write(save: save) { try $0.upsert(Plan.self, record) }
    }

    /// Inserts or updates a workout with its exercises, sets and cardio. Children the record does
    /// not list are deleted.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: WorkoutRecord, save: Bool = true) throws -> Workout {
        try write(save: save) { try $0.upsert(Workout.self, record) }
    }

    /// Inserts or updates a cardio entry and puts it where `workoutID` says: inside that workout,
    /// or on its own when `workoutID` is `nil` or names no workout of the store. A workout the
    /// entry joins or leaves gets its `updatedAt` moved forward to the record's.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: CardioRecord, save: Bool = true) throws -> CardioEntry {
        try write(save: save) { session in
            let previous = try session.find(CardioEntry.self, uuid: record.id)?.workout
            let entry = try session.upsertCardio(record)
            if !UpsertSession.isSame(previous, entry.workout) {
                previous?.touchIfOlder(than: record.updatedAt)
                entry.workout?.touchIfOlder(than: record.updatedAt)
            }
            return entry
        }
    }

    /// Inserts or updates a body measurement.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: BodyMeasurementRecord, save: Bool = true) throws -> BodyMeasurement {
        try write(save: save) { try $0.upsert(BodyMeasurement.self, record) }
    }

    /// Inserts or updates a nutrition day with its items. Items the record does not list are
    /// deleted.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: DailyNutritionRecord, save: Bool = true) throws -> DailyNutrition {
        try write(save: save) { try $0.upsert(DailyNutrition.self, record) }
    }

    /// Inserts or updates a saved food.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: SavedFoodRecord, save: Bool = true) throws -> SavedFood {
        try write(save: save) { try $0.upsert(SavedFood.self, record) }
    }

    /// Inserts or updates a goal.
    /// - Returns: The stored model.
    @discardableResult
    public func upsert(_ record: GoalRecord, save: Bool = true) throws -> Goal {
        try write(save: save) { try $0.upsert(Goal.self, record) }
    }

    // MARK: Writing children

    /// Inserts or updates one day of a plan, with its items. A day that was in another plan moves.
    /// - Throws: ``RecordStoreError/parentNotFound(kind:uuid:)`` when the plan is not in the store.
    @discardableResult
    public func upsert(_ record: PlanDayRecord, inPlan planID: UUID, save: Bool = true) throws -> PlanDay {
        try write(save: save) { session in
            let plan = try parent(Plan.self, planID, .plan, in: session)
            return try session.upsertChild(record, of: plan, link: \PlanDay.plan)
        }
    }

    /// Inserts or updates one item of a plan day. An item that was in another day moves.
    /// - Throws: ``RecordStoreError/parentNotFound(kind:uuid:)`` when the day is not in the store.
    @discardableResult
    public func upsert(_ record: PlanItemRecord, inPlanDay planDayID: UUID, save: Bool = true) throws -> PlanItem {
        try write(save: save) { session in
            let day = try parent(PlanDay.self, planDayID, .planDay, in: session)
            return try session.upsertChild(record, of: day, link: \PlanItem.planDay)
        }
    }

    /// Inserts or updates one exercise of a workout, with its sets. An entry that was in another
    /// workout moves.
    /// - Throws: ``RecordStoreError/parentNotFound(kind:uuid:)`` when the workout is not in the store.
    @discardableResult
    public func upsert(
        _ record: WorkoutExerciseRecord,
        inWorkout workoutID: UUID,
        save: Bool = true
    ) throws -> WorkoutExercise {
        try write(save: save) { session in
            let workout = try parent(Workout.self, workoutID, .workout, in: session)
            return try session.upsertChild(record, of: workout, link: \WorkoutExercise.workout)
        }
    }

    /// Inserts or updates one set of a workout exercise. A set that was in another entry moves.
    /// - Throws: ``RecordStoreError/parentNotFound(kind:uuid:)`` when the workout exercise is not in
    ///   the store.
    @discardableResult
    public func upsert(
        _ record: SetRecord,
        inWorkoutExercise workoutExerciseID: UUID,
        save: Bool = true
    ) throws -> WorkoutSet {
        try write(save: save) { session in
            let entry = try parent(WorkoutExercise.self, workoutExerciseID, .workoutExercise, in: session)
            return try session.upsertChild(record, of: entry, link: \WorkoutSet.workoutExercise)
        }
    }

    /// Inserts or updates one food item of a nutrition day. An item that was in another day moves.
    /// - Throws: ``RecordStoreError/parentNotFound(kind:uuid:)`` when the day is not in the store.
    @discardableResult
    public func upsert(
        _ record: NutritionItemRecord,
        inDay dayID: UUID,
        save: Bool = true
    ) throws -> NutritionItem {
        try write(save: save) { session in
            let day = try parent(DailyNutrition.self, dayID, .dailyNutrition, in: session)
            return try session.upsertChild(record, of: day, link: \NutritionItem.day)
        }
    }

    // MARK: Deleting

    /// Deletes the model with the given UUID and everything it owns. When the model is a child,
    /// its parent's `updatedAt` moves forward to `now`.
    ///
    /// An exercise is the exception: one that has history is archived, never deleted; the call is
    /// the same as ``removeExercise(uuid:now:save:)``.
    /// - Parameters:
    ///   - type: The model class.
    ///   - uuid: The UUID to delete.
    ///   - now: The time of the change.
    ///   - save: `false` to leave saving to the caller.
    /// - Returns: `true` when something was deleted (or, for an exercise with history, archived).
    @discardableResult
    public func delete<Model: RecordBacked>(
        _ type: Model.Type,
        uuid: UUID,
        now: Date = Date(),
        save: Bool = true
    ) throws -> Bool {
        if ObjectIdentifier(type) == ObjectIdentifier(Exercise.self) {
            return try removeExercise(uuid: uuid, now: now, save: save) != .notFound
        }
        let matches = try context.fetch(FetchDescriptor<Model>(predicate: Model.predicate(uuid: uuid)))
            .filter { !$0.isDeleted }
        guard !matches.isEmpty else { return false }
        let session = UpsertSession(context: context)
        for model in matches {
            (model as? any SessionApplicable)?.owner?.touchIfOlder(than: now)
            session.removeFromOwner(model)
        }
        if save {
            try self.save()
        }
        return true
    }

    /// Deletes a model and everything it owns. When the model is a child, its parent's
    /// `updatedAt` moves forward to `now`.
    ///
    /// An exercise that has history is archived instead, as by ``removeExercise(uuid:now:save:)``.
    public func delete<Model: RecordBacked>(_ model: Model, now: Date = Date(), save: Bool = true) throws {
        if let exercise = model as? Exercise {
            _ = try remove([exercise], uuid: exercise.uuid, now: now)
        } else {
            (model as? any SessionApplicable)?.owner?.touchIfOlder(than: now)
            UpsertSession(context: context).removeFromOwner(model)
        }
        if save {
            try self.save()
        }
    }

    /// Removes an exercise from the library: deletes it when no workout exercise refers to it, and
    /// archives it (`isArchived = true`, `updatedAt = now`) when it has history. An exercise that
    /// is archived already is left as it is. Plan items that use a deleted exercise keep its UUID;
    /// removing them is the caller's choice.
    /// - Returns: What was done.
    @discardableResult
    public func removeExercise(uuid: UUID, now: Date = Date(), save: Bool = true) throws -> ExerciseRemoval {
        let matches = try context.fetch(FetchDescriptor<Exercise>(predicate: Exercise.predicate(uuid: uuid)))
            .filter { !$0.isDeleted }
        let result = try remove(matches, uuid: uuid, now: now)
        if save {
            try self.save()
        }
        return result
    }

    /// Deletes every model of every class. Used before a full replace and by tests.
    public func deleteAll(save: Bool = true) throws {
        let session = UpsertSession(context: context)
        for type in AppSchema.models {
            try deleteAll(of: type, session: session)
        }
        if save {
            try self.save()
        }
    }

    // MARK: References and saving

    /// Sets the `exercise` link of every plan item and workout exercise, and the `planDay` link of
    /// every workout, from the UUID each of them stores. ``upsert(_:save:)-(ExerciseRecord,_)`` and
    /// the other writes keep the links up to date; this is for models changed in other ways.
    public func relinkReferences(save: Bool = true) throws {
        try UpsertSession(context: context).relinkAll()
        if save {
            try self.save()
        }
    }

    /// Saves the context. Saving a context without changes does nothing.
    ///
    /// The save is always asked for; `ModelContext.hasChanges` is not consulted first, so that a
    /// change the context has not counted yet can never be left behind.
    public func save() throws {
        try context.saveOrForget()
    }

    // MARK: Private

    private func write<Result>(save: Bool, _ body: (UpsertSession) throws -> Result) throws -> Result {
        let session = UpsertSession(context: context)
        let result = try body(session)
        try session.finish()
        if save {
            try self.save()
        }
        return result
    }

    private func parent<Model: SessionApplicable>(
        _ type: Model.Type,
        _ uuid: UUID,
        _ kind: MergeEntity,
        in session: UpsertSession
    ) throws -> Model {
        guard let model = try session.find(type, uuid: uuid) else {
            throw RecordStoreError.parentNotFound(kind: kind, uuid: uuid)
        }
        return model
    }

    /// Archives the given exercises (all stored under `uuid`) when a workout exercise names that
    /// UUID, and deletes them otherwise. Nothing is saved.
    private func remove(_ exercises: [Exercise], uuid: UUID, now: Date) throws -> ExerciseRemoval {
        guard !exercises.isEmpty else { return .notFound }
        let uses = try context.fetchCount(
            FetchDescriptor<WorkoutExercise>(predicate: #Predicate<WorkoutExercise> { $0.exerciseID == uuid })
        )
        if uses > 0 {
            for exercise in exercises where !exercise.isArchived {
                exercise.isArchived = true
                exercise.touch(at: now)
            }
            return .archived
        }
        let session = UpsertSession(context: context)
        for exercise in exercises {
            session.deleteTree(exercise)
        }
        return .deleted
    }

    private func deleteAll<Model: PersistentModel>(of type: Model.Type, session: UpsertSession) throws {
        for model in try context.fetch(FetchDescriptor<Model>()) {
            session.deleteTree(model)
        }
    }
}
