import BodyMapKit
import Foundation
import LiftCore
import LiftData

/// What the end of a workout says [26]: sets, minutes, weight, the comparison with last time, one record, the sets
/// without an answer and what comes next.
struct FinishedWorkout: Equatable, Sendable {
    var workout: WorkoutRecord
    var setCount: Int
    var minutes: Int
    var volumeKg: Double
    var comparison: WorkoutComparison
    /// The records beside the one that is shown.
    var otherRecordCount: Int
    var next: UpcomingWorkout?
    /// Full colour: the main muscles of what was done. Pale: muscles that only helped.
    var mainMuscles: Set<BodyMuscle>
    var helpingMuscles: Set<BodyMuscle>
    var exercises: [UUID: ExerciseRecord]

    /// Never fails: the workout is saved, and what cannot be read is left out.
    @MainActor
    static func make(
        _ workout: WorkoutRecord, services: AppServices, library: [UUID: ExerciseRecord], history: [WorkoutRecord]
    ) -> FinishedWorkout {
        let now = services.now()
        let summary = try? services.workouts.finishSummary(of: workout.id, now: now)
        var main: Set<BodyMuscle> = [], helping: Set<BodyMuscle> = []
        for entry in workout.exercises where entry.sets.contains(where: { $0.isDone && $0.type != .warmup }) {
            guard let exercise = library[entry.exerciseID] else { continue }
            let focus = ExerciseVisual(exercise).focus
            main.formUnion(focus.main)
            helping.formUnion(focus.helping)
        }
        let plan = (try? services.plans.activePlan()) ?? nil
        return FinishedWorkout(
            workout: workout,
            setCount: workout.countedDoneSetCount,
            minutes: WorkoutWords.minutes(of: summary?.duration ?? workout.duration ?? 0),
            volumeKg: summary?.volumeKg ?? 0,
            comparison: WorkoutComparison.of(workout: workout, history: history, exercises: Array(library.values)),
            otherRecordCount: max(0, (summary?.newRecords.count ?? 0) - 1),
            next: Schedule.nextWorkout(
                plan: plan, workouts: history, now: now, calendar: .current,
                firstWeekday: Schedule.normalizedFirstWeekday(services.settings.firstWeekday)
            ),
            mainMuscles: main,
            helpingMuscles: helping.subtracting(main),
            exercises: library.filter { id, _ in workout.exercises.contains { $0.exerciseID == id } }
        )
    }
}
