import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// Start → log → finish through ``WorkoutStore``, compared step by step with what LiftCore decides.
@MainActor
@Suite("Stores: workout flow")
struct StoresWorkoutFlowTests {
    let start = Sample.time(0)

    @Test("Starting a plan day stores exactly the workout LiftCore builds")
    func startMatchesLiftCore() throws {
        let world = try StoreWorld()
        let day = try world.upperA()
        let expected = WorkoutBuilder.start(
            planDay: day,
            exercises: try world.library(),
            history: [],
            now: start,
            idGenerator: IDSource().next
        )

        let started = try world.workouts.start(planDay: day.id, now: start, idGenerator: IDSource().next)

        #expect(started == expected)
        #expect(started.status == .open)
        #expect(started.exercises.count == day.items.count)
        #expect(try world.workouts.openWorkout() == expected)
        #expect(try world.workouts.resume() == expected)
        #expect(try world.workouts.workout(id: expected.id) == expected)
        #expect(try world.store.saved.workoutRecords(status: .open) == [expected])
        #expect(try world.workouts.history().isEmpty)
    }

    @Test("A second workout cannot be started while one is open")
    func oneOpenWorkout() throws {
        let world = try StoreWorld()
        let first = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start, idGenerator: IDSource().next)

        #expect(throws: StoreError.openWorkoutExists(first.id)) {
            try world.workouts.start(planDay: SeedData.PlanID.lowerA, now: start.addingTimeInterval(60))
        }
        #expect(throws: StoreError.openWorkoutExists(first.id)) {
            try world.workouts.startEmpty(name: "Extra", colorHex: "#D0021B", now: start.addingTimeInterval(60))
        }
        #expect(try world.store.savedCounts()["Workout"] == 1)
    }

    @Test("Starting a plan day that does not exist is a typed error and stores nothing")
    func startUnknownDay() throws {
        let world = try StoreWorld()

        #expect(throws: StoreError.notFound(.planDay, Sample.id(999))) {
            try world.workouts.start(planDay: Sample.id(999), now: start)
        }
        #expect(try world.store.savedCounts()["Workout"] == 0)
    }

    @Test("Every logging edit equals the LiftCore edit and is saved at once")
    func loggingMatchesLiftCore() throws {
        let world = try StoreWorld()
        var model = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start, idGenerator: IDSource().next)
        let id = model.id
        let entry = try #require(model.orderedExercises.first)
        let sets = entry.orderedSets
        let first = try #require(sets.first)

        var stored = try world.workouts.setWeight(42.5, forSet: first.id, in: id, now: Sample.time(10))
        model = WorkoutEditor.updateSet(first.id, in: model, now: Sample.time(10)) { $0.weightKg = 42.5 }
        #expect(stored == model)

        stored = try world.workouts.setReps(9, forSet: first.id, in: id, now: Sample.time(11))
        model = WorkoutEditor.updateSet(first.id, in: model, now: Sample.time(11)) { $0.reps = 9 }
        #expect(stored == model)

        stored = try world.workouts.setRIR(1.5, forSet: first.id, in: id, now: Sample.time(12))
        model = WorkoutEditor.updateSet(first.id, in: model, now: Sample.time(12)) { $0.rir = 1.5 }
        #expect(stored == model)

        stored = try world.workouts.setType(.failure, forSet: first.id, in: id, now: Sample.time(13))
        model = WorkoutEditor.updateSet(first.id, in: model, now: Sample.time(13)) { $0.type = .failure }
        #expect(stored == model)

        stored = try world.workouts.setType(.working, forSet: first.id, in: id, now: Sample.time(14))
        model = WorkoutEditor.updateSet(first.id, in: model, now: Sample.time(14)) { $0.type = .working }
        #expect(stored == model)

        let set = try #require(stored.orderedExercises.first?.orderedSets.first)
        #expect(set.weightKg == 42.5)
        #expect(set.reps == 9)
        #expect(set.rir == 1.5)
        #expect(set.updatedAt == Sample.time(14))
        #expect(try world.store.saved.record(Workout.self, uuid: id) == model)
    }

    @Test("Marking a set done returns LiftCore's rest-timer decision; undone takes it back")
    func markDoneReturnsRestDecision() throws {
        let world = try StoreWorld()
        var model = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start, idGenerator: IDSource().next)
        let entry = try #require(model.orderedExercises.first)
        let first = try #require(entry.orderedSets.first)
        model = try world.workouts.updateSet(first.id, in: model.id, now: Sample.time(20)) { set in
            set.weightKg = 40
            set.reps = 8
        }

        let expected = WorkoutEditor.markSetDone(first.id, in: model, now: Sample.time(30))
        let completion = try world.workouts.markSetDone(first.id, in: model.id, now: Sample.time(30))

        #expect(completion == expected)
        #expect(completion.restDecision == .start(seconds: entry.restSeconds))
        #expect(completion.workout.orderedExercises.first?.orderedSets.first?.completedAt == Sample.time(30))
        #expect(try world.store.saved.record(Workout.self, uuid: model.id) == expected.workout)

        // Ticking a set that is already done changes nothing and starts no second timer.
        let again = try world.workouts.markSetDone(first.id, in: model.id, now: Sample.time(40))
        #expect(again.restDecision == .noRest)
        #expect(again.workout == expected.workout)

        let undone = try world.workouts.markSetUndone(first.id, in: model.id, now: Sample.time(50))
        #expect(undone == WorkoutEditor.markSetUndone(first.id, in: expected.workout, now: Sample.time(50)))
        #expect(undone.orderedExercises.first?.orderedSets.first?.isDone == false)
    }

    @Test("Finishing drops the sets that were not done, as LiftCore decides, and files the workout")
    func finishDropsUndoneSets() throws {
        let world = try StoreWorld()
        var model = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start, idGenerator: IDSource().next)
        let id = model.id
        let entry = try #require(model.orderedExercises.first)
        let sets = entry.orderedSets
        try #require(sets.count >= 3)
        // Two sets done, the third typed in but not ticked; every other exercise untouched.
        for (index, set) in sets.prefix(3).enumerated() {
            model = try world.workouts.updateSet(set.id, in: id, now: Sample.time(100 + Double(index))) { edited in
                edited.weightKg = 40
                edited.reps = 8 - index
                edited.rir = index == 0 ? 2 : nil
            }
        }
        model = try world.workouts.markSetDone(sets[0].id, in: id, now: Sample.time(200)).workout
        model = try world.workouts.markSetDone(sets[1].id, in: id, now: Sample.time(400)).workout
        let exercises = try world.library()

        let summary = try world.workouts.finishSummary(of: id, now: Sample.time(3_600))
        #expect(summary == WorkoutFinisher.summary(of: model, exercises: exercises, history: [], now: Sample.time(3_600)))
        // Asking for the summary finishes nothing.
        #expect(try world.workouts.openWorkout() == model)

        let expected = WorkoutFinisher.finish(model, now: Sample.time(3_600))
        let result = try world.workouts.finish(id, now: Sample.time(3_600))

        #expect(result == expected)
        #expect(result.droppedSetCount > 0)
        #expect(result.workout.status == .done)
        #expect(result.workout.endedAt == Sample.time(3_600))
        #expect(result.workout.exercises.count == 1)
        #expect(result.workout.exercises.first?.sets.map(\.id) == [sets[0].id, sets[1].id])
        #expect(try world.workouts.openWorkout() == nil)
        #expect(try world.workouts.history() == [expected.workout])
        #expect(try world.store.saved.workoutRecords(status: .done) == [expected.workout])
        #expect(try world.workoutRowCounts() == ["Workout": 1, "WorkoutExercise": 1, "WorkoutSet": 2, "CardioEntry": 0])
    }

    @Test("Finishing a workout that is not there, or logging into one, is a typed error")
    func missingWorkout() throws {
        let world = try StoreWorld()

        #expect(throws: StoreError.notFound(.workout, Sample.id(1))) {
            try world.workouts.finish(Sample.id(1), now: start)
        }
        #expect(throws: StoreError.notFound(.workout, Sample.id(1))) {
            try world.workouts.setReps(5, forSet: Sample.id(2), in: Sample.id(1), now: start)
        }
        #expect(throws: StoreError.notFound(.workout, Sample.id(1))) {
            try world.workouts.finishSummary(of: Sample.id(1), now: start)
        }
    }

    @Test("One tap marks a prefilled set done with last time's values")
    func oneTapDone() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let last = try world.logSession(at: start, ids: ids, weight: 40, reps: 8, rir: 2)
        let next = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start.addingTimeInterval(week), idGenerator: ids.next)
        let entry = try #require(next.orderedExercises.first)
        let prefilled = try #require(entry.orderedSets.first)
        // The app filled the set in from last week; the lifter types nothing.
        let weight = try #require(prefilled.weightKg)
        let reps = try #require(prefilled.reps)
        #expect(last.orderedExercises.first?.orderedSets.first?.weightKg == 40)
        #expect(!prefilled.isDone)

        let tapTime = start.addingTimeInterval(week + 90)
        let completion = try world.workouts.markSetDone(prefilled.id, in: next.id, now: tapTime)

        let done = try #require(completion.workout.orderedExercises.first?.orderedSets.first)
        #expect(done.isDone)
        #expect(done.completedAt == tapTime)
        #expect(done.weightKg == weight)
        #expect(done.reps == reps)
        #expect(completion.restDecision == .start(seconds: entry.restSeconds))
        #expect(try world.store.saved.record(Workout.self, uuid: next.id) == completion.workout)
    }

    @Test("The second session is built from the first: suggestions and prefill equal LiftCore's")
    func secondSessionUsesHistory() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let last = try world.logSession(at: start, ids: ids)
        let day = try world.upperA()
        let expected = WorkoutBuilder.start(
            planDay: day,
            exercises: try world.library(),
            history: [last],
            now: start.addingTimeInterval(week),
            idGenerator: IDSource(startingAt: 70_000).next
        )

        let next = try world.workouts.start(
            planDay: day.id,
            now: start.addingTimeInterval(week),
            idGenerator: IDSource(startingAt: 70_000).next
        )

        #expect(next == expected)
        #expect(next.exercises.allSatisfy { $0.suggestion != nil })
    }

    @Test("An empty workout and a repeated workout equal LiftCore's")
    func startEmptyAndRepeat() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let past = try world.logSession(at: start, ids: ids)
        let library = try world.library()

        let expectedRepeat = WorkoutBuilder.repeatWorkout(
            past: past,
            exercises: library,
            history: [past],
            now: start.addingTimeInterval(week),
            idGenerator: IDSource(startingAt: 70_000).next
        )
        let repeated = try world.workouts.repeatWorkout(
            past: past.id,
            now: start.addingTimeInterval(week),
            idGenerator: IDSource(startingAt: 70_000).next
        )
        #expect(repeated == expectedRepeat)
        #expect(repeated.status == .open)
        try world.workouts.discard(repeated.id, now: start.addingTimeInterval(week + 1))
        #expect(throws: StoreError.notFound(.workout, Sample.id(5))) {
            try world.workouts.repeatWorkout(past: Sample.id(5), now: start.addingTimeInterval(week + 1))
        }

        let expectedEmpty = WorkoutBuilder.startEmpty(
            name: "Hotel gym",
            colorHex: "#4A90E2",
            now: start.addingTimeInterval(week + 2),
            notFeelingWell: true,
            idGenerator: IDSource(startingAt: 80_000).next
        )
        let empty = try world.workouts.startEmpty(
            name: "Hotel gym",
            colorHex: "#4A90E2",
            notFeelingWell: true,
            now: start.addingTimeInterval(week + 2),
            idGenerator: IDSource(startingAt: 80_000).next
        )
        #expect(empty == expectedEmpty)
        #expect(empty.exercises.isEmpty)
        #expect(try world.workouts.openWorkout() == expectedEmpty)
    }

    @Test("Crash recovery: a new container on the same file finds the open workout with every set")
    func crashRecovery() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("stores-crash-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("NextSet.store", isDirectory: false)

        var expected: WorkoutRecord
        do {
            let running = try StoreWorld(store: TestStore(container: try ModelContainerFactory.make(storeURL: url)), seeded: true)
            expected = try running.workouts.start(planDay: SeedData.PlanID.upperA, now: start, idGenerator: IDSource().next)
            let id = expected.id
            let entries = expected.orderedExercises
            try #require(entries.count >= 2)
            // One set logged and done, one typed in but not ticked, a set added, an exercise's note.
            let done = entries[0].orderedSets[0]
            let typed = entries[0].orderedSets[1]
            try running.workouts.updateSet(done.id, in: id, now: Sample.time(60)) { set in
                set.weightKg = 60
                set.reps = 7
                set.rir = 1
            }
            try running.workouts.markSetDone(done.id, in: id, now: Sample.time(70))
            try running.workouts.setWeight(62.5, forSet: typed.id, in: id, now: Sample.time(80))
            try running.workouts.addSet(toExercise: entries[1].id, in: id, now: Sample.time(90), idGenerator: IDSource(startingAt: 90_000).next)
            expected = try running.workouts.setNotes("Left shoulder felt tight", forExercise: entries[1].id, in: id, now: Sample.time(95))
            // The app is killed here: nothing else is written, nothing is closed in order.
        }

        let relaunched = try StoreWorld(store: TestStore(container: try ModelContainerFactory.make(storeURL: url)), seeded: false)
        let found = try #require(try relaunched.workouts.openWorkout())

        #expect(found == expected)
        #expect(found.exercises.flatMap(\.sets).count == expected.exercises.flatMap(\.sets).count)
        let first = try #require(found.orderedExercises.first?.orderedSets.first)
        #expect(first.weightKg == 60)
        #expect(first.reps == 7)
        #expect(first.rir == 1)
        #expect(first.completedAt == Sample.time(70))
        #expect(found.orderedExercises.first?.orderedSets[1].weightKg == 62.5)
        #expect(found.orderedExercises[1].notes == "Left shoulder felt tight")
        #expect(found.orderedExercises[1].sets.contains { $0.id == Sample.id(90_000) })

        // The workout goes on where it stopped.
        let completion = try relaunched.workouts.markSetDone(
            found.orderedExercises[0].orderedSets[1].id,
            in: found.id,
            now: Sample.time(500)
        )
        #expect(completion.workout.orderedExercises[0].orderedSets[1].isDone)
    }

    @Test("With several open workouts the one started last is the open workout")
    func severalOpenWorkouts() throws {
        let world = try StoreWorld()
        var older = Sample.bareWorkout
        older.startedAt = Sample.time(100)
        var newer = Sample.bareWorkout
        newer.id = Sample.id(202)
        newer.startedAt = Sample.time(200)
        try world.store.records.upsert(older, save: false)
        try world.store.records.upsert(newer, save: true)

        #expect(try world.workouts.openWorkout()?.id == newer.id)
    }

    @Test("The machine setting of a workout is remembered on the exercise when the workout is finished")
    func machineSettingRemembered() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        var workout = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start, idGenerator: ids.next)
        let entry = try #require(workout.orderedExercises.first)
        let untouched = try #require(workout.orderedExercises.last)
        let set = try #require(entry.orderedSets.first)
        let before = try #require(try world.exercises.exercise(id: entry.exerciseID))
        #expect(before.machineSetting == nil)

        workout = try world.workouts.setMachine("Seat 4, pin 3", forExercise: entry.id, in: workout.id, now: Sample.time(10))
        #expect(workout.orderedExercises.first?.machine == "Seat 4, pin 3")
        // Not yet on the exercise: only a finished workout is remembered.
        #expect(try world.exercises.exercise(id: entry.exerciseID) == before)

        try world.workouts.updateSet(set.id, in: workout.id, now: Sample.time(20)) { edited in
            edited.weightKg = 50
            edited.reps = 10
        }
        try world.workouts.markSetDone(set.id, in: workout.id, now: Sample.time(30))
        let exercisesBefore = world.workouts.changes.exercises
        let result = try world.workouts.finish(workout.id, now: Sample.time(600))

        #expect(result.machineSettings == [entry.exerciseID: "Seat 4, pin 3"])
        let after = try #require(try world.store.saved.record(Exercise.self, uuid: entry.exerciseID))
        #expect(after.machineSetting == "Seat 4, pin 3")
        #expect(after.updatedAt == Sample.time(600))
        var expected = before
        expected.machineSetting = "Seat 4, pin 3"
        expected.updatedAt = Sample.time(600)
        #expect(after == expected)
        #expect(world.workouts.changes.exercises == exercisesBefore + 1)
        // An exercise whose sets were not done keeps what it had.
        #expect(try world.exercises.exercise(id: untouched.exerciseID)?.updatedAt == SeedData.seedUpdatedAt)

        // Next time the workout starts with the remembered setting.
        let next = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start.addingTimeInterval(week), idGenerator: ids.next)
        #expect(next.orderedExercises.first?.machine == "Seat 4, pin 3")
    }
}
