import Foundation
import LiftCore

/// The words of the headline of Progress (docs/DESIGN.md 6.3). Pure functions of records.
struct ProgressVerdict: Equatable {
    enum Kind: Equatable {
        /// No workout yet.
        case none
        /// Fewer than ``enough`` workouts.
        case thin
        case stronger
        case someUp
        case steady
    }

    /// Workouts needed before the app says what goes up.
    static let enough = 4
    static let weeks = 8

    var kind: Kind
    var workouts: Int
    var up: Int
    var compared: Int

    /// - Parameter history: Finished workouts.
    static func make(history: [WorkoutRecord], exercises: [UUID: ExerciseRecord], now: Date) -> ProgressVerdict {
        let done = history.filter(\.isDone)
        let since = now.addingTimeInterval(-Double(weeks * 7) * 86_400)
        var up = 0
        var compared = 0
        for (id, exercise) in exercises {
            let series = History.series(of: id, loadType: exercise.loadType, in: done)
                .filter { $0.date >= since && !$0.isDeload }
            guard series.count >= 2, let first = series.first, let last = series.last else { continue }
            compared += 1
            if isUp(last, over: first, loadType: exercise.loadType) { up += 1 }
        }
        let kind: Kind = done.isEmpty ? .none
            : done.count < enough ? .thin
            : compared > 0 && up * 2 > compared ? .stronger
            : up > 0 ? .someUp : .steady
        return ProgressVerdict(kind: kind, workouts: done.count, up: up, compared: compared)
    }

    /// Heavier (for assistance less help), or the same weight and more reps in total.
    static func isUp(_ last: ExerciseSeriesPoint, over first: ExerciseSeriesPoint, loadType: LoadType) -> Bool {
        if let new = last.topWeightKg, let old = first.topWeightKg, abs(new - old) > 0.0005 {
            return loadType.lessWeightIsProgress ? new < old : new > old
        }
        guard let new = last.totalRepsAtTopWeight, let old = first.totalRepsAtTopWeight else { return false }
        return new > old
    }
}

/// The exercise that grew most in eight weeks.
struct ProgressGrowth: Equatable {
    var exercise: ExerciseRecord
    var fromKg: Double
    var toKg: Double
    var fromDate: Date

    static func best(history: [WorkoutRecord], exercises: [UUID: ExerciseRecord], now: Date) -> ProgressGrowth? {
        let done = history.filter(\.isDone)
        let since = now.addingTimeInterval(-Double(ProgressVerdict.weeks * 7) * 86_400)
        var best: (growth: ProgressGrowth, share: Double)?
        for exercise in exercises.values.sorted(by: { $0.name < $1.name }) {
            let series = History.series(of: exercise.id, loadType: exercise.loadType, in: done)
                .filter { $0.date >= since && !$0.isDeload && $0.topWeightKg != nil }
            guard series.count >= 2, let first = series.first, let last = series.last,
                  let from = first.topWeightKg, let to = last.topWeightKg, from > 0
            else { continue }
            let share = (exercise.loadType.lessWeightIsProgress ? from - to : to - from) / from
            guard share > 0.0005, share > (best?.share ?? 0) else { continue }
            best = (ProgressGrowth(exercise: exercise, fromKg: from, toKg: to, fromDate: first.date), share)
        }
        return best?.growth
    }
}

enum ProgressSets {
    /// Done normal, drop and failure sets of the last seven days by the main muscle of the exercise, and those in which
    /// the buttocks worked, as the main muscle or as a helper.
    static func lastWeek(
        history: [WorkoutRecord], exercises: [UUID: ExerciseRecord], now: Date
    ) -> (byGroup: [MuscleGroup: Int], buttocks: Int) {
        let since = now.addingTimeInterval(-7 * 86_400)
        var byGroup: [MuscleGroup: Int] = [:]
        var buttocks = 0
        for workout in history where workout.startedAt > since && workout.startedAt <= now {
            for entry in workout.exercises {
                guard let exercise = exercises[entry.exerciseID] else { continue }
                let count = entry.sets.count { $0.isDone && $0.type != .warmup }
                guard count > 0 else { continue }
                byGroup[exercise.muscleGroup, default: 0] += count
                let focus = ExerciseVisual(exercise).focus
                if focus.main.contains(.glutes) || focus.helping.contains(.glutes) { buttocks += count }
            }
        }
        return (byGroup, buttocks)
    }
}

/// What one exercise did in one workout, as the lists show it: "25, 27.5 kg" and "8, 10".
struct SessionLine: Equatable {
    var weights: String
    var reps: String

    static func make(_ session: ExerciseSession, unit: WeightUnit) -> SessionLine {
        let sets = session.sets.filter { $0.isDone && $0.type != .warmup }.sorted { $0.order < $1.order }
        let numbers = sets.map { set in
            set.weightKg.map { Formatting.weight(kilograms: $0, in: unit) } ?? Formatting.blank
        }
        let distinct = Set(numbers).count == 1 ? Array(numbers.prefix(1)) : numbers
        let weights = distinct.isEmpty || distinct == [Formatting.blank]
            ? Formatting.blank
            : unit.measure(distinct.joined(separator: ", "))
        let reps = sets.map { RepsText.value($0.reps) }.joined(separator: ", ")
        return SessionLine(weights: weights, reps: LTR.isolate(reps.isEmpty ? Formatting.blank : reps))
    }
}
