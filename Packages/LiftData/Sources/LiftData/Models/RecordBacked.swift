import Foundation
import LiftCore
import SwiftData

/// A SwiftData model that mirrors one LiftCore record, field for field.
///
/// All thirteen models of the store conform: ``Exercise``, ``Plan``, ``PlanDay``, ``PlanItem``,
/// ``Workout``, ``WorkoutExercise``, ``WorkoutSet``, ``CardioEntry``, ``BodyMeasurement``,
/// ``DailyNutrition``, ``NutritionItem``, ``SavedFood`` and ``Goal``.
///
/// The record is the unit of logic, backup and transfer; the model is how it is stored. ``record``
/// reads the model (children included) into a value, ``apply(_:context:)`` writes a value back.
///
/// The models are not `Sendable`: use them on the actor that owns their `ModelContext`.
public protocol RecordBacked: PersistentModel {
    /// The LiftCore record this model stores.
    associatedtype Record: LiftRecord

    /// The stable identity shared with the record (`Record.id`). SwiftData's own `id` is the
    /// persistent identifier and is not stable across devices.
    var uuid: UUID { get set }

    /// When the record was last changed. The newer of two versions of a record wins a merge.
    var updatedAt: Date { get set }

    /// The model as a LiftCore record, children included and sorted by their order field.
    var record: Record { get }

    /// Creates a blank model with a new random ``uuid``. It holds no data until a record is applied;
    /// use ``insert(_:into:)`` or ``RecordStore`` rather than calling this directly.
    init()

    /// Makes the model equal to `record`: every field is written as given (`updatedAt` included,
    /// it is never set to "now"), children are inserted or updated by UUID, and children that the
    /// record does not list are deleted. Fields that already have the right value are not written,
    /// so an unchanged model stays clean.
    ///
    /// The model is inserted into `context` if it is not in a context yet. Nothing is saved.
    /// - Parameters:
    ///   - record: The value to store.
    ///   - context: The context that owns (or will own) the model and its children.
    /// - Throws: The SwiftData error of a failed lookup.
    func apply(_ record: Record, context: ModelContext) throws

    /// A predicate that matches the models with the given ``uuid``.
    ///
    /// Each model builds its own predicate on its stored `uuid`: SwiftData cannot translate a
    /// predicate written against a protocol requirement.
    static func predicate(uuid: UUID) -> Predicate<Self>
}

extension RecordBacked {
    /// Marks the model as changed at `now` by setting ``updatedAt``.
    ///
    /// Call it after changing a field of the model directly. Adding, removing or moving a child
    /// must also touch the **parent**: a restore decides from the parent's `updatedAt` which
    /// children it keeps (`MergePlan`). ``RecordStore`` does both for its own operations.
    /// - Parameter now: The time of the change.
    public func touch(at now: Date = Date()) {
        updatedAt = now
    }

    /// Creates a model for `record`, inserts it into `context` and applies the record to it.
    ///
    /// This does not look for an existing model with the same UUID; use ``RecordStore`` to upsert.
    /// - Returns: The inserted model. Nothing is saved.
    @discardableResult
    public static func insert(_ record: Record, into context: ModelContext) throws -> Self {
        let model = Self()
        try model.apply(record, context: context)
        return model
    }

    /// Moves ``updatedAt`` forward to `date` when it is older. Used for the parent of a child that
    /// was added, removed or moved.
    func touchIfOlder(than date: Date) {
        if updatedAt < date {
            updatedAt = date
        }
    }
}

extension PersistentModel {
    /// Writes `value` only when it differs from the stored one, so that applying an unchanged
    /// record does not mark the model as changed (no needless save, no needless sync).
    func setIfChanged<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<Self, Value>, to value: Value) {
        if self[keyPath: keyPath] != value {
            self[keyPath: keyPath] = value
        }
    }
}

/// What the mapping code needs from every model beyond the public ``RecordBacked``.
protocol SessionApplicable: RecordBacked {
    /// ``RecordBacked/apply(_:context:)`` inside a running upsert session.
    func apply(_ record: Record, session: UpsertSession) throws

    /// The parent that owns this model through a cascade relationship; `nil` for a top-level model.
    var owner: (any RecordBacked)? { get }
}

extension SessionApplicable {
    var owner: (any RecordBacked)? { nil }
}

/// Sorts children by a key; equal keys are ordered by UUID text, so that the result never depends
/// on the (arbitrary) order of a SwiftData relationship. Deleted children are left out.
func sortedChildren<Model: RecordBacked, Key: Comparable>(_ models: [Model]?, by key: (Model) -> Key) -> [Model] {
    var keyed: [(key: Key, id: String, model: Model)] = []
    for model in models ?? [] where !model.isDeleted {
        keyed.append((key: key(model), id: model.uuid.uuidString, model: model))
    }
    keyed.sort { lhs, rhs in
        if lhs.key != rhs.key {
            return lhs.key < rhs.key
        }
        return lhs.id < rhs.id
    }
    return keyed.map { $0.model }
}
