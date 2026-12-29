import Foundation
import LiftCore
import SwiftData

/// One pass of writing records into a `ModelContext`.
///
/// The session finds models by UUID, creates the missing ones, keeps the children of a parent in
/// step with the record's list and keeps the links to exercises and plan days up to date. It never
/// saves; the caller does.
///
/// Two things are postponed until ``finish()`` so that the order in which records are applied does
/// not matter:
/// - A child that a parent no longer lists is deleted only if no other parent has claimed it in the
///   meantime (a set or a plan day can move from one parent to another).
/// - The links to an exercise or plan day created in this session are set on the models that
///   refer to it by UUID.
///
/// A session is used on the actor of its context and is thrown away after ``finish()``.
final class UpsertSession {
    /// The context the session reads and writes.
    let context: ModelContext

    /// Models already looked up or created, per model type and UUID.
    private var tables: [ObjectIdentifier: [UUID: any PersistentModel]] = [:]
    /// UUIDs that were looked up and not found, per model type.
    private var misses: [ObjectIdentifier: Set<UUID>] = [:]
    /// `true` when ``tables`` hold every model of the context, so nothing needs to be fetched.
    private var isPreloaded = false
    /// Models deleted in this session. They are kept alive so their identity stays unique.
    private var deleted: [ObjectIdentifier: any PersistentModel] = [:]
    /// Deletions of children that their parent no longer lists, run by ``finish()``.
    private var pendingRemovals: [() -> Void] = []
    /// Exercises created in this session; references to them are linked by ``finish()``.
    private var createdExercises: [Exercise] = []
    /// Plan days created in this session; references to them are linked by ``finish()``.
    private var createdPlanDays: [PlanDay] = []

    /// Creates a session that looks models up one by one. Right for writing a few records.
    init(context: ModelContext) {
        self.context = context
    }

    /// Reads every model of the context once, so that the session needs no further fetches. Right
    /// for writing many records (restore, seeding).
    func preload() throws {
        try preload(Exercise.self)
        try preload(Plan.self)
        try preload(PlanDay.self)
        try preload(PlanItem.self)
        try preload(Workout.self)
        try preload(WorkoutExercise.self)
        try preload(WorkoutSet.self)
        try preload(CardioEntry.self)
        try preload(BodyMeasurement.self)
        try preload(DailyNutrition.self)
        try preload(NutritionItem.self)
        try preload(SavedFood.self)
        try preload(Goal.self)
        isPreloaded = true
    }

    private func preload<Model: SessionApplicable>(_ type: Model.Type) throws {
        var table: [UUID: any PersistentModel] = [:]
        for model in try context.fetch(FetchDescriptor<Model>()) where !model.isDeleted {
            if let known = table[model.uuid] as? Model, known.updatedAt >= model.updatedAt {
                continue
            }
            table[model.uuid] = model
        }
        tables[ObjectIdentifier(type)] = table
    }

    // MARK: Lookup

    /// `true` when the model was deleted, in this session or before it.
    func isGone(_ model: any PersistentModel) -> Bool {
        deleted[ObjectIdentifier(model)] != nil || model.isDeleted
    }

    /// The model with the given UUID, or `nil`. When the store holds the UUID more than once (which
    /// only a sync of two devices can cause, there is no unique constraint), the newest wins.
    func find<Model: SessionApplicable>(_ type: Model.Type, uuid: UUID) throws -> Model? {
        let key = ObjectIdentifier(type)
        if let known = tables[key]?[uuid] as? Model {
            if !isGone(known) {
                return known
            }
            tables[key]?[uuid] = nil
        }
        if isPreloaded || misses[key]?.contains(uuid) == true {
            return nil
        }
        let matches = try context.fetch(FetchDescriptor<Model>(predicate: Model.predicate(uuid: uuid)))
        let newest = matches
            .filter { !isGone($0) }
            .max { $0.updatedAt < $1.updatedAt }
        if let newest {
            tables[key, default: [:]][uuid] = newest
        } else {
            misses[key, default: []].insert(uuid)
        }
        return newest
    }

    /// Creates a model with the given UUID and inserts it into the context.
    func create<Model: SessionApplicable>(_ type: Model.Type, uuid: UUID) -> Model {
        let model = Model()
        model.uuid = uuid
        context.insert(model)
        adopt(model, isNew: true)
        return model
    }

    /// Makes a model known to the session under its current UUID.
    /// - Parameter isNew: `true` when the model was not in the store before this session.
    func adopt<Model: SessionApplicable>(_ model: Model, isNew: Bool) {
        let key = ObjectIdentifier(Model.self)
        tables[key, default: [:]][model.uuid] = model
        misses[key]?.remove(model.uuid)
        guard isNew else { return }
        if let exercise = model as? Exercise {
            createdExercises.append(exercise)
        } else if let planDay = model as? PlanDay {
            createdPlanDays.append(planDay)
        }
    }

