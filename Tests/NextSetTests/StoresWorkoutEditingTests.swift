import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// The edits of a workout beyond logging a set: exercises, suggestions, cardio, past workouts,
/// previews, the history cache.
@MainActor
@Suite("Stores: workout editing")
struct StoresWorkoutEditingTests {
    let start = Sample.time(0)

    /// A world with one finished session a week ago and an open workout of the same day.
    private func worldWithOpenWorkout(reps: Int = 8) throws -> (world: StoreWorld, past: WorkoutRecord, open: WorkoutRecord) {
        let world = try StoreWorld()
        let ids = IDSource()
        let past = try world.logSession(at: start, ids: ids, reps: reps)
        let open = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start.addingTimeInterval(week), idGenerator: ids.next)
        return (world, past, open)
    }

    /// A library exercise that is not in the workout.
    private func outsider(of workout: WorkoutRecord, in world: StoreWorld) throws -> ExerciseRecord {
        let used = Set(workout.exercises.map(\.exerciseID))
        return try #require(try world.exercises.exercises().first { !used.contains($0.id) })
    }

    @Test("Adding and removing a set equals LiftCore")
    func addAndRemoveSet() throws {
        let (world, _, open) = try worldWithOpenWorkout()
        let entry = try #require(open.orderedExercises.first)
        let now = start.addingTimeInterval(week + 60)

        let added = try world.workouts.addSet(toExercise: entry.id, in: open.id, now: now, idGenerator: IDSource(startingAt: 90_000).next)
        let expectedAdd = WorkoutEditor.addSet(toExercise: entry.id, in: open, now: now, idGenerator: IDSource(startingAt: 90_000).next)
        #expect(added == expectedAdd)
        #expect(added.orderedExercises.first?.sets.count == entry.sets.count + 1)

        let removed = try world.workouts.removeSet(Sample.id(90_000), in: open.id, now: now.addingTimeInterval(5))
        #expect(removed == WorkoutEditor.removeSet(Sample.id(90_000), in: expectedAdd, now: now.addingTimeInterval(5)))
        #expect(removed.orderedExercises.first?.sets.map(\.id) == entry.orderedSets.map(\.id))
        #expect(try world.store.saved.record(WorkoutSet.self, uuid: Sample.id(90_000)) == nil)
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == removed)
    }

    @Test("Adding an exercise that is not in the plan equals LiftCore")
    func addExercise() throws {
        let (world, past, open) = try worldWithOpenWorkout()
        let extra = try outsider(of: open, in: world)
        let now = start.addingTimeInterval(week + 60)

        let expected = WorkoutEditor.addExercise(
            extra,
            to: open,
            history: [past],
            now: now,
            idGenerator: IDSource(startingAt: 90_000).next
        )
        let addition = try world.workouts.addExercise(extra.id, to: open.id, now: now, idGenerator: IDSource(startingAt: 90_000).next)

        #expect(addition == expected)
        let entry = try #require(addition.workout.exercises.first { $0.id == addition.workoutExerciseID })
        #expect(entry.exerciseID == extra.id)
        #expect(!entry.isFromPlan)
        #expect(entry.sets.count == WorkoutBuilder.defaultPlannedSets)
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == expected.workout)

        #expect(throws: StoreError.notFound(.exercise, Sample.id(4))) {
            try world.workouts.addExercise(Sample.id(4), to: open.id, now: now)
        }
    }

    @Test("Swapping an exercise equals LiftCore, and the candidates come with their last results")
    func swapExercise() throws {
        let (world, past, open) = try worldWithOpenWorkout()
        let entry = try #require(open.orderedExercises.first)
        let library = try world.library()

        let candidates = try world.workouts.swapCandidates(forExercise: entry.id, in: open.id)
        #expect(candidates == SwapCandidates.candidates(forExercise: entry.id, in: open, exercises: library, history: [past]))
        let target = try #require(candidates.first).exercise
        #expect(!open.exercises.contains { $0.exerciseID == target.id })
        #expect(try world.workouts.floorExercises(in: open.id) == SwapCandidates.floorExercises(in: open, exercises: library, history: [past]))

        let now = start.addingTimeInterval(week + 60)
        let expected = try #require(
            WorkoutEditor.swapExercise(entry.id, with: target, in: open, history: [past], now: now, idGenerator: IDSource(startingAt: 90_000).next)
        )
        let swap = try #require(
            try world.workouts.swapExercise(entry.id, with: target.id, in: open.id, now: now, idGenerator: IDSource(startingAt: 90_000).next)
        )

        #expect(swap == expected)
        #expect(swap.workout.exercises.contains { $0.exerciseID == target.id })
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == expected.workout)
        // The plan is not touched by a swap inside a workout.
        #expect(try world.upperA().items.contains { $0.exerciseID == entry.exerciseID })
        // No such entry: nothing happens.
        #expect(try world.workouts.swapExercise(Sample.id(3), with: target.id, in: open.id, now: now) == nil)
    }

    @Test("Reordering and removing exercises equals LiftCore")
    func reorderAndRemoveExercises() throws {
        let (world, _, open) = try worldWithOpenWorkout()
        let ids = open.orderedExercises.map(\.id)
        try #require(ids.count >= 3)
        let now = start.addingTimeInterval(week + 60)

        let moved = try world.workouts.moveExercises(fromOffsets: IndexSet(integer: 0), toOffset: 3, in: open.id, now: now)
        #expect(moved == WorkoutEditor.moveExercises(fromOffsets: IndexSet(integer: 0), toOffset: 3, in: open, now: now).inStoredOrder)
        #expect(moved.orderedExercises.map(\.id).prefix(3) == [ids[1], ids[2], ids[0]])

        let single = try world.workouts.moveExercise(ids[0], toIndex: 0, in: open.id, now: now.addingTimeInterval(1))
        #expect(single == WorkoutEditor.moveExercise(ids[0], toIndex: 0, in: moved, now: now.addingTimeInterval(1)).inStoredOrder)
        #expect(single.orderedExercises.map(\.id) == ids)

        let reversed = Array(ids.reversed())
        let reordered = try world.workouts.reorderExercises(in: open.id, order: reversed, now: now.addingTimeInterval(2))
        #expect(reordered == WorkoutEditor.reorderExercises(in: single, order: reversed, now: now.addingTimeInterval(2)).inStoredOrder)
        #expect(reordered.orderedExercises.map(\.id) == reversed)
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == reordered)

        let removed = try world.workouts.removeExercise(ids[1], from: open.id, now: now.addingTimeInterval(3))
        #expect(removed == WorkoutEditor.removeExercise(ids[1], from: reordered, now: now.addingTimeInterval(3)).inStoredOrder)
        #expect(!removed.exercises.contains { $0.id == ids[1] })
        #expect(try world.store.saved.record(WorkoutExercise.self, uuid: ids[1]) == nil)
        #expect(try world.workoutRowCounts()["WorkoutSet"] == removed.exercises.flatMap(\.sets).count + (try world.workouts.history().flatMap(\.exercises).flatMap(\.sets).count))
    }

    @Test("Notes and the machine of an exercise, notes, name and heart rate of the workout")
    func notesAndDetails() throws {
        let (world, _, open) = try worldWithOpenWorkout()
        let entry = try #require(open.orderedExercises.first)
        let now = start.addingTimeInterval(week + 60)

        var stored = try world.workouts.setNotes("Elbows in", forExercise: entry.id, in: open.id, now: now)
        var model = WorkoutEditor.updateExercise(entry.id, in: open, now: now) { $0.notes = "Elbows in" }
        #expect(stored == model)

        stored = try world.workouts.setMachine("  ", forExercise: entry.id, in: open.id, now: now.addingTimeInterval(1))
        #expect(stored.orderedExercises.first?.machine == nil)

        stored = try world.workouts.setMachine("Seat 5", forExercise: entry.id, in: open.id, now: now.addingTimeInterval(2))
        model = WorkoutEditor.updateExercise(entry.id, in: model, now: now.addingTimeInterval(2)) { $0.machine = "Seat 5" }
        #expect(stored == model)

        stored = try world.workouts.setNotes("Slept badly", in: open.id, now: now.addingTimeInterval(3))
        #expect(stored.notes == "Slept badly")
        #expect(stored.updatedAt == now.addingTimeInterval(3))

        stored = try world.workouts.setName("Upper A (short)", in: open.id, now: now.addingTimeInterval(4))
        #expect(stored.name == "Upper A (short)")
        #expect(throws: StoreError.invalidValue(field: "name")) {
            try world.workouts.setName("   ", in: open.id, now: now.addingTimeInterval(5))
        }

        stored = try world.workouts.setAverageHeartRate(128, in: open.id, now: now.addingTimeInterval(6))
        #expect(stored.averageHeartRate == 128)
        stored = try world.workouts.setAverageHeartRate(nil, in: open.id, now: now.addingTimeInterval(7))
        #expect(stored.averageHeartRate == nil)
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == stored)

        // A call that changes nothing writes nothing: the record keeps its time stamp.
        let same = try world.workouts.setNotes("Slept badly", in: open.id, now: now.addingTimeInterval(99))
        #expect(same == stored)
    }

    @Test("Not feeling well recomputes the suggestions as LiftCore does, and back")
    func notFeelingWell() throws {
        // Last time every set reached the top of the range, so an increase is on offer today.
        let (world, past, open) = try worldWithOpenWorkout(reps: 30)
        #expect(open.exercises.contains { $0.suggestion?.isIncrease == true })
        let library = try world.library()
        let now = start.addingTimeInterval(week + 60)

        let expectedOn = WorkoutEditor.setNotFeelingWell(true, in: open, exercises: library, history: [past], now: now)
        let on = try world.workouts.setNotFeelingWell(true, in: open.id, now: now)
        #expect(on == expectedOn)
        #expect(on.notFeelingWell)
        #expect(on.exercises.map(\.suggestion) != open.exercises.map(\.suggestion))
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == expectedOn)

        let expectedOff = WorkoutEditor.setNotFeelingWell(false, in: expectedOn, exercises: library, history: [past], now: now.addingTimeInterval(10))
        let off = try world.workouts.setNotFeelingWell(false, in: open.id, now: now.addingTimeInterval(10))
        #expect(off == expectedOff)
        #expect(off.exercises.map(\.suggestion) == open.exercises.map(\.suggestion))

        let expectedDeload = WorkoutEditor.setDeload(true, in: expectedOff, exercises: library, history: [past], now: now.addingTimeInterval(20))
        #expect(try world.workouts.setDeload(true, in: open.id, now: now.addingTimeInterval(20)) == expectedDeload)
    }

    @Test("Applying a suggestion and accepting the alternative equal LiftCore")
    func suggestions() throws {
        let (world, _, open) = try worldWithOpenWorkout()
        let now = start.addingTimeInterval(week + 60)
        var model = open

        for entry in open.orderedExercises {
            let applied = try world.workouts.applySuggestion(toExercise: entry.id, in: open.id, now: now)
            model = WorkoutEditor.applySuggestion(toExercise: entry.id, in: model, now: now)
            #expect(applied == model)
        }
        #expect(model.exercises.contains { $0.suggestionAccepted == true })

        for entry in open.orderedExercises {
            let accepted = try world.workouts.acceptAlternative(forExercise: entry.id, in: open.id, now: now.addingTimeInterval(5))
            model = WorkoutEditor.acceptAlternative(forExercise: entry.id, in: model, now: now.addingTimeInterval(5))
            #expect(accepted == model)
        }
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == model)
    }

    @Test("Cardio inside a workout: add, edit, remove")
    func cardioInWorkout() throws {
        let (world, _, open) = try worldWithOpenWorkout()
        let now = start.addingTimeInterval(week + 1_800)

        let added = try world.workouts.addCardio(
            toWorkout: open.id,
            type: CardioType.treadmill.rawValue,
            minutes: 15,
            speedKmh: 5.5,
            inclinePercent: 8,
            notes: "Cool-down",
            now: now,
            id: Sample.id(95_000)
        )
        #expect(added == CardioRecord(
            id: Sample.id(95_000),
            workoutID: open.id,
            date: now,
            type: CardioType.treadmill,
            minutes: 15,
            speedKmh: 5.5,
            inclinePercent: 8,
            notes: "Cool-down",
            updatedAt: now
        ))
        #expect(try world.workouts.openWorkout()?.cardio == [added])
        #expect(try world.workouts.standaloneCardio().isEmpty)

        let edited = try world.workouts.updateCardio(added.id, now: now.addingTimeInterval(60)) { entry in
            entry.minutes = 20
            entry.inclinePercent = -3
            entry.workoutID = Sample.id(1)
        }
        #expect(edited.minutes == 20)
        // A negative number is not a value: it is stored as blank, never as something else.
        #expect(edited.inclinePercent == nil)
        #expect(edited.workoutID == open.id)
        #expect(edited.updatedAt == now.addingTimeInterval(60))
        #expect(try world.store.saved.record(Workout.self, uuid: open.id)?.cardio == [edited])

        try world.workouts.removeCardio(added.id, now: now.addingTimeInterval(120))
        #expect(try world.workouts.openWorkout()?.cardio.isEmpty == true)
        #expect(try world.workoutRowCounts()["CardioEntry"] == 0)

        #expect(throws: StoreError.notFound(.cardio, added.id)) {
            try world.workouts.removeCardio(added.id, now: now.addingTimeInterval(130))
        }
        #expect(throws: StoreError.notFound(.workout, Sample.id(1))) {
            try world.workouts.addCardio(toWorkout: Sample.id(1), type: "walk", now: now)
        }
    }

    @Test("Cardio on its own: add, edit, remove")
    func standaloneCardio() throws {
        let world = try StoreWorld()
        let before = world.workouts.changes.cardio

        let walk = try world.workouts.addCardio(
            toWorkout: nil,
            type: "walk",
            date: Sample.time(-3_600),
            minutes: 45,
            now: start,
            id: Sample.id(95_001)
        )
        #expect(walk.workoutID == nil)
        #expect(walk.date == Sample.time(-3_600))
        #expect(try world.workouts.standaloneCardio() == [walk])
        #expect(try world.store.saved.cardioRecords() == [walk])
        #expect(world.workouts.changes.cardio == before + 1)

        let custom = try world.workouts.updateCardio(walk.id, now: Sample.time(10)) { entry in
            entry.type = "Padel"
            entry.speedKmh = .infinity
        }
        #expect(custom.type == "Padel")
        #expect(custom.speedKmh == nil)
        #expect(try world.workouts.standaloneCardio() == [custom])

        try world.workouts.removeCardio(walk.id, now: Sample.time(20))
        #expect(try world.workouts.standaloneCardio().isEmpty)
        #expect(try world.workoutRowCounts()["CardioEntry"] == 0)
    }

    @Test("A past workout is edited with the same calls and stays finished")
    func editPastWorkout() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let first = try world.logSession(at: start, ids: ids)
        let second = try world.logSession(planDay: SeedData.PlanID.lowerA, at: start.addingTimeInterval(86_400), ids: ids)
        #expect(try world.workouts.history() == [first, second])
        let entry = try #require(first.orderedExercises.first)
        let set = try #require(entry.orderedSets.first)
        let now = start.addingTimeInterval(week)
        let historyBefore = world.workouts.changes.history

        let edited = try world.workouts.setWeight(47.5, forSet: set.id, in: first.id, now: now)

        #expect(edited == WorkoutEditor.updateSet(set.id, in: first, now: now) { $0.weightKg = 47.5 })
        #expect(edited.status == .done)
        #expect(edited.endedAt == first.endedAt)
        #expect(try world.workouts.history() == [edited, second])
        #expect(try world.store.saved.workoutRecords(status: .done) == [edited, second])
        #expect(world.workouts.changes.history == historyBefore + 1)
        #expect(try world.workouts.openWorkout() == nil)

        // Removing a set, adding one, moving the times: all on the finished workout.
        var model = edited
        model = try world.workouts.removeSet(entry.orderedSets[1].id, in: first.id, now: now.addingTimeInterval(1))
        model = try world.workouts.addSet(toExercise: entry.id, in: first.id, now: now.addingTimeInterval(2), idGenerator: IDSource(startingAt: 90_000).next)
        let newStart = start.addingTimeInterval(-600)
        let newEnd = start.addingTimeInterval(3_000)
        model = try world.workouts.setTimes(startedAt: newStart, endedAt: newEnd, in: first.id, now: now.addingTimeInterval(3))
        #expect(model.startedAt == newStart)
        #expect(model.endedAt == newEnd)
        #expect(model.status == .done)
        #expect(try world.workouts.history() == [model, second])
        #expect(throws: StoreError.invalidValue(field: "endedAt")) {
            try world.workouts.setTimes(startedAt: newStart, endedAt: newStart.addingTimeInterval(-1), in: first.id, now: now)
        }

        // Finishing a finished workout again keeps the time it ended.
        let again = try world.workouts.finish(first.id, now: now.addingTimeInterval(500))
        #expect(again.workout.endedAt == newEnd)
    }

    @Test("Moving a past workout in time keeps the history in order")
    func historyStaysSorted() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let first = try world.logSession(at: start, ids: ids)
        let second = try world.logSession(planDay: SeedData.PlanID.lowerA, at: start.addingTimeInterval(86_400), ids: ids)
        #expect(try world.workouts.history().map(\.id) == [first.id, second.id])

        let moved = try world.workouts.setTimes(
            startedAt: start.addingTimeInterval(2 * 86_400),
            endedAt: start.addingTimeInterval(2 * 86_400 + 3_000),
            in: first.id,
            now: start.addingTimeInterval(week)
        )

        #expect(try world.workouts.history() == [second, moved])
        #expect(try world.workouts.history() == History.chronological(try world.store.saved.workoutRecords(status: .done)))
    }

    @Test("Discarding the open workout and deleting a past one remove every row")
    func discardAndDelete() throws {
        let (world, past, open) = try worldWithOpenWorkout()

        // Only an open workout can be discarded.
        #expect(throws: StoreError.workoutNotOpen(past.id)) {
            try world.workouts.discard(past.id, now: start.addingTimeInterval(week + 1))
        }

        try world.workouts.discard(open.id, now: start.addingTimeInterval(week + 2))
        #expect(try world.workouts.openWorkout() == nil)
        #expect(try world.workouts.history() == [past])
        #expect(try world.workoutRowCounts() == [
            "Workout": 1,
            "WorkoutExercise": past.exercises.count,
            "WorkoutSet": past.exercises.flatMap(\.sets).count,
            "CardioEntry": 0,
        ])

        try world.workouts.deleteWorkout(past.id, now: start.addingTimeInterval(week + 3))
        #expect(try world.workouts.history().isEmpty)
        #expect(try world.workoutRowCounts() == ["Workout": 0, "WorkoutExercise": 0, "WorkoutSet": 0, "CardioEntry": 0])
        // The library and the plan are untouched.
        #expect(try world.upperA().items.count == past.exercises.count)

        #expect(throws: StoreError.notFound(.workout, past.id)) {
            try world.workouts.deleteWorkout(past.id, now: start.addingTimeInterval(week + 4))
        }
    }

    @Test("Today's preview shows suggestion and last result for every plan item without creating a workout")
    func previews() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let day = try world.upperA()
        let library = try world.library()

        // No history: every item is there, without a last result.
        let empty = try world.workouts.preview(planDay: day.id, now: start)
        #expect(empty.planDay == day)
        #expect(empty.items.map(\.planItem) == day.orderedItems)
        #expect(empty.items.allSatisfy { $0.lastResult == nil })
        #expect(empty.missingExerciseItemIDs.isEmpty)

        let past = try world.logSession(at: start, ids: ids)
        let countsBefore = try world.store.savedCounts()
        let now = start.addingTimeInterval(week)

        let preview = try world.workouts.preview(planDay: day.id, now: now)

        #expect(try world.store.savedCounts() == countsBefore)
        #expect(try world.workouts.openWorkout() == nil)
        #expect(preview.items.count == day.items.count)
        let started = WorkoutBuilder.start(planDay: day, exercises: library, history: [past], now: now, idGenerator: IDSource(startingAt: 70_000).next)
        for (item, entry) in zip(preview.items, started.orderedExercises) {
            // The same decision the workout will open with (the ids of a preview mean nothing).
            #expect(item.exercise.id == entry.exerciseID)
            #expect(item.suggestion == entry.suggestion)
            #expect(item.entry.sets.map(\.weightKg) == entry.sets.map(\.weightKg))
            #expect(item.entry.sets.map(\.reps) == entry.sets.map(\.reps))
            #expect(item.entry.repMin == entry.repMin)
            #expect(item.entry.restSeconds == entry.restSeconds)
            let expectedLast = History.lastResult(
                of: entry.exerciseID,
                planDayID: day.id,
                loadType: item.exercise.loadType,
                in: [past],
                before: now,
                includeDeloads: false
            )
            #expect(item.lastResult == expectedLast)
            #expect(item.lastResult != nil)
            #expect(item.suggestion != nil)
        }

        let all = try world.workouts.previews(plan: SeedData.PlanID.examplePlan, now: now)
        #expect(all.map(\.id) == SeedData.examplePlan().orderedDays.map(\.id))
        #expect(all.first == preview)
        #expect(try world.workouts.preview(planDay: day.id, now: now) == preview)

        let exerciseID = try #require(day.orderedItems.first?.exerciseID)
        let exercise = try #require(try world.exercises.exercise(id: exerciseID))
        #expect(try world.workouts.lastResult(ofExercise: exerciseID, before: now)
            == History.lastResult(of: exerciseID, planDayID: nil, loadType: exercise.loadType, in: [past], before: now, includeDeloads: true))
        #expect(try world.workouts.lastResult(ofExercise: exerciseID, before: start) == nil)

        #expect(throws: StoreError.notFound(.planDay, Sample.id(8))) {
            try world.workouts.preview(planDay: Sample.id(8), now: now)
        }
    }

    @Test("A plan item whose exercise is gone is reported by the preview, not invented")
    func previewWithMissingExercise() throws {
        let world = try StoreWorld()
        var plan = try #require(try world.plans.plan(id: SeedData.PlanID.examplePlan))
        let orphan = PlanItemRecord(id: Sample.id(96_000), exerciseID: Sample.id(96_001), order: 99, plannedSets: 3, updatedAt: start)
        plan.days[0].items.append(orphan)
        try world.store.records.upsert(plan)

        let preview = try world.workouts.preview(planDay: plan.days[0].id, now: start)

        #expect(preview.missingExerciseItemIDs == [orphan.id])
        #expect(!preview.items.contains { $0.planItem.id == orphan.id })
        #expect(preview.items.count == plan.days[0].items.count - 1)
    }

    @Test("History is cached, kept up to date by the store, and dropped when someone else saves")
    func historyCache() async throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let first = try world.logSession(at: start, ids: ids)
        #expect(try world.workouts.history() == [first])

        // A second store on the same container shares the cache and the counters.
        let other = WorkoutStore(context: world.store.context)
        #expect(other.changes === world.workouts.changes)
        #expect(StoreChanges.shared(for: world.store.container) === world.workouts.changes)

        let second = try other.logSessionForCacheTest(world: world, at: start.addingTimeInterval(86_400), ids: ids)
        #expect(try world.workouts.history() == [first, second])

        // A write that does not go through the stores (a restore, the seed) and saves.
        var foreign = Sample.fullWorkout
        foreign.startedAt = start.addingTimeInterval(3 * 86_400)
        foreign.endedAt = start.addingTimeInterval(3 * 86_400 + 1_800)
        foreign.planDayID = nil
        let counter = world.workouts.changes.history
        try world.store.records.upsert(foreign, save: true)
        // The notification of the save is handled at once on the main thread, else a moment later.
        await waitOnMainActor { world.workouts.changes.history > counter }

        #expect(world.workouts.changes.history > counter)
        let stored = try #require(try world.store.records.record(Workout.self, uuid: foreign.id))
        #expect(try world.workouts.history() == [first, second, stored])

        // Without a save nothing tells the stores: invalidateAll() is the documented way.
        try world.store.records.delete(Workout.self, uuid: foreign.id, now: start, save: false)
        world.workouts.changes.invalidateAll()
        #expect(try world.workouts.history() == [first, second])
    }
}

extension WorkoutStore {
    /// Logs a short finished workout through this store (not through the world's own store).
    @MainActor
    fileprivate func logSessionForCacheTest(world: StoreWorld, at start: Date, ids: IDSource) throws -> WorkoutRecord {
        let workout = try self.start(planDay: SeedData.PlanID.lowerA, now: start, idGenerator: ids.next)
        let set = try #require(workout.orderedExercises.first?.orderedSets.first)
        try updateSet(set.id, in: workout.id, now: start.addingTimeInterval(60)) { edited in
            edited.weightKg = 80
            edited.reps = 10
        }
        try markSetDone(set.id, in: workout.id, now: start.addingTimeInterval(70))
        return try finish(workout.id, now: start.addingTimeInterval(600)).workout
    }
}
