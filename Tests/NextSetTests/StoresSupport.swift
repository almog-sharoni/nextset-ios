import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// Fixed UUIDs in sequence, for the `idGenerator` parameters of the stores and of LiftCore. Two
/// sources that start at the same number hand out the same UUIDs, so a store call can be compared
/// with the LiftCore call it stands for.
final class IDSource {
    private var number: Int

    init(startingAt number: Int = 50_000) {
        self.number = number
    }

    func next() -> UUID {
        defer { number += 1 }
        return Sample.id(number)
    }
}

/// One in-memory store with the seed library and the example plan, and every store on it.
@MainActor
struct StoreWorld {
    let store: TestStore
    let workouts: WorkoutStore
    let plans: PlanStore
    let exercises: ExerciseStore
    let body: BodyStore
    let undo = UndoService()

    /// - Parameter seeded: `false` for an empty store without library and plan.
    init(seeded: Bool = true) throws {
        try self.init(store: try TestStore(), seeded: seeded)
    }

    init(store: TestStore, seeded: Bool) throws {
        self.store = store
        if seeded {
            try SeedStore(context: store.context).install(examplePlan: true)
        }
        workouts = WorkoutStore(context: store.context)
        plans = PlanStore(context: store.context)
        exercises = ExerciseStore(context: store.context)
        body = BodyStore(context: store.context)
    }

    /// The exercise library as stored.
    func library() throws -> [ExerciseRecord] {
        try store.records.exerciseRecords()
    }

    /// A day of the example plan as stored.
    func day(_ id: UUID) throws -> PlanDayRecord {
        try #require(try plans.planDay(id: id))
    }

    /// The first day of the example plan, "Upper A".
    func upperA() throws -> PlanDayRecord {
        try day(SeedData.PlanID.upperA)
    }

    /// Starts a plan day, logs every working set with the given values (a prefilled value wins
    /// over `weight` and `reps`), ticks each and finishes the workout.
    /// - Returns: The finished workout as stored.
    @discardableResult
    func logSession(
        planDay: UUID = SeedData.PlanID.upperA,
        at start: Date,
        ids: IDSource,
        weight: Double = 40,
        reps: Int? = nil,
        rir: Double? = 2
    ) throws -> WorkoutRecord {
        var workout = try workouts.start(planDay: planDay, now: start, idGenerator: ids.next)
        var clock = start
        for entry in workout.orderedExercises {
            for set in entry.orderedSets {
                clock = clock.addingTimeInterval(120)
                try workouts.updateSet(set.id, in: workout.id, now: clock) { edited in
                    edited.weightKg = edited.weightKg ?? weight
                    edited.reps = reps ?? edited.reps ?? 8
                    edited.rir = rir
                }
                workout = try workouts.markSetDone(set.id, in: workout.id, now: clock).workout
            }
        }
        return try workouts.finish(workout.id, now: clock.addingTimeInterval(60)).workout
    }

    /// The number of stored rows of the classes a workout is made of.
    func workoutRowCounts() throws -> [String: Int] {
        try store.savedCounts().filter { ["Workout", "WorkoutExercise", "WorkoutSet", "CardioEntry"].contains($0.key) }
    }
}

/// One week in seconds.
let week: Double = 7 * 86_400

extension WorkoutRecord {
    /// The record in the order a store returns it: exercises and sets by `order`, cardio by date.
    /// LiftCore's editing functions renumber `order` and leave the arrays as they are.
    var inStoredOrder: WorkoutRecord {
        var copy = self
        copy.exercises = orderedExercises.map { entry in
            var ordered = entry
            ordered.sets = entry.orderedSets
            return ordered
        }
        copy.cardio = cardio.sorted { lhs, rhs in
            lhs.date != rhs.date ? lhs.date < rhs.date : lhs.id.uuidString < rhs.id.uuidString
        }
        return copy
    }
}

/// Lets work that was queued on the main actor run (a notification that arrived on another thread).
@MainActor
func waitOnMainActor(until condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
}
