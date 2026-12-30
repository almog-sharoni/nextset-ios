import Foundation
import SwiftData

/// One training session, open or finished: the stored form of `WorkoutRecord`. It owns its
/// exercises and the cardio done during the workout.
///
/// ``name`` and ``colorHex`` are copies taken from the plan day when the workout started, so
/// history survives later plan edits.
@Model
public final class Workout {
    #Index<Workout>([\.uuid], [\.startedAt])

    /// Stable identity (`WorkoutRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed. Adding, removing or moving an exercise or a cardio entry
    /// changes it too.
    public var updatedAt: Date = Date.distantPast
    /// The ``PlanDay/uuid`` the workout was started from; `nil` for a workout outside the plan.
    /// It is kept when the plan day is deleted, so "the same workout" can still be compared.
    public var planDayID: UUID?
    /// The workout's name (copied from the plan day).
    public var name: String = ""
    /// The workout's colour as a hex string (copied from the plan day); `""` for none.
    public var colorHex: String = ""
    /// When the workout was started.
    public var startedAt: Date = Date.distantPast
    /// When the workout was finished; `nil` while it is open.
    public var endedAt: Date?
    /// Raw value of ``status``.
    public var statusRaw: String = "open"
    /// Free notes about the workout.
    public var notes: String = ""
    /// `true` when the "not feeling well" switch was on for this workout.
    public var notFeelingWell: Bool = false
    /// `true` when the workout fell in a planned lighter week.
    public var isDeload: Bool = false
    /// Average heart rate in beats per minute, if known.
    public var averageHeartRate: Double?

    /// The open question and the undo steps of the logging screen (`WorkoutLog`) as JSON; `nil` for none. State of this
    /// iPhone: not part of `WorkoutRecord`, not in a backup, and removed when the workout is finished.
    public var logData: Data?

    /// The plan day the workout was started from, when it is in the store; `nil` otherwise. Kept
    /// in step with ``planDayID`` by the mapping code; set both through ``setPlanDay(_:)``.
    public var planDay: PlanDay?

    /// The exercises, in no particular order; use ``orderedExercises``. Deleting the workout
    /// deletes them.
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
    public var exercises: [WorkoutExercise]? = []

    /// Cardio done as part of the workout, in no particular order; use ``orderedCardio``.
    /// Deleting the workout deletes it.
    @Relationship(deleteRule: .cascade, inverse: \CardioEntry.workout)
    public var cardio: [CardioEntry]? = []

    /// Creates a blank workout with a new random ``uuid``.
    public init() {}
}

/// One exercise inside a workout: the stored form of `WorkoutExerciseRecord`. It owns its sets.
///
/// ``plannedSets``, ``repMin``, ``repMax``, ``restSeconds`` and ``stepKg`` are the effective values
/// captured when the workout started.
@Model
public final class WorkoutExercise {
    #Index<WorkoutExercise>([\.uuid], [\.exerciseID])

    /// Stable identity (`WorkoutExerciseRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed. Adding, removing or moving a set changes it too.
    public var updatedAt: Date = Date.distantPast
    /// The ``Exercise/uuid`` of the exercise done. It is kept when the exercise itself is not in
    /// the store, so that history is never lost.
    public var exerciseID: UUID = UUID()
    /// Position of the exercise within the workout.
    public var order: Int = 0
    /// Free notes about the exercise in this workout.
    public var notes: String = ""
    /// The machine name or seat setting used in this workout, if entered.
    public var machine: String?
    /// Number of working sets planned when the workout started.
    public var plannedSets: Int = 0
    /// Bottom of the rep range in effect when the workout started.
    public var repMin: Int = 0
    /// Top of the rep range in effect when the workout started.
    public var repMax: Int = 0
    /// Rest time in seconds in effect when the workout started.
    public var restSeconds: Int = 0
    /// Weight step in kg in effect when the workout started.
    public var stepKg: Double = 0
    /// Exercises of one workout that share the same number form a superset; `nil` otherwise.
    public var supersetGroup: Int?
    /// `true` when the exercise came from the plan day, `false` when added or swapped in.
    public var isFromPlan: Bool = true
    /// The suggestion shown when the workout started, as JSON; `nil` for none. Read and write it
    /// through ``suggestion``.
    public var suggestionData: Data?
    /// Whether the user took the suggestion; `nil` when there was none or it is not known.
    public var suggestionAccepted: Bool?

    /// The workout that owns this entry.
    public var workout: Workout?

    /// The exercise done, when it is in the store; `nil` otherwise. Kept in step with
    /// ``exerciseID`` by the mapping code; set both through ``setExercise(_:)``.
    public var exercise: Exercise?

    /// The sets, in no particular order; use ``orderedSets``. Deleting the entry deletes them.
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workoutExercise)
    public var sets: [WorkoutSet]? = []

    /// Creates a blank workout exercise with a new random ``uuid``.
    public init() {}
}

/// One set of a workout exercise: the stored form of `SetRecord`. Weight, reps and RIR are each
/// `nil` when not recorded; a blank value is never stored as `0`.
@Model
public final class WorkoutSet {
    #Index<WorkoutSet>([\.uuid])

    /// Stable identity (`SetRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// Position of the set within the exercise.
    public var order: Int = 0
    /// Raw value of ``type``.
    public var typeRaw: String = "working"
    /// The logged weight in kg; `nil` when blank.
    public var weightKg: Double?
    /// The logged repetitions; `nil` when blank.
    public var reps: Int?
    /// Reps in reserve, 0…4 in half steps; `nil` when not recorded.
    public var rir: Double?
    /// When the set was marked done; `nil` while it is not done.
    public var completedAt: Date?

    /// The workout exercise that owns this set.
    public var workoutExercise: WorkoutExercise?

    /// Creates a blank set with a new random ``uuid``.
    public init() {}
}