    /// Finds the model of a record or creates it, then applies the record.
    @discardableResult
    func upsert<Model: SessionApplicable>(_ type: Model.Type, _ record: Model.Record) throws -> Model {
        let model = try find(type, uuid: record.id) ?? create(type, uuid: record.id)
        try model.apply(record, session: self)
        return model
    }

    /// Finds the cardio entry of a record or creates it, puts it where `workoutID` says and applies
    /// the record. An entry whose `workoutID` names no workout of the store stands on its own, the
    /// same rule as `BackupContents.canonicalized()`.
    @discardableResult
    func upsertCardio(_ record: CardioRecord) throws -> CardioEntry {
        let entry = try find(CardioEntry.self, uuid: record.id) ?? create(CardioEntry.self, uuid: record.id)
        let workout = try record.workoutID.flatMap { try find(Workout.self, uuid: $0) }
        if !Self.isSame(entry.workout, workout) {
            entry.workout = workout
        }
        try entry.apply(record, session: self)
        return entry
    }

    // MARK: Children

    /// Makes the children of `parent` equal to `records`.
    ///
    /// A listed child is taken from the parent, or from wherever else it is in the store (it then
    /// moves to this parent), or is created. A child of the parent that is not listed is deleted by
    /// ``finish()`` unless another parent has taken it by then.
    /// - Parameters:
    ///   - records: The children the parent must have. A UUID listed twice is applied once.
    ///   - parent: The owning model, already in the context.
    ///   - current: The parent's children now.
    ///   - link: The child's to-one relationship to the parent.
    func sync<Parent: SessionApplicable, Child: SessionApplicable>(
        _ records: [Child.Record],
        of parent: Parent,
        current: [Child]?,
        link: ReferenceWritableKeyPath<Child, Parent?>
    ) throws {
        var local: [UUID: Child] = [:]
        for child in current ?? [] where !isGone(child) {
            if let known = local[child.uuid], known.updatedAt >= child.updatedAt {
                continue
            }
            local[child.uuid] = child
        }

        var listed: Set<UUID> = []
        for record in records where listed.insert(record.id).inserted {
            let child: Child
            if let own = local[record.id] {
                child = own
                adopt(own, isNew: false)
            } else if let moved = try find(Child.self, uuid: record.id) {
                child = moved
            } else {
                child = create(Child.self, uuid: record.id)
            }
            if !Self.isSame(child[keyPath: link], parent) {
                child[keyPath: link] = parent
            }
            try child.apply(record, session: self)
        }

        for child in current ?? [] where !listed.contains(child.uuid) && !isGone(child) {
            pendingRemovals.append { [unowned self] in
                if Self.isSame(child[keyPath: link], parent), !isGone(child) {
                    child[keyPath: link] = nil
                    deleteTree(child)
                }
            }
        }
    }

    // MARK: References

    /// The exercise a plan item or workout exercise should link to: the current link when it
    /// already matches `uuid`, otherwise the exercise found in the store (or `nil`).
    func exercise(for uuid: UUID, current: Exercise?) throws -> Exercise? {
        if let current, current.uuid == uuid, !isGone(current) {
            return current
        }
        return try find(Exercise.self, uuid: uuid)
    }

    /// The plan day a workout should link to; see ``exercise(for:current:)``.
    func planDay(for uuid: UUID?, current: PlanDay?) throws -> PlanDay? {
        guard let uuid else { return nil }
        if let current, current.uuid == uuid, !isGone(current) {
            return current
        }
        return try find(PlanDay.self, uuid: uuid)
    }

