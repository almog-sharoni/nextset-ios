import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// ``UndoService``: every kind of delete can be undone and brings back the same records.
@MainActor
@Suite("Stores: undo")
struct StoresUndoTests {
    let start = Sample.time(0)
    let deleteTime = Sample.time(week + 100)
    let undoTime = Sample.time(week + 103)

    /// A world with one finished session and an open workout of the same day a week later.
    private func worldWithWorkouts() throws -> (world: StoreWorld, past: WorkoutRecord, open: WorkoutRecord) {
        let world = try StoreWorld()
        let ids = IDSource()
        let past = try world.logSession(at: start, ids: ids)
        let open = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start.addingTimeInterval(week), idGenerator: ids.next)
        return (world, past, open)
    }

    // MARK: The service

    @Test("A registered delete is on offer with its message and for at least 5 seconds")
    func pendingOffer() throws {
        let undo = UndoService()
        #expect(undo.pending == nil)
        #expect(!undo.canUndo)
        #expect(try undo.performUndo(now: undoTime) == nil)

        var restored: [Date] = []
        let registration = undo.register(kind: .set, snapshots: [.cardio(Sample.fullCardio)], now: deleteTime) { restored.append($0) }

        #expect(undo.pending == registration)
        #expect(undo.canUndo)
        #expect(registration.kind == .set)
        #expect(registration.messageKey == "Set deleted")
        #expect(registration.snapshots == [.cardio(Sample.fullCardio)])
        #expect(registration.registeredAt == deleteTime)
        #expect(registration.expiresAt == deleteTime.addingTimeInterval(5))
        #expect(!registration.isExpired(at: deleteTime.addingTimeInterval(4.9)))
        #expect(registration.isExpired(at: deleteTime.addingTimeInterval(5)))

        #expect(try undo.performUndo(now: undoTime) == registration)
        #expect(restored == [undoTime])
        #expect(undo.pending == nil)
        // An undo runs once.
        #expect(try undo.performUndo(now: undoTime) == nil)
        #expect(restored == [undoTime])
    }

    @Test("A new delete replaces the offer; dismissing and expiring end it without undoing")
    func replaceDismissExpire() throws {
        let undo = UndoService()
        var restored: [String] = []
        undo.register(kind: .plan, snapshots: [], now: deleteTime) { _ in restored.append("first") }
        let second = undo.register(kind: .workout, snapshots: [], now: deleteTime.addingTimeInterval(1)) { _ in restored.append("second") }
        #expect(undo.pending == second)
        try undo.performUndo(now: undoTime)
        #expect(restored == ["second"])

        undo.register(kind: .plan, snapshots: [], now: deleteTime) { _ in restored.append("third") }
        undo.dismiss()
        #expect(undo.pending == nil)
        #expect(try undo.performUndo(now: undoTime) == nil)

        undo.duration = 8
        let long = undo.register(kind: .plan, snapshots: [], now: deleteTime) { _ in restored.append("fourth") }
        #expect(long.expiresAt == deleteTime.addingTimeInterval(8))
        undo.expire(now: deleteTime.addingTimeInterval(7))
        #expect(undo.pending == long)
        undo.expire(now: deleteTime.addingTimeInterval(8))
        #expect(undo.pending == nil)

        // Shorter than the minimum is not allowed.
        undo.duration = 1
        #expect(undo.register(kind: .plan, snapshots: [], now: deleteTime) { _ in }.expiresAt == deleteTime.addingTimeInterval(UndoService.minimumDuration))
        undo.dismiss()
        #expect(restored == ["second"])
    }

    @Test("While it is held an offer does not end; after the release its time begins anew")
    func holdAndRelease() throws {
        let undo = UndoService()
        var restored: [String] = []
        let first = undo.register(kind: .workoutExercise, snapshots: [], now: deleteTime) { _ in restored.append("first") }
        undo.hold()
        undo.expire(now: deleteTime.addingTimeInterval(3_600))
        #expect(undo.pending == first)

        // A delete while it is held replaces the one before, and is held too.
        let second = undo.register(kind: .workoutExercise, snapshots: [], now: deleteTime.addingTimeInterval(10)) { _ in restored.append("second") }
        undo.expire(now: deleteTime.addingTimeInterval(3_600))
        #expect(undo.pending == second)

        let release = deleteTime.addingTimeInterval(60)
        undo.release(now: release)
        #expect(undo.pending?.id == second.id, "the toast does not come in again")
        #expect(undo.pending?.expiresAt == release.addingTimeInterval(5))
        undo.release(now: release.addingTimeInterval(4))
        undo.expire(now: release.addingTimeInterval(4.9))
        #expect(undo.canUndo, "a second release changes nothing")
        try undo.performUndo(now: release.addingTimeInterval(4.9))
        #expect(restored == ["second"])

        undo.register(kind: .workoutExercise, snapshots: [], now: release) { _ in }
        undo.hold()
        undo.dismiss()
        #expect(!undo.canUndo)
        undo.release(now: release)
        undo.register(kind: .workoutExercise, snapshots: [], now: release) { _ in }
        undo.expire(now: release.addingTimeInterval(5))
        #expect(!undo.canUndo)
    }

    @Test("A failing restore ends the offer and surfaces a typed error")
    func failingRestore() throws {
        let undo = UndoService()
        undo.register(kind: .workout, snapshots: [], now: deleteTime) { _ in
            throw StoreError.notFound(.workout, Sample.id(1))
        }
        #expect(throws: StoreError.notFound(.workout, Sample.id(1))) {
            try undo.performUndo(now: undoTime)
        }
        #expect(undo.pending == nil)

        struct Other: Error {}
        undo.register(kind: .workout, snapshots: [], now: deleteTime) { _ in throw Other() }
        #expect(throws: StoreError.self) {
            try undo.performUndo(now: undoTime)
        }
    }

    @Test("Every kind of delete has its own message; a snapshot knows its record")
    func kindsAndSnapshots() {
        let keys = UndoKind.allCases.map(\.messageKey)
        #expect(Set(keys).count == UndoKind.allCases.count)
        #expect(keys.allSatisfy { !$0.isEmpty })

        #expect(UndoSnapshot.set(Sample.fullSet, workoutExerciseID: Sample.id(1), workoutID: Sample.id(2)).recordID == Sample.fullSet.id)
        #expect(UndoSnapshot.workoutExercise(Sample.fullWorkoutExercise, workoutID: Sample.id(2)).recordID == Sample.fullWorkoutExercise.id)
        #expect(UndoSnapshot.workout(Sample.fullWorkout).recordID == Sample.fullWorkout.id)
        #expect(UndoSnapshot.cardio(Sample.fullCardio).recordID == Sample.fullCardio.id)
        #expect(UndoSnapshot.planItem(Sample.fullPlanItem, planDayID: Sample.id(3)).recordID == Sample.fullPlanItem.id)
        #expect(UndoSnapshot.planDay(Sample.fullPlanDay, planID: Sample.id(4)).recordID == Sample.fullPlanDay.id)
        #expect(UndoSnapshot.plan(Sample.fullPlan).recordID == Sample.fullPlan.id)
        #expect(UndoSnapshot.exercise(Sample.fullExercise).recordID == Sample.fullExercise.id)
        #expect(UndoSnapshot.bodyMeasurement(Sample.fullMeasurement).recordID == Sample.fullMeasurement.id)
    }

    // MARK: Workouts

    @Test("Undo of a removed set brings back the same set in the same place")
    func undoSet() throws {
        let (world, _, open) = try worldWithWorkouts()
        let entry = try #require(open.orderedExercises.first)
        let set = entry.orderedSets[1]

        let without = try world.workouts.removeSet(set.id, in: open.id, now: deleteTime, undo: world.undo)
        #expect(without.orderedExercises.first?.sets.contains { $0.id == set.id } == false)
        let pending = try #require(world.undo.pending)
        #expect(pending.kind == .set)
        #expect(pending.snapshots == [.set(set, workoutExerciseID: entry.id, workoutID: open.id)])

        try world.undo.performUndo(now: undoTime)

        let restored = try #require(try world.workouts.openWorkout())
        #expect(restored == WorkoutEditor.restoreSet(set, toExercise: entry.id, in: without, now: undoTime).inStoredOrder)
        let sets = try #require(restored.orderedExercises.first?.orderedSets)
        #expect(sets.map(\.id) == entry.orderedSets.map(\.id))
        #expect(sets.map(\.weightKg) == entry.orderedSets.map(\.weightKg))
        #expect(sets.map(\.reps) == entry.orderedSets.map(\.reps))
        #expect(sets.map(\.type) == entry.orderedSets.map(\.type))
        #expect(sets.map(\.order) == entry.orderedSets.map(\.order))
        #expect(try world.store.saved.record(WorkoutSet.self, uuid: set.id) == sets[1])
        // Everything else in the workout is as it was.
        #expect(Array(restored.orderedExercises.dropFirst()) == Array(open.orderedExercises.dropFirst()))
    }

    @Test("Undo of a removed exercise brings it back with every set")
    func undoWorkoutExercise() throws {
        let (world, _, open) = try worldWithWorkouts()
        let entry = open.orderedExercises[1]

        let without = try world.workouts.removeExercise(entry.id, from: open.id, now: deleteTime, undo: world.undo)
        #expect(world.undo.pending?.kind == .workoutExercise)
        #expect(world.undo.pending?.snapshots == [.workoutExercise(entry, workoutID: open.id)])
        #expect(try world.store.saved.record(WorkoutExercise.self, uuid: entry.id) == nil)

        try world.undo.performUndo(now: undoTime)

        let restored = try #require(try world.workouts.openWorkout())
        #expect(restored == WorkoutEditor.restoreExercise(entry, to: without, now: undoTime).inStoredOrder)
        #expect(restored.orderedExercises.map(\.id) == open.orderedExercises.map(\.id))
        let back = restored.orderedExercises[1]
        #expect(back.sets == entry.sets)
        #expect(back.exerciseID == entry.exerciseID)
        #expect(back.suggestion == entry.suggestion)
        #expect(back.order == entry.order)
        #expect(try world.workoutRowCounts()["WorkoutSet"] == open.exercises.flatMap(\.sets).count + (try world.workouts.history().flatMap(\.exercises).flatMap(\.sets).count))
    }

    @Test("Undo of a deleted past workout restores the identical record")
    func undoDeletedWorkout() throws {
        let (world, past, open) = try worldWithWorkouts()
        let counts = try world.store.savedCounts()

        try world.workouts.deleteWorkout(past.id, now: deleteTime, undo: world.undo)
        #expect(try world.workouts.history().isEmpty)
        #expect(world.undo.pending?.kind == .workout)
        #expect(world.undo.pending?.messageKey == "Workout deleted")
        #expect(world.undo.pending?.snapshots == [.workout(past)])

        try world.undo.performUndo(now: undoTime)

        #expect(try world.workouts.history() == [past])
        #expect(try world.store.saved.record(Workout.self, uuid: past.id) == past)
        #expect(try world.store.savedCounts() == counts)
        #expect(try world.workouts.openWorkout() == open)
    }

    @Test("Undo of a discarded workout brings the open workout back as it was")
    func undoDiscardedWorkout() throws {
        let (world, past, open) = try worldWithWorkouts()
        let entry = try #require(open.orderedExercises.first)
        let set = try #require(entry.orderedSets.first)
        try world.workouts.addCardio(toWorkout: open.id, type: "bike", minutes: 10, now: Sample.time(week + 50), id: Sample.id(95_000))
        let logged = try world.workouts.markSetDone(set.id, in: open.id, now: Sample.time(week + 60)).workout

        try world.workouts.discard(open.id, now: deleteTime, undo: world.undo)
        #expect(try world.workouts.openWorkout() == nil)
        #expect(world.undo.pending?.kind == .discardedWorkout)
        #expect(world.undo.pending?.messageKey == "Workout discarded")

        try world.undo.performUndo(now: undoTime)

        #expect(try world.workouts.openWorkout() == logged)
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == logged)
        #expect(try world.workouts.history() == [past])
    }

    @Test("A discarded workout cannot come back next to a newer open workout")
    func undoDiscardBlockedByNewWorkout() throws {
        let (world, _, open) = try worldWithWorkouts()
        try world.workouts.discard(open.id, now: deleteTime, undo: world.undo)
        let newer = try world.workouts.start(planDay: SeedData.PlanID.lowerA, now: deleteTime.addingTimeInterval(1), idGenerator: IDSource(startingAt: 99_000).next)

        #expect(throws: StoreError.openWorkoutExists(newer.id)) {
            try world.undo.performUndo(now: undoTime)
        }
        #expect(try world.workouts.openWorkout() == newer)
        #expect(try world.store.saved.record(Workout.self, uuid: open.id) == nil)
    }

    @Test("Undo of removed cardio, inside a workout and on its own")
    func undoCardio() throws {
        let (world, _, open) = try worldWithWorkouts()
        let inside = try world.workouts.addCardio(
            toWorkout: open.id, type: "treadmill", minutes: 12, speedKmh: 6, inclinePercent: 4, notes: "after",
            now: Sample.time(week + 50), id: Sample.id(95_000)
        )
        let alone = try world.workouts.addCardio(
            toWorkout: nil, type: "walk", date: Sample.time(500), minutes: 30,
            now: Sample.time(week + 51), id: Sample.id(95_001)
        )

        try world.workouts.removeCardio(inside.id, now: deleteTime, undo: world.undo)
        #expect(world.undo.pending?.kind == .cardio)
        #expect(world.undo.pending?.snapshots == [.cardio(inside)])
        #expect(try world.workouts.openWorkout()?.cardio.isEmpty == true)
        try world.undo.performUndo(now: undoTime)
        #expect(try world.workouts.openWorkout()?.cardio == [inside])
        #expect(try world.store.saved.record(CardioEntry.self, uuid: inside.id) == inside)

        try world.workouts.removeCardio(alone.id, now: deleteTime, undo: world.undo)
        #expect(try world.workouts.standaloneCardio().isEmpty)
        try world.undo.performUndo(now: undoTime)
        #expect(try world.workouts.standaloneCardio() == [alone])
        #expect(try world.store.saved.cardioRecords() == [alone])
    }

    // MARK: Plans

    @Test("Undo of a removed plan item brings back the identical item in its place")
    func undoPlanItem() throws {
        let world = try StoreWorld()
        let day = try world.upperA()
        let item = day.orderedItems[1]

        let without = try world.plans.deleteItem(item.id, now: deleteTime, undo: world.undo)
        #expect(!without.items.contains { $0.id == item.id })
        #expect(world.undo.pending?.kind == .planItem)
        #expect(world.undo.pending?.snapshots == [.planItem(item, planDayID: day.id)])

        try world.undo.performUndo(now: undoTime)

        let restored = try world.upperA()
        #expect(restored.orderedItems == day.orderedItems)
        #expect(restored.updatedAt == undoTime)
        #expect(try world.store.saved.record(PlanItem.self, uuid: item.id) == item)
        #expect(try world.store.savedCounts()["PlanItem"] == SeedData.examplePlan().days.flatMap(\.items).count)
    }

    @Test("Undo of a deleted workout day brings back the identical day with its items")
    func undoPlanDay() throws {
        let world = try StoreWorld()
        let plan = try #require(try world.plans.activePlan())
        let day = plan.orderedDays[1]

        let without = try world.plans.deleteDay(day.id, now: deleteTime, undo: world.undo)
        #expect(without.days.map(\.id) == plan.orderedDays.map(\.id).filter { $0 != day.id })
        #expect(world.undo.pending?.kind == .planDay)
        #expect(world.undo.pending?.snapshots == [.planDay(day, planID: plan.id)])
        #expect(try world.store.saved.record(PlanDay.self, uuid: day.id) == nil)

        try world.undo.performUndo(now: undoTime)

        let restored = try #require(try world.plans.plan(id: plan.id))
        #expect(restored.orderedDays == plan.orderedDays)
        #expect(restored.updatedAt == undoTime)
        #expect(try world.store.saved.record(PlanDay.self, uuid: day.id) == day)
        #expect(try world.store.savedCounts()["PlanItem"] == plan.days.flatMap(\.items).count)
    }

    @Test("Undo of a deleted plan restores the identical plan, active again")
    func undoPlan() throws {
        let world = try StoreWorld()
        let plan = try #require(try world.plans.activePlan())
        let counts = try world.store.savedCounts()

        try world.plans.deletePlan(plan.id, now: deleteTime, undo: world.undo)
        #expect(try world.plans.plans().isEmpty)
        #expect(try world.plans.activePlan() == nil)
        #expect(world.undo.pending?.kind == .plan)
        #expect(world.undo.pending?.snapshots == [.plan(plan)])
        // A plan made in the meantime became the active one.
        let other = try world.plans.createPlan(name: "Travel", now: deleteTime.addingTimeInterval(1), id: Sample.id(97_000))
        #expect(other.isActive)

        try world.undo.performUndo(now: undoTime)

        #expect(try world.plans.plan(id: plan.id) == plan)
        #expect(try world.plans.activePlan() == plan)
        #expect(try world.plans.plan(id: other.id)?.isActive == false)
        try world.plans.deletePlan(other.id, now: undoTime.addingTimeInterval(1))
        #expect(try world.store.savedCounts() == counts)
    }

    // MARK: Library and body

    @Test("Undo of a deleted exercise restores the identical exercise and its plan items")
    func undoDeletedExercise() throws {
        let world = try StoreWorld()
        let day = try world.upperA()
        let item = try #require(day.orderedItems.first)
        let exercise = try #require(try world.exercises.exercise(id: item.exerciseID))
        let counts = try world.store.savedCounts()

        #expect(try world.exercises.remove(exercise.id, now: deleteTime, undo: world.undo) == .deleted)
        #expect(try world.exercises.exercise(id: exercise.id) == nil)
        #expect(try world.upperA().items.contains { $0.id == item.id } == false)
        let pending = try #require(world.undo.pending)
        #expect(pending.kind == .exercise)
        #expect(pending.messageKey == "Exercise deleted")
        #expect(pending.snapshots.first == .exercise(exercise))
        #expect(pending.snapshots.contains(.planItem(item, planDayID: day.id)))

        try world.undo.performUndo(now: undoTime)

        #expect(try world.exercises.exercise(id: exercise.id) == exercise)
        #expect(try world.store.saved.record(Exercise.self, uuid: exercise.id) == exercise)
        #expect(try world.upperA().orderedItems == day.orderedItems)
        #expect(try world.store.savedCounts() == counts)
        // The restored plan item starts a workout again.
        let workout = try world.workouts.start(planDay: day.id, now: undoTime.addingTimeInterval(60), idGenerator: IDSource().next)
        #expect(workout.orderedExercises.first?.exerciseID == exercise.id)
    }

    @Test("Undo of an archived exercise brings it back into the library")
    func undoArchivedExercise() throws {
        let (world, past, _) = try worldWithWorkouts()
        let exerciseID = try #require(past.orderedExercises.first?.exerciseID)
        let exercise = try #require(try world.exercises.exercise(id: exerciseID))

        #expect(try world.exercises.remove(exerciseID, now: deleteTime, undo: world.undo) == .archived)
        #expect(try world.exercises.exercise(id: exerciseID)?.isArchived == true)
        #expect(world.undo.pending?.kind == .archivedExercise)
        #expect(world.undo.pending?.messageKey == "Exercise archived")
        #expect(world.undo.pending?.snapshots == [.exercise(exercise)])

        try world.undo.performUndo(now: undoTime)

        var expected = exercise
        expected.updatedAt = undoTime
        #expect(try world.exercises.exercise(id: exerciseID) == expected)
        #expect(try world.exercises.exercises().contains { $0.id == exerciseID })
    }

    @Test("Undo of a deleted measurement restores the identical record")
    func undoBodyMeasurement() throws {
        let world = try StoreWorld()
        let weight = try world.body.logWeight(81.4, date: Sample.time(100), isApproximate: true, note: "evening", now: Sample.time(101), id: Sample.id(98_000))
        let waist = try world.body.logWaist(88, date: Sample.time(200), now: Sample.time(201), id: Sample.id(98_001))

        try world.body.delete(weight.id, now: deleteTime, undo: world.undo)
        #expect(try world.body.measurements() == [waist])
        #expect(world.undo.pending?.kind == .bodyMeasurement)
        #expect(world.undo.pending?.snapshots == [.bodyMeasurement(weight)])

        try world.undo.performUndo(now: undoTime)

        #expect(try world.body.measurements() == [weight, waist])
        #expect(try world.store.saved.record(BodyMeasurement.self, uuid: weight.id) == weight)
    }
}
