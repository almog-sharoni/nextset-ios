import Foundation
import LiftCore
import SwiftData

/// What can go wrong in ``WorkoutStore``, ``PlanStore``, ``ExerciseStore``, ``BodyStore`` and
/// ``UndoService``. Every throwing method of these types throws this type and nothing else
/// (`throws(StoreError)`), so a `catch` can switch over the cases.
public enum StoreError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The record the call names is not in the store (any more).
    /// - Parameters:
    ///   - kind: The kind of record that was looked for.
    ///   - id: The UUID that was looked for.
    case notFound(MergeEntity, UUID)

    /// A workout cannot be started because another one is still open. Only one workout is open at
    /// a time: resume it, finish it or discard it first.
    /// - Parameter id: The open workout.
    case openWorkoutExists(UUID)

    /// The call is only for an open workout (``WorkoutStore/discard(_:now:undo:)``), and this one
    /// is finished.
    /// - Parameter id: The workout.
    case workoutNotOpen(UUID)

    /// An exercise with the same name, the same equipment and the same machine setting exists
    /// already (see ``ExerciseStore/duplicate(ofName:equipment:machineSetting:excluding:)``).
    /// - Parameter existingID: The exercise that is in the way. It may be archived.
    case duplicateExercise(existingID: UUID)

    /// A value cannot be stored as given: an empty name, a weekday outside 1...7, a measurement
    /// that is not a positive number.
    /// - Parameter field: The name of the parameter or record field, for example `"name"`.
    case invalidValue(field: String)

    /// SwiftData failed to read or to save. The text describes the underlying error; it is for
    /// logs, not for the user.
    ///
    /// When a save fails, nothing of the change stays in memory: the stores go on with a new context that holds what the file
    /// holds (``StoreChanges/current(_:)``). The same call can simply be made again.
    case storage(String)

    public var description: String {
        switch self {
        case .notFound(let kind, let id):
            return "No \(kind.rawValue) with the UUID \(id.uuidString) is in the store."
        case .openWorkoutExists(let id):
            return "Workout \(id.uuidString) is still open."
        case .workoutNotOpen(let id):
            return "Workout \(id.uuidString) is not open."
        case .duplicateExercise(let existingID):
            return "Exercise \(existingID.uuidString) has the same name, equipment and machine setting."
        case .invalidValue(let field):
            return "The value of \"\(field)\" cannot be stored."
        case .storage(let message):
            return "The store failed: \(message)"
        }
    }
}

/// What the four feature stores share: the context, the record store on it, the change counters
/// of the container, error mapping and saving.
@MainActor
struct StoreCore {
    private let given: ModelContext
    let changes: StoreChanges
    /// The context the store was made with, or the one that took its place after a save that failed.
    var context: ModelContext { changes.current(given) }

    init(context: ModelContext) {
        given = context
        changes = StoreChanges.shared(for: context.container)
    }

    /// The record store on the same context.
    var records: RecordStore { RecordStore(context: context) }

    /// Runs `body` and turns every error into a ``StoreError``.
    func run<Result>(_ body: () throws -> Result) throws(StoreError) -> Result {
        do {
            return try body()
        } catch let error as StoreError {
            throw error
        } catch let error as RecordStoreError {
            switch error {
            case .parentNotFound(let kind, let uuid):
                throw StoreError.notFound(kind, uuid)
            }
        } catch {
            throw StoreError.storage(String(describing: error))
        }
    }

    /// Saves the context as a change of these stores: the counters are moved by the caller, so
    /// ``StoreChanges`` does not treat the save as one it knows nothing about.
    ///
    /// When it fails nothing of the change stays in memory (``SwiftData/ModelContext/saveOrForget()``).
    func save() throws {
        try changes.performOwnSave { try context.saveOrForget() }
    }

    /// The exercise library as records, archived exercises included, in no particular order.
    func library() throws -> [ExerciseRecord] {
        try records.records(Exercise.self)
    }

    /// The exercise with the given UUID.
    func exercise(_ id: UUID) throws -> ExerciseRecord {
        guard let record = try records.record(Exercise.self, uuid: id) else {
            throw StoreError.notFound(.exercise, id)
        }
        return record
    }
}

extension ModelContext {
    /// Saves. When that fails the stores go on with a new context (``StoreChanges/replace(_:)``).
    ///
    /// Every store saves each change at once, so what is lost in memory is this change and nothing else. Left there it would
    /// look saved: the same change made again would find no difference and write nothing. `rollback()` alone is not enough:
    /// after a save that failed it drops the change, but the models keep the new values.
    @MainActor
    func saveOrForget() throws {
        do {
            try save()
        } catch {
            forget()
            throw error
        }
    }

    /// Takes everything back that was not saved.
    @MainActor
    func forget() {
        rollback()
        autosaveEnabled = false
        StoreChanges.shared(for: container).replace(self)
    }
}

extension Array {
    /// The array after moving the elements at `offsets` so that they sit before the element that is
    /// at `destination` now: the rule of SwiftUI's `onMove`. Offsets outside the array are ignored.
    func moving(fromOffsets offsets: IndexSet, toOffset destination: Int) -> [Element] {
        let valid = offsets.filter { indices.contains($0) }
        guard !valid.isEmpty else { return self }
        let target = Swift.min(Swift.max(destination, 0), count)
        let moved = valid.map { self[$0] }
        let chosen = Set(valid)
        var before: [Element] = []
        var after: [Element] = []
        for (index, element) in enumerated() where !chosen.contains(index) {
            if index < target {
                before.append(element)
            } else {
                after.append(element)
            }
        }
        return before + moved + after
    }
}
