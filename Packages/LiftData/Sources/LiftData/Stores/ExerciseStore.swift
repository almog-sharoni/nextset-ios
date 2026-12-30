import Foundation
import LiftCore
import SwiftData

/// Which exercises a library query returns with regard to archiving.
public enum ArchiveFilter: String, CaseIterable, Hashable, Sendable {
    /// Only exercises that are not archived: the library as the user sees it.
    case active
    /// Only archived exercises.
    case archived
    /// Both.
    case all
}

/// Where an exercise is used: what the library screen needs to word a delete.
public struct ExerciseUsage: Hashable, Sendable {
    /// `true` when at least one workout, open or finished, contains the exercise. Such an exercise
    /// is archived instead of deleted.
    public var hasHistory: Bool
    /// The plan days that list the exercise, in no particular order, each once.
    public var planDayIDs: [UUID]

    /// Creates a usage value. Normally produced by ``ExerciseStore/usage(of:)``.
    public init(hasHistory: Bool, planDayIDs: [UUID]) {
        self.hasHistory = hasHistory
        self.planDayIDs = planDayIDs
    }
}

/// The exercise library: queries, custom exercises, editing, archiving and deleting.
///
/// Every call saves at once. `now` is the time of the change, for `updatedAt`.
///
/// - **Archive instead of delete.** An exercise that occurs in a workout is never deleted: its
///   history would lose its name and load type. ``remove(_:now:undo:)`` archives it. An exercise
///   without history is deleted, together with the plan items that list it.
/// - **Duplicates.** Two exercises may not have the same name, the same equipment **and** the same
///   machine setting (``duplicate(ofName:equipment:machineSetting:excluding:)``). Machines that
///   differ stay separate: a second "Leg Press" with another equipment or another machine setting
///   is a different exercise, and so is one with another name ("45° Leg Press").
@MainActor
public struct ExerciseStore {
    /// The context the store reads and writes.
    public let context: ModelContext

    let core: StoreCore

    /// Creates a store on a context, normally the container's `mainContext`.
    public init(context: ModelContext) {
        self.context = context
        core = StoreCore(context: context)
    }

    /// The change counters of the container: observe ``StoreChanges/exercises``.
    public var changes: StoreChanges { core.changes }

    // MARK: Reading

    /// The exercises that match every given condition, sorted by name (letter case ignored).
    /// - Parameters:
    ///   - search: Text typed into the search field. Every word of it must occur in the name;
    ///     letter case, accents and extra white space are ignored. Empty text matches everything.
    ///   - muscleGroup: Only exercises of this muscle group; `nil` for all.
    ///   - equipment: Only exercises with this equipment; `nil` for all.
    ///   - archived: Whether archived exercises are wanted. The default leaves them out.
    public func exercises(
        search: String = "",
        muscleGroup: MuscleGroup? = nil,
        equipment: Equipment? = nil,
        archived: ArchiveFilter = .active
    ) throws(StoreError) -> [ExerciseRecord] {
        try core.run {
            let words = Self.folded(search).split(separator: " ").map(String.init)
            return try core.library()
                .filter { exercise in
                    switch archived {
                    case .active: if exercise.isArchived { return false }
                    case .archived: if !exercise.isArchived { return false }
                    case .all: break
                    }
                    if let muscleGroup, exercise.muscleGroup != muscleGroup { return false }
                    if let equipment, exercise.equipment != equipment { return false }
                    guard !words.isEmpty else { return true }
                    let name = Self.folded(exercise.name)
                    return words.allSatisfy { name.contains($0) }
                }
                .sorted(by: Self.isOrderedBefore)
        }
    }

    /// The exercise with the given UUID, archived or not; `nil` when there is none.
    public func exercise(id: UUID) throws(StoreError) -> ExerciseRecord? {
        try core.run {
            try core.records.record(Exercise.self, uuid: id)
        }
    }

