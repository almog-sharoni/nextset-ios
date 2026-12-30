import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// ``ExerciseStore``: library queries, custom exercises, duplicates, archive instead of delete.
@MainActor
@Suite("Stores: exercises")
struct StoresExerciseTests {
    let now = Sample.time(1_000)

    /// Creates a custom exercise with unremarkable values.
    private func create(
        _ name: String,
        in world: StoreWorld,
        id: Int,
        muscleGroup: MuscleGroup = .quads,
        equipment: Equipment = .machine,
        machineSetting: String? = nil
    ) throws -> ExerciseRecord {
        try world.exercises.create(
            name: name,
            muscleGroup: muscleGroup,
            equipment: equipment,
            loadType: .total,
            repMin: 8,
            repMax: 12,
            stepKg: 2.5,
            restSeconds: 120,
            machineSetting: machineSetting,
            now: now,
            id: Sample.id(id)
        )
    }

    // MARK: Queries

    @Test("The library is sorted by name and can be narrowed by muscle group and equipment")
    func filters() throws {
        let world = try StoreWorld()
        let seed = SeedData.exerciseLibrary()

        let all = try world.exercises.exercises()
        #expect(all.count == seed.count)
        #expect(Set(all) == Set(seed))
        #expect(all.map { $0.name.lowercased() } == all.map { $0.name.lowercased() }.sorted())

        let group = try #require(seed.first?.muscleGroup)
        let byGroup = try world.exercises.exercises(muscleGroup: group)
        #expect(!byGroup.isEmpty)
        #expect(Set(byGroup) == Set(seed.filter { $0.muscleGroup == group }))

        let equipment = try #require(seed.first?.equipment)
        let byEquipment = try world.exercises.exercises(equipment: equipment)
        #expect(Set(byEquipment) == Set(seed.filter { $0.equipment == equipment }))

        let both = try world.exercises.exercises(muscleGroup: group, equipment: equipment)
        #expect(Set(both) == Set(seed.filter { $0.muscleGroup == group && $0.equipment == equipment }))

        #expect(try world.exercises.exercisesByID() == Dictionary(uniqueKeysWithValues: seed.map { ($0.id, $0) }))
        #expect(try world.exercises.exercise(id: seed[0].id) == seed[0])
        #expect(try world.exercises.exercise(id: Sample.id(1)) == nil)
    }

    @Test("Search ignores letter case, accents and word order, and matches parts of words")
    func search() throws {
        let world = try StoreWorld(seeded: false)
        let press = try create("Incline Dumbbell Press", in: world, id: 1, muscleGroup: .chest, equipment: .dumbbell)
        let curl = try create("Café Curl", in: world, id: 2, muscleGroup: .biceps, equipment: .cable)
        let legPress = try create("Leg Press", in: world, id: 3)

        #expect(try world.exercises.exercises(search: "press") == [press, legPress])
        #expect(try world.exercises.exercises(search: "PRESS incl") == [press])
        #expect(try world.exercises.exercises(search: "  dumb   press ") == [press])
        #expect(try world.exercises.exercises(search: "cafe") == [curl])
        #expect(try world.exercises.exercises(search: "press", muscleGroup: .quads) == [legPress])
        #expect(try world.exercises.exercises(search: "squat").isEmpty)
        #expect(try world.exercises.exercises(search: "   ") == [curl, press, legPress])
    }

