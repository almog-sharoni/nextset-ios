import Foundation

/// A page on top of the list of exercises, the one sheet of the workout screen (`WorkoutModel.listPath`). Open one with
/// `WorkoutModel.openPage(_:)`.
enum WorkoutPage: Hashable, Sendable {
    /// Another exercise instead of this one (`WorkoutExerciseRecord.id`).
    case swap(entryID: UUID)
    /// All exercises of the library, to swap this one for.
    case swapAll(entryID: UUID)
    case addExercise
    /// Note and seat of an exercise; `nil`: only the note of the workout.
    case note(entryID: UUID?)
    /// The exercise step by step (`ExerciseRecord.id`).
    case howTo(exerciseID: UUID)
    /// "Change a set" of a set that is done.
    case changeSet(setID: UUID)
    /// The kind of a set that is still to do.
    case setKind(setID: UUID)
    /// A walk or run; `nil`: a new one.
    case cardio(cardioID: UUID?)
    /// "End workout" with open sets.
    case end
}