    /// Every exercise by UUID, archived ones included: for showing the names of a workout's or a
    /// plan's exercises.
    public func exercisesByID() throws(StoreError) -> [UUID: ExerciseRecord] {
        try core.run {
            Dictionary(try core.library().map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        }
    }

    /// Where an exercise is used: in workouts (history) and in plan days.
    public func usage(of exerciseID: UUID) throws(StoreError) -> ExerciseUsage {
        try core.run {
            ExerciseUsage(
                hasHistory: try hasHistory(exerciseID),
                planDayIDs: try planItems(naming: exerciseID).map { $0.dayID }.uniqued()
            )
        }
    }

    /// The exercise that a new or renamed exercise would duplicate: one with the same name (letter
    /// case and extra white space ignored), the same equipment and the same machine setting (blank
    /// and none are the same). Archived exercises count.
    /// - Parameters:
    ///   - name: The name to check.
    ///   - equipment: The equipment of the new exercise.
    ///   - machineSetting: The machine name or seat setting of the new exercise.
    ///   - excludedID: The exercise being edited, which may keep its own name.
    /// - Returns: The exercise in the way; `nil` when the name is free.
    public func duplicate(
        ofName name: String,
        equipment: Equipment,
        machineSetting: String? = nil,
        excluding excludedID: UUID? = nil
    ) throws(StoreError) -> ExerciseRecord? {
        try core.run {
            let wanted = SeedData.normalizedName(name)
            let machine = Self.blankToNil(machineSetting).map(SeedData.normalizedName)
            return try core.library()
                .filter { exercise in
                    exercise.id != excludedID
                        && exercise.equipment == equipment
                        && SeedData.normalizedName(exercise.name) == wanted
                        && Self.blankToNil(exercise.machineSetting).map(SeedData.normalizedName) == machine
                }
                .sorted(by: Self.isOrderedBefore)
                .first
        }
    }

    // MARK: Writing

    /// Creates a custom exercise.
    /// - Parameters:
    ///   - name: The name, as the user typed it (trimmed).
    ///   - muscleGroup: The muscle group.
    ///   - equipment: The equipment.
    ///   - loadType: How the weight is counted.
    ///   - repMin: Bottom of the rep range, at least 1.
    ///   - repMax: Top of the rep range, at least 1.
    ///   - stepKg: The weight step in kg, greater than 0.
    ///   - restSeconds: The rest time after a set, 0 or more.
    ///   - isFloorExercise: `true` when it is done lying on the floor.
    ///   - neverSuggest: `true` to keep it out of the swap suggestions. A name the spec forbids
    ///     (``SeedData/isNeverSuggested(name:)``) sets it whatever is passed.
    ///   - machineSetting: The machine name or seat setting; blank is stored as none.
    ///   - formNotes: Short form notes; blank is stored as none.
    ///   - videoURL: A link to a form video; blank is stored as none.
    ///   - movementID: The id of the figure the user picked; blank is stored as none.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new exercise; random by default.
    /// - Returns: The exercise as stored (``ExerciseRecord/isCustom`` is `true`).
    /// - Throws: ``StoreError/invalidValue(field:)`` for a blank name or a number outside its
    ///   range, ``StoreError/duplicateExercise(existingID:)`` when such an exercise exists.
    @discardableResult
    public func create(
        name: String,
        muscleGroup: MuscleGroup,
        equipment: Equipment,
        loadType: LoadType,
        repMin: Int,
        repMax: Int,
        stepKg: Double,
        restSeconds: Int,
        isFloorExercise: Bool = false,
        neverSuggest: Bool = false,
        machineSetting: String? = nil,
        formNotes: String? = nil,
        videoURL: String? = nil,
        movementID: String? = nil,
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> ExerciseRecord {
        try core.run {
            let record = try validated(
                ExerciseRecord(
                    id: id,
                    name: name,
                    muscleGroup: muscleGroup,
                    equipment: equipment,
                    loadType: loadType,
                    repMin: repMin,
                    repMax: repMax,
                    stepKg: stepKg,
                    restSeconds: restSeconds,
                    isFloorExercise: isFloorExercise,
                    isArchived: false,
                    isCustom: true,
                    neverSuggest: neverSuggest,
                    machineSetting: machineSetting,
                    formNotes: formNotes,
                    videoURL: videoURL,
                    movementID: movementID,
                    updatedAt: now
                )
            )
            return try write(record)
        }
    }

    /// Changes an exercise, seeded or custom: name, muscle group, equipment, load type, rep range,
    /// weight step, rest time, the floor and never-suggest flags, machine setting, form notes,
    /// video link, figure (`movementID`). Changes to `id`, `isCustom`, `isArchived` and `updatedAt` are discarded.
    ///
    /// Workouts already logged keep the values they were logged with; the next workout uses the
    /// new ones.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the exercise.
    /// - Returns: The exercise as stored.
    /// - Throws: ``StoreError/notFound(_:_:)``, ``StoreError/invalidValue(field:)``,
    ///   ``StoreError/duplicateExercise(existingID:)``.
    @discardableResult
    public func update(
        _ exerciseID: UUID,
        now: Date = Date(),
        _ change: (inout ExerciseRecord) -> Void
    ) throws(StoreError) -> ExerciseRecord {
        try core.run {
            let old = try core.exercise(exerciseID)
            var new = old
            change(&new)
            new.id = old.id
            new.isCustom = old.isCustom
            new.isArchived = old.isArchived
            new.updatedAt = old.updatedAt
            new = try validated(new)
            guard new != old else { return old }
            new.updatedAt = now
            return try write(new)
        }
    }

    /// Archives an exercise or brings it back into the library. An archived exercise is hidden
    /// from the library and the swap list; plans and history keep it.
    @discardableResult
    public func setArchived(
        _ isArchived: Bool,
        exercise exerciseID: UUID,
        now: Date = Date()
    ) throws(StoreError) -> ExerciseRecord {
        try core.run {
            var record = try core.exercise(exerciseID)
            guard record.isArchived != isArchived else { return record }
            record.isArchived = isArchived
            record.updatedAt = now
            return try write(record)
        }
    }

    /// Removes an exercise from the library.
    ///
    /// - With history (a workout contains it): it is **archived**, never deleted. Plans keep it.
    /// - Without history: it is **deleted**, and so are the plan items that list it (a plan item
    ///   without its exercise could not be shown or started).
    ///
    /// Both can be undone: the exercise comes back as it was, with the same UUID, and the plan
    /// items return to their places.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    /// - Returns: `.archived` or `.deleted`.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the exercise does not exist.
    @discardableResult
    public func remove(
        _ exerciseID: UUID,
        now: Date = Date(),
        undo: UndoService? = nil
    ) throws(StoreError) -> ExerciseRemoval {
        try core.run {
            let old = try core.exercise(exerciseID)
            if try hasHistory(exerciseID) {
                guard !old.isArchived else { return .archived }
                _ = try setArchived(true, exercise: exerciseID, now: now)
                undo?.register(kind: .archivedExercise, snapshots: [.exercise(old)], now: now) { undoTime in
                    _ = try setArchived(false, exercise: exerciseID, now: undoTime)
                }
                return .archived
            }
            let items = try planItems(naming: exerciseID)
            let plans = PlanStore(context: context)
            for entry in items {
                _ = try plans.deleteItem(entry.item.id, now: now)
            }
            try core.records.removeExercise(uuid: exerciseID, now: now, save: false)
            try core.save()
            core.changes.exercisesChanged()
            undo?.register(
                kind: .exercise,
                snapshots: [.exercise(old)] + items.map { .planItem($0.item, planDayID: $0.dayID) },
                now: now
            ) { undoTime in
                _ = try restore(old)
                for entry in items {
                    _ = try plans.restoreItem(entry.item, toDay: entry.dayID, now: undoTime)
                }
            }
            return .deleted
        }
    }

    /// Puts a deleted exercise back exactly as it was, with the same UUID (undo).
    /// - Parameter exercise: The record as it was before the delete.
    /// - Returns: The exercise as stored.
    @discardableResult
    public func restore(_ exercise: ExerciseRecord) throws(StoreError) -> ExerciseRecord {
        try core.run {
            try write(exercise)
        }
    }

    // MARK: Private

    private func write(_ record: ExerciseRecord) throws -> ExerciseRecord {
        let model = try core.records.upsert(record, save: false)
        try core.save()
        core.changes.exercisesChanged()
        return model.record
    }

    /// `true` when a workout exercise, in an open or a finished workout, names the exercise.
    private func hasHistory(_ exerciseID: UUID) throws -> Bool {
        let uses = try context.fetchCount(
            FetchDescriptor<WorkoutExercise>(predicate: #Predicate<WorkoutExercise> { $0.exerciseID == exerciseID })
        )
        return uses > 0
    }

    /// The plan items that name an exercise, with the day each is in, in plan order.
    private func planItems(naming exerciseID: UUID) throws -> [(item: PlanItemRecord, dayID: UUID)] {
        var result: [(item: PlanItemRecord, dayID: UUID)] = []
        for plan in try core.records.planRecords() {
            for day in plan.days {
                for item in day.items where item.exerciseID == exerciseID {
                    result.append((item, day.id))
                }
            }
        }
        return result
    }

    /// The record with its texts trimmed, or an error when it cannot be stored.
    private func validated(_ record: ExerciseRecord) throws -> ExerciseRecord {
        var cleaned = record
        cleaned.name = record.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.name.isEmpty else { throw StoreError.invalidValue(field: "name") }
        guard record.repMin >= 1 else { throw StoreError.invalidValue(field: "repMin") }
        guard record.repMax >= 1 else { throw StoreError.invalidValue(field: "repMax") }
        guard record.stepKg.isFinite, record.stepKg > 0 else { throw StoreError.invalidValue(field: "stepKg") }
        guard record.restSeconds >= 0 else { throw StoreError.invalidValue(field: "restSeconds") }
        if record.repMin > record.repMax {
            cleaned.repMin = record.repMax
            cleaned.repMax = record.repMin
        }
        cleaned.machineSetting = Self.blankToNil(record.machineSetting)
        cleaned.formNotes = Self.blankToNil(record.formNotes)
        cleaned.videoURL = Self.blankToNil(record.videoURL)
        cleaned.movementID = Self.blankToNil(record.movementID)
        cleaned.neverSuggest = record.neverSuggest || SeedData.isNeverSuggested(name: cleaned.name)
        if let existing = try duplicate(
            ofName: cleaned.name,
            equipment: cleaned.equipment,
            machineSetting: cleaned.machineSetting,
            excluding: cleaned.id
        ) {
            throw StoreError.duplicateExercise(existingID: existing.id)
        }
        return cleaned
    }

    private static func blankToNil(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Lower case, without accents, white space collapsed: the form names are searched in.
    private static func folded(_ text: String) -> String {
        SeedData.normalizedName(text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil))
    }

    /// By name without regard to letter case, then by the name as written, then by UUID, so that
    /// the order never depends on the order of the input.
    private static func isOrderedBefore(_ lhs: ExerciseRecord, _ rhs: ExerciseRecord) -> Bool {
        let lhsKey = folded(lhs.name)
        let rhsKey = folded(rhs.name)
        if lhsKey != rhsKey { return lhsKey < rhsKey }
        if lhs.name != rhs.name { return lhs.name < rhs.name }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

private extension Array where Element == UUID {
    /// The array without repeated values, keeping the first of each.
    func uniqued() -> [UUID] {
        var seen: Set<UUID> = []
        return filter { seen.insert($0).inserted }
    }
}