    @Test("Archived exercises are left out unless asked for")
    func archivedFilter() throws {
        let world = try StoreWorld(seeded: false)
        let kept = try create("Leg Press", in: world, id: 1)
        let old = try create("Leg Extension", in: world, id: 2)

        let archived = try world.exercises.setArchived(true, exercise: old.id, now: now.addingTimeInterval(1))
        #expect(archived.isArchived)
        #expect(archived.updatedAt == now.addingTimeInterval(1))

        #expect(try world.exercises.exercises() == [kept])
        #expect(try world.exercises.exercises(archived: .archived) == [archived])
        #expect(try world.exercises.exercises(archived: .all) == [archived, kept])
        #expect(try world.exercises.exercises(search: "leg", archived: .archived) == [archived])
        // An archived exercise can still be looked up: history and plans show its name.
        #expect(try world.exercises.exercise(id: old.id) == archived)

        let back = try world.exercises.setArchived(false, exercise: old.id, now: now.addingTimeInterval(2))
        #expect(!back.isArchived)
        #expect(try world.exercises.exercises() == [back, kept])
        // Nothing to change, nothing written.
        #expect(try world.exercises.setArchived(false, exercise: old.id, now: now.addingTimeInterval(9)) == back)
        #expect(throws: StoreError.notFound(.exercise, Sample.id(9))) {
            try world.exercises.setArchived(true, exercise: Sample.id(9), now: now)
        }
    }

    // MARK: Creating and editing

    @Test("A custom exercise is stored as entered")
    func createCustom() throws {
        let world = try StoreWorld()
        let before = world.exercises.changes.exercises

        let created = try world.exercises.create(
            name: "  Pendulum Squat ",
            muscleGroup: .quads,
            equipment: .machine,
            loadType: .platesOnly,
            repMin: 12,
            repMax: 8,
            stepKg: 5,
            restSeconds: 150,
            isFloorExercise: false,
            neverSuggest: false,
            machineSetting: " Seat 3 ",
            formNotes: "",
            videoURL: nil,
            now: now,
            id: Sample.id(1)
        )

        #expect(created == ExerciseRecord(
            id: Sample.id(1),
            name: "Pendulum Squat",
            muscleGroup: .quads,
            equipment: .machine,
            loadType: .platesOnly,
            repMin: 8,
            repMax: 12,
            stepKg: 5,
            restSeconds: 150,
            isFloorExercise: false,
            isArchived: false,
            isCustom: true,
            neverSuggest: false,
            machineSetting: "Seat 3",
            formNotes: nil,
            videoURL: nil,
            updatedAt: now
        ))
        #expect(try world.store.saved.record(Exercise.self, uuid: created.id) == created)
        #expect(try world.exercises.exercises(search: "pendulum") == [created])
        #expect(world.exercises.changes.exercises == before + 1)
    }

    @Test("The figure of an own exercise is stored, changed and taken away; any id is kept")
    func movementID() throws {
        let world = try StoreWorld(seeded: false)
        let created = try world.exercises.create(
            name: "Sample Press", muscleGroup: .chest, equipment: .machine, loadType: .total,
            repMin: 8, repMax: 12, stepKg: 5, restSeconds: 90, movementID: " chest-press-machine ", now: now, id: Sample.id(1)
        )
        #expect(created.movementID == "chest-press-machine")
        #expect(try world.store.saved.record(Exercise.self, uuid: created.id) == created)

        let unknown = try world.exercises.update(created.id, now: now.addingTimeInterval(1)) { $0.movementID = "from-a-later-version" }
        #expect(unknown.movementID == "from-a-later-version")
        let none = try world.exercises.update(created.id, now: now.addingTimeInterval(2)) { $0.movementID = "  " }
        #expect(none.movementID == nil)
        #expect(try world.store.saved.record(Exercise.self, uuid: created.id) == none)
    }

    @Test("Values that cannot be stored are typed errors, and nothing is written")
    func createValidation() throws {
        let world = try StoreWorld(seeded: false)
        func make(name: String = "X", repMin: Int = 8, repMax: Int = 12, stepKg: Double = 2.5, rest: Int = 90) throws {
            try world.exercises.create(
                name: name, muscleGroup: .chest, equipment: .cable, loadType: .total,
                repMin: repMin, repMax: repMax, stepKg: stepKg, restSeconds: rest, now: now, id: Sample.id(1)
            )
        }

        #expect(throws: StoreError.invalidValue(field: "name")) { try make(name: "   ") }
        #expect(throws: StoreError.invalidValue(field: "repMin")) { try make(repMin: 0) }
        #expect(throws: StoreError.invalidValue(field: "repMax")) { try make(repMax: 0) }
        #expect(throws: StoreError.invalidValue(field: "stepKg")) { try make(stepKg: 0) }
        #expect(throws: StoreError.invalidValue(field: "stepKg")) { try make(stepKg: .nan) }
        #expect(throws: StoreError.invalidValue(field: "restSeconds")) { try make(rest: -1) }
        #expect(try world.store.savedCounts()["Exercise"] == 0)
    }

    @Test("A name the spec forbids suggesting is never suggested, whatever is passed")
    func neverSuggestedNames() throws {
        let world = try StoreWorld(seeded: false)
        let name = "Romanian Deadlift"
        try #require(SeedData.isNeverSuggested(name: name))

        let created = try world.exercises.create(
            name: name, muscleGroup: .hamstrings, equipment: .barbell, loadType: .total,
            repMin: 6, repMax: 10, stepKg: 2.5, restSeconds: 180, neverSuggest: false, now: now, id: Sample.id(1)
        )

        #expect(created.neverSuggest)
    }

    @Test("The duplicate guard stops the same machine twice and lets machines that differ stay separate")
    func duplicateGuard() throws {
        let world = try StoreWorld(seeded: false)
        let first = try create("Leg Press", in: world, id: 1, machineSetting: "Blue machine")

        // The same name, equipment and machine: a duplicate, however it is typed.
        #expect(throws: StoreError.duplicateExercise(existingID: first.id)) {
            try create("  leg   PRESS ", in: world, id: 2, machineSetting: "blue machine ")
        }
        #expect(try world.exercises.duplicate(ofName: "LEG PRESS", equipment: .machine, machineSetting: "Blue  machine") == first)

        // Another machine, another equipment, another name: separate exercises.
        let otherMachine = try create("Leg Press", in: world, id: 3, machineSetting: "Red machine")
        let noMachine = try create("Leg Press", in: world, id: 4, machineSetting: nil)
        let otherEquipment = try create("Leg Press", in: world, id: 5, equipment: .smithMachine)
        let otherName = try create("45° Leg Press", in: world, id: 6, machineSetting: "Blue machine")
        #expect(Set(try world.exercises.exercises().map(\.id)) == [first.id, otherMachine.id, noMachine.id, otherEquipment.id, otherName.id])
        #expect(try world.exercises.exercises(search: "leg press").count == 5)

        #expect(throws: StoreError.duplicateExercise(existingID: noMachine.id)) {
            try create("Leg Press", in: world, id: 7, machineSetting: "  ")
        }
        #expect(try world.exercises.duplicate(ofName: "Leg Press", equipment: .cable) == nil)
        #expect(try world.exercises.duplicate(ofName: "Leg Press", equipment: .machine, machineSetting: "Red machine", excluding: otherMachine.id) == nil)

        // An archived exercise still holds its name.
        try world.exercises.setArchived(true, exercise: first.id, now: now.addingTimeInterval(1))
        #expect(throws: StoreError.duplicateExercise(existingID: first.id)) {
            try create("Leg Press", in: world, id: 8, machineSetting: "Blue machine")
        }
        #expect(try world.store.savedCounts()["Exercise"] == 5)
    }

    @Test("Editing an exercise keeps its identity and guards against duplicates")
    func update() throws {
        let world = try StoreWorld(seeded: false)
        let press = try create("Leg Press", in: world, id: 1)
        let curl = try create("Leg Curl", in: world, id: 2, muscleGroup: .hamstrings)

        let edited = try world.exercises.update(press.id, now: now.addingTimeInterval(1)) { exercise in
            exercise.name = "Leg Press (wide)"
            exercise.repMin = 10
            exercise.repMax = 15
            exercise.stepKg = 5
            exercise.restSeconds = 150
            exercise.formNotes = "Feet high"
            exercise.videoURL = "https://example.com/leg-press"
            exercise.isFloorExercise = true
            // Not editable here:
            exercise.id = Sample.id(99)
            exercise.isCustom = false
            exercise.isArchived = true
        }

        var expected = press
        expected.name = "Leg Press (wide)"
        expected.repMin = 10
        expected.repMax = 15
        expected.stepKg = 5
        expected.restSeconds = 150
        expected.formNotes = "Feet high"
        expected.videoURL = "https://example.com/leg-press"
        expected.isFloorExercise = true
        expected.updatedAt = now.addingTimeInterval(1)
        #expect(edited == expected)
        #expect(try world.store.saved.record(Exercise.self, uuid: press.id) == expected)
        #expect(try world.store.savedCounts()["Exercise"] == 2)

        // Keeping its own name is no duplicate; taking another exercise's is.
        #expect(try world.exercises.update(press.id, now: now.addingTimeInterval(2)) { $0.name = "Leg Press (wide)" } == expected)
        #expect(throws: StoreError.duplicateExercise(existingID: curl.id)) {
            try world.exercises.update(press.id, now: now.addingTimeInterval(3)) { $0.name = "leg curl" }
        }
        #expect(throws: StoreError.invalidValue(field: "name")) {
            try world.exercises.update(press.id, now: now.addingTimeInterval(3)) { $0.name = "" }
        }
        #expect(throws: StoreError.notFound(.exercise, Sample.id(9))) {
            try world.exercises.update(Sample.id(9), now: now) { $0.name = "X" }
        }
        #expect(try world.exercises.exercise(id: press.id) == expected)
    }

    @Test("Editing an exercise does not change a logged workout")
    func editLeavesHistoryAlone() throws {
        let world = try StoreWorld()
        let past = try world.logSession(at: Sample.time(0), ids: IDSource())
        let entry = try #require(past.orderedExercises.first)

        try world.exercises.update(entry.exerciseID, now: Sample.time(week)) { exercise in
            exercise.repMin = 3
            exercise.repMax = 5
            exercise.restSeconds = 400
            exercise.stepKg = 10
        }
        world.workouts.changes.invalidateAll()

        #expect(try world.workouts.history() == [past])
        let next = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: Sample.time(week + 60), idGenerator: IDSource(startingAt: 70_000).next)
        #expect(next.orderedExercises.first?.repMin == 3)
        #expect(next.orderedExercises.first?.restSeconds == 400)
    }

    // MARK: Archive or delete

    @Test("An exercise with history is archived, never deleted; plans and history keep it")
    func removeWithHistoryArchives() throws {
        let world = try StoreWorld()
        let past = try world.logSession(at: Sample.time(0), ids: IDSource())
        let exerciseID = try #require(past.orderedExercises.first?.exerciseID)
        let exercise = try #require(try world.exercises.exercise(id: exerciseID))
        let usage = try world.exercises.usage(of: exerciseID)
        #expect(usage.hasHistory)
        #expect(usage.planDayIDs.contains(SeedData.PlanID.upperA))
        let day = try world.upperA()

        let removal = try world.exercises.remove(exerciseID, now: now)

        #expect(removal == .archived)
        var expected = exercise
        expected.isArchived = true
        expected.updatedAt = now
        #expect(try world.exercises.exercise(id: exerciseID) == expected)
        #expect(try world.store.saved.record(Exercise.self, uuid: exerciseID) == expected)
        #expect(!(try world.exercises.exercises().contains { $0.id == exerciseID }))
        #expect(try world.exercises.exercises(archived: .archived) == [expected])
        // The plan still lists it and the history is untouched.
        #expect(try world.upperA() == day)
        #expect(try world.workouts.history() == [past])
        #expect(try world.store.savedCounts()["Exercise"] == SeedData.exerciseLibrary().count)

        // Removing it again leaves it archived.
        #expect(try world.exercises.remove(exerciseID, now: now.addingTimeInterval(5)) == .archived)
        #expect(try world.exercises.exercise(id: exerciseID) == expected)
    }

    @Test("An exercise in an open workout counts as history too")
    func openWorkoutCountsAsHistory() throws {
        let world = try StoreWorld()
        let open = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: Sample.time(0), idGenerator: IDSource().next)
        let exerciseID = try #require(open.orderedExercises.first?.exerciseID)

        #expect(try world.exercises.usage(of: exerciseID).hasHistory)
        #expect(try world.exercises.remove(exerciseID, now: now) == .archived)
        #expect(try world.workouts.openWorkout() == open)
    }

    @Test("An exercise without history is deleted, with the plan items that list it")
    func removeWithoutHistoryDeletes() throws {
        let world = try StoreWorld()
        let day = try world.upperA()
        let item = try #require(day.orderedItems.first)
        let usage = try world.exercises.usage(of: item.exerciseID)
        #expect(!usage.hasHistory)
        #expect(usage.planDayIDs.contains(day.id))
        let itemCount = try #require(try world.store.savedCounts()["PlanItem"])
        let listed = SeedData.examplePlan().days.flatMap(\.items).filter { $0.exerciseID == item.exerciseID }.count
        let plansBefore = world.exercises.changes.plans

        let removal = try world.exercises.remove(item.exerciseID, now: now)

        #expect(removal == .deleted)
        #expect(try world.exercises.exercise(id: item.exerciseID) == nil)
        #expect(try world.store.saved.record(Exercise.self, uuid: item.exerciseID) == nil)
        #expect(try world.store.savedCounts()["Exercise"] == SeedData.exerciseLibrary().count - 1)
        #expect(try world.store.savedCounts()["PlanItem"] == itemCount - listed)
        #expect(try world.upperA().orderedItems.map(\.id) == Array(day.orderedItems.map(\.id).dropFirst()))
        #expect(world.exercises.changes.plans > plansBefore)
        // The day starts without it.
        let workout = try world.workouts.start(planDay: day.id, now: now.addingTimeInterval(60), idGenerator: IDSource().next)
        #expect(!workout.exercises.contains { $0.exerciseID == item.exerciseID })

        #expect(throws: StoreError.notFound(.exercise, item.exerciseID)) {
            try world.exercises.remove(item.exerciseID, now: now)
        }
    }

    @Test("A custom exercise that was never used is deleted without a trace")
    func removeUnusedCustom() throws {
        let world = try StoreWorld()
        let custom = try create("Pendulum Squat", in: world, id: 1)
        #expect(try world.exercises.usage(of: custom.id) == ExerciseUsage(hasHistory: false, planDayIDs: []))

        #expect(try world.exercises.remove(custom.id, now: now.addingTimeInterval(1)) == .deleted)

        #expect(try world.exercises.exercise(id: custom.id) == nil)
        #expect(try world.plans.activePlan() == SeedData.examplePlan())
        // The name is free again.
        #expect(try create("Pendulum Squat", in: world, id: 2).name == "Pendulum Squat")
    }
}
