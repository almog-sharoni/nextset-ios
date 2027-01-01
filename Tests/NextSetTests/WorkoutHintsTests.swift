import LiftCore
import Foundation
import LiftData
import Testing

@testable import NextSet

@Suite("Hints of the first workout")
struct WorkoutHintsTests {
    @Test("Tests of the app run without hints unless they ask for them")
    func suppressed() {
        #expect(WorkoutHints.isSuppressed(arguments: ["app", "-uiTesting"]))
        #expect(!WorkoutHints.isSuppressed(arguments: ["app", "-uiTesting", "-uiTestingHints"]))
        #expect(!WorkoutHints.isSuppressed(arguments: ["app"]))
    }

    @Test("The first set of all, the second set, the first set of a further exercise, each once")
    func order() {
        #expect(WorkoutHints.next(seen: [], doneInWorkout: 0, doneInExercise: 0) == 1)
        #expect(WorkoutHints.next(seen: [1], doneInWorkout: 0, doneInExercise: 0) == nil)
        #expect(WorkoutHints.next(seen: [1], doneInWorkout: 1, doneInExercise: 1) == 2)
        #expect(WorkoutHints.next(seen: [1, 2], doneInWorkout: 1, doneInExercise: 1) == nil)
        #expect(WorkoutHints.next(seen: [1, 2], doneInWorkout: 3, doneInExercise: 0) == 3)
        #expect(WorkoutHints.next(seen: [1, 2, 3], doneInWorkout: 3, doneInExercise: 0) == nil)
    }

    @Test("A distance to last time is said only from one weight and a held step up")
    func changeSinceLastTime() {
        let workout = UUID()
        var entry = WorkoutExerciseRecord(
            exerciseID: UUID(), order: 0, plannedSets: 3, repMin: 10, repMax: 12, restSeconds: 90, stepKg: 2.5, isFromPlan: true,
            sets: [SetRecord(order: 0, weightKg: 45, updatedAt: .now)], updatedAt: .now
        )
        entry.suggestion = Suggestion(kind: .increase, weightKg: 45, reason: .noHistory, basedOnWorkoutID: workout)
        func line(_ weights: [Double], of id: UUID) -> String? {
            let last = LastResult(
                workoutID: id, date: .now, isSamePlanDay: true,
                sets: weights.map { .init(weightKg: $0, reps: 10, rir: 2) }, topWeightKg: weights.max(), repsAtTopWeight: []
            )
            return WorkoutListWords.changeSinceLastTime(entry, last: last, loadType: .total, unit: .kg, language: .english)
        }
        #expect(line([42.5, 42.5], of: workout)?.contains("2.5") == true)
        #expect(line([40, 42.5], of: workout) == nil)
        #expect(line([42.5], of: UUID()) == nil)
        #expect(line([45], of: workout) == nil)
    }
}
