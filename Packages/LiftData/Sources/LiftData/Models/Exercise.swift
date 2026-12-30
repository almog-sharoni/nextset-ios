import Foundation
import SwiftData

/// An exercise of the library: the stored form of `ExerciseRecord`.
///
/// An exercise that has history is archived (``isArchived``), never deleted; see
/// ``RecordStore/removeExercise(uuid:now:save:)``.
@Model
public final class Exercise {
    #Index<Exercise>([\.uuid])

    /// Stable identity (`ExerciseRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// The name shown in the app, as entered (never localized).
    public var name: String = ""
    /// Raw value of ``muscleGroup``.
    public var muscleGroupRaw: String = "other"
    /// Raw value of ``equipment``.
    public var equipmentRaw: String = "other"
    /// Raw value of ``loadType``.
    public var loadTypeRaw: String = "total"
    /// Bottom of the default rep range.
    public var repMin: Int = 0
    /// Top of the default rep range.
    public var repMax: Int = 0
    /// The weight step in kg.
    public var stepKg: Double = 0
    /// The default rest time after a set, in seconds.
    public var restSeconds: Int = 0
    /// `true` when the exercise is done lying on the floor.
    public var isFloorExercise: Bool = false
    /// `true` when the exercise is hidden from the library but kept for its history.
    public var isArchived: Bool = false
    /// `true` when the user created the exercise.
    public var isCustom: Bool = false
    /// `true` when the exercise must never be offered as a swap suggestion.
    public var neverSuggest: Bool = false
    /// The remembered machine name or seat setting, if any.
    public var machineSetting: String?
    /// Short form notes, if any.
    public var formNotes: String?
    /// A link to a form video, stored as entered, if any.
    public var videoURL: String?
    /// The id of the figure the user picked for an own exercise, if any (`ExerciseRecord.movementID`).
    public var movementID: String?

    /// The plan items that use this exercise. Deleting the exercise clears their ``PlanItem/exercise``
    /// link; their ``PlanItem/exerciseID`` stays.
    @Relationship(deleteRule: .nullify, inverse: \PlanItem.exercise)
    public var planItems: [PlanItem]? = []

    /// The workout entries of this exercise (its history). Deleting the exercise clears their
    /// ``WorkoutExercise/exercise`` link; their ``WorkoutExercise/exerciseID`` stays.
    @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise)
    public var workoutExercises: [WorkoutExercise]? = []

    /// Creates a blank exercise with a new random ``uuid``. Fill it with
    /// ``RecordBacked/apply(_:context:)``, or use ``RecordStore/upsert(_:save:)-(ExerciseRecord,_)``.
    public init() {}
}