    /// Sets the missing links of every plan item, workout exercise and workout whose stored UUID
    /// names an exercise or plan day of the store.
    func relinkAll() throws {
        var exercises: [UUID: Exercise] = [:]
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) where !isGone(exercise) {
            if let known = exercises[exercise.uuid], known.updatedAt >= exercise.updatedAt { continue }
            exercises[exercise.uuid] = exercise
        }
        var planDays: [UUID: PlanDay] = [:]
        for planDay in try context.fetch(FetchDescriptor<PlanDay>()) where !isGone(planDay) {
            if let known = planDays[planDay.uuid], known.updatedAt >= planDay.updatedAt { continue }
            planDays[planDay.uuid] = planDay
        }
        for item in try context.fetch(FetchDescriptor<PlanItem>()) where !isGone(item) {
            let target = exercises[item.exerciseID]
            if !Self.isSame(item.exercise, target) { item.exercise = target }
        }
        for entry in try context.fetch(FetchDescriptor<WorkoutExercise>()) where !isGone(entry) {
            let target = exercises[entry.exerciseID]
            if !Self.isSame(entry.exercise, target) { entry.exercise = target }
        }
        for workout in try context.fetch(FetchDescriptor<Workout>()) where !isGone(workout) {
            let target = workout.planDayID.flatMap { planDays[$0] }
            if !Self.isSame(workout.planDay, target) { workout.planDay = target }
        }
    }

    /// Links the models that refer to `exercise` by UUID and have no link yet.
    private func relink(to exercise: Exercise) throws {
        let uuid = exercise.uuid
        let items = try context.fetch(FetchDescriptor<PlanItem>(predicate: #Predicate<PlanItem> { $0.exerciseID == uuid }))
        for item in items where !isGone(item) && item.exercise == nil {
            item.exercise = exercise
        }
        let entries = try context.fetch(
            FetchDescriptor<WorkoutExercise>(predicate: #Predicate<WorkoutExercise> { $0.exerciseID == uuid })
        )
        for entry in entries where !isGone(entry) && entry.exercise == nil {
            entry.exercise = exercise
        }
    }

    /// Links the workouts that refer to `planDay` by UUID and have no link yet.
    private func relink(to planDay: PlanDay) throws {
        let uuid: UUID? = planDay.uuid
        let workouts = try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate<Workout> { $0.planDayID == uuid }))
        for workout in workouts where !isGone(workout) && workout.planDay == nil {
            workout.planDay = planDay
        }
    }

    // MARK: Deleting

    /// Deletes a model and everything it owns. The cascade delete rules would remove the children
    /// when the context is saved; deleting them here as well makes the result visible at once.
    func deleteTree(_ model: any PersistentModel) {
        guard !isGone(model) else { return }
        deleted[ObjectIdentifier(model)] = model
        for child in Self.ownedChildren(of: model) {
            deleteTree(child)
        }
        context.delete(model)
    }

    /// Takes a child out of its parent and deletes it with everything it owns. Clearing the link
    /// first removes the child from the parent's list right away, not only after the next save.
    func removeFromOwner(_ model: any PersistentModel) {
        switch model {
        case let day as PlanDay: day.plan = nil
        case let item as PlanItem: item.planDay = nil
        case let entry as WorkoutExercise: entry.workout = nil
        case let set as WorkoutSet: set.workoutExercise = nil
        case let cardio as CardioEntry: cardio.workout = nil
        case let item as NutritionItem: item.day = nil
        default: break
        }
        deleteTree(model)
    }

    private static func ownedChildren(of model: any PersistentModel) -> [any PersistentModel] {
        switch model {
        case let plan as Plan:
            return plan.days ?? []
        case let day as PlanDay:
            return day.items ?? []
        case let workout as Workout:
            let exercises: [any PersistentModel] = workout.exercises ?? []
            let cardio: [any PersistentModel] = workout.cardio ?? []
            return exercises + cardio
        case let entry as WorkoutExercise:
            return entry.sets ?? []
        case let day as DailyNutrition:
            return day.items ?? []
        default:
            return []
        }
    }

    // MARK: Finishing

    /// Runs the postponed deletions and sets the postponed links. Call it once, after the last
    /// record was applied and before saving.
    func finish() throws {
        let removals = pendingRemovals
        pendingRemovals = []
        for removal in removals {
            removal()
        }
        let exercises = createdExercises
        let planDays = createdPlanDays
        createdExercises = []
        createdPlanDays = []
        if isPreloaded {
            if !exercises.isEmpty || !planDays.isEmpty {
                try relinkAll()
            }
            return
        }
        for exercise in exercises where !isGone(exercise) {
            try relink(to: exercise)
        }
        for planDay in planDays where !isGone(planDay) {
            try relink(to: planDay)
        }
    }

    // MARK: Helpers

    /// `true` when both are the same stored model, or both are `nil`.
    static func isSame(_ lhs: (any PersistentModel)?, _ rhs: (any PersistentModel)?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case let (lhs?, rhs?): lhs === rhs || lhs.persistentModelID == rhs.persistentModelID
        default: false
        }
    }

    /// Applies one record to one model in a session of its own: the body of every public
    /// `apply(_:context:)`.
    static func apply<Model: SessionApplicable>(
        _ record: Model.Record,
        to model: Model,
        in context: ModelContext
    ) throws {
        let session = UpsertSession(context: context)
        let isNew = model.modelContext == nil
        if isNew {
            context.insert(model)
        }
        if model.uuid != record.id {
            model.uuid = record.id
        }
        session.adopt(model, isNew: isNew)
        try model.apply(record, session: session)
        try session.finish()
    }
}

extension UpsertSession {
    /// Finds the child of a record or creates it, puts it under `parent` and applies the record.
    ///
    /// When the child is new to the parent (added, or moved from another parent), the `updatedAt`
    /// of the new and of the old parent move forward to the record's: a restore decides from the
    /// parent's `updatedAt` which children it keeps.
    func upsertChild<Parent: SessionApplicable, Child: SessionApplicable>(
        _ record: Child.Record,
        of parent: Parent,
        link: ReferenceWritableKeyPath<Child, Parent?>
    ) throws -> Child {
        let child = try find(Child.self, uuid: record.id) ?? create(Child.self, uuid: record.id)
        let previous = child[keyPath: link]
        if !Self.isSame(previous, parent) {
            child[keyPath: link] = parent
            previous?.touchIfOlder(than: record.updatedAt)
            parent.touchIfOlder(than: record.updatedAt)
        }
        try child.apply(record, session: self)
        return child
    }
}
