import Foundation
import LiftCore
import LiftData
import Testing
import UserNotifications
@testable import NextSet

/// The app and store side of the reviewed core findings.
@MainActor
@Suite("Core logic fixes")
struct CoreLogicAppTests {
    private let start = Date(timeIntervalSince1970: 1_780_000_000)

    /// A finished Upper A with a machine setting on its first exercise.
    private func finished(_ world: StoreWorld, at date: Date, machine: String, ids: IDSource) throws -> WorkoutRecord {
        var workout = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: date, idGenerator: ids.next)
        let entry = workout.orderedExercises[0]
        try world.workouts.setMachine(machine, forExercise: entry.id, in: workout.id, now: date)
        for set in entry.orderedSets {
            try world.workouts.updateSet(set.id, in: workout.id, now: date) {
                $0.weightKg = 40
                $0.reps = 10
            }
            workout = try world.workouts.markSetDone(set.id, in: workout.id, now: date).workout
        }
        return try world.workouts.finish(workout.id, now: date.addingTimeInterval(600)).workout
    }

    private func setting(_ world: StoreWorld, of workout: WorkoutRecord) throws -> String? {
        let id = workout.orderedExercises[0].exerciseID
        return try #require(try world.library().first { $0.id == id }).machineSetting
    }

    @Test("Editing an old workout leaves the current seat setting alone")
    func oldSeat() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let old = try finished(world, at: start, machine: "Seat 3", ids: ids)
        _ = try finished(world, at: start.addingTimeInterval(week), machine: "Seat 5", ids: ids)
        try world.workouts.finish(old.id, now: start.addingTimeInterval(2 * week))
        #expect(try setting(world, of: old) == "Seat 5")
        try world.workouts.setMachine("Seat 2", forExercise: old.orderedExercises[0].id, in: old.id,
                                      now: start.addingTimeInterval(2 * week))
        #expect(try setting(world, of: old) == "Seat 5")
    }

    @Test("Undo after the workout was finished brings the set back")
    func undoAfterFinish() throws {
        let world = try StoreWorld()
        var workout = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: start)
        let first = workout.orderedExercises[0].orderedSets[0]
        let other = workout.orderedExercises[1].orderedSets[0]
        for set in [first, other] {
            try world.workouts.updateSet(set.id, in: workout.id, now: start) {
                $0.weightKg = 40
                $0.reps = 10
            }
            workout = try world.workouts.markSetDone(set.id, in: workout.id, now: start).workout
        }
        try world.workouts.removeSet(first.id, in: workout.id, now: start, undo: world.undo)
        try world.workouts.finish(workout.id, now: start.addingTimeInterval(60))
        _ = try world.undo.performUndo(now: start.addingTimeInterval(62))
        let stored = try #require(try world.workouts.workout(id: workout.id))
        #expect(stored.orderedExercises.flatMap(\.sets).contains { $0.id == first.id })
    }

    @Test("A double tap on the bar logs one set, and an early Skip does nothing")
    func doubleTap() throws {
        let world = try WorkoutScreenModelTests.World()
        defer { world.scratch.remove() }
        let model = world.model()
        // The machine may be slow; both taps happen at the same time.
        let now = ProcessInfo.processInfo.systemUptime
        model.uptime = { now }
        let first = try world.setID(exercise: 0, set: 0)
        let second = try world.setID(exercise: 0, set: 1)
        for id in [first, second] {
            model.setWeight(40, forSet: id)
            model.setReps(10, forSet: id)
        }
        model.toggleDoneFromBar(setID: first)
        model.toggleDoneFromBar(setID: second)
        #expect(try world.storedSet(first).isDone)
        #expect(try !world.storedSet(second).isDone)
        world.services.restTimer.skipFromBar(uptime: now)
        #expect(world.services.restTimer.state?.wasSkipped == false)
    }

    @Test("The edit of a finished workout cannot save it empty; it can delete it")
    func emptyEdit() throws {
        let world = try WorkoutScreenModelTests.World()
        defer { world.scratch.remove() }
        let logging = world.model()
        let first = try world.setID(exercise: 0, set: 0)
        logging.setWeight(40, forSet: first)
        logging.setReps(10, forSet: first)
        logging.toggleDone(setID: first)
        logging.finish()
        let editing = world.model()
        let original = try world.storedSet(first).completedAt
        world.time.advance(by: 86_400)
        editing.markUndone(setID: first)
        #expect(editing.wouldSaveEmptyWorkout)
        #expect(!editing.finishEditing())
        #expect(try !world.stored().exercises.flatMap(\.sets).filter { $0.id == first }.isEmpty)
        editing.markDone(setID: first)
        #expect(try world.storedSet(first).completedAt == original)
        editing.markUndone(setID: first)
        #expect(editing.deleteEditedWorkout())
        #expect(try world.services.workouts.workout(id: world.workoutID) == nil)
    }

    @Test("Suggestions of a plan day move by pound plates for a lifter in lb")
    func pounds() throws {
        let world = try StoreWorld()
        var workouts = world.workouts
        workouts.weightUnit = .lb
        var workout = try workouts.start(planDay: SeedData.PlanID.upperA, now: start)
        let entry = workout.orderedExercises[0]
        for set in entry.orderedSets {
            try workouts.updateSet(set.id, in: workout.id, now: start) {
                $0.weightKg = 100 * Units.kilogramsPerPound
                $0.reps = entry.repMax
                $0.rir = 2
            }
            workout = try workouts.markSetDone(set.id, in: workout.id, now: start).workout
        }
        try workouts.finish(workout.id, now: start.addingTimeInterval(600))
        let next = try workouts.start(planDay: SeedData.PlanID.upperA, now: start.addingTimeInterval(week))
        let weight = try #require(next.orderedExercises[0].orderedSets[0].weightKg)
        let pounds = Units.displayValue(kilograms: weight, in: .lb)
        #expect(pounds == 100 + WeightSteps.displayStep(stepKg: entry.stepKg, unit: .lb))
    }

    @Test("A muted rest alert still has a sound file, so that a locked phone vibrates")
    func silentSound() {
        #expect(RestTimerSystemNotifier.sound(playsSound: false) != UNNotificationSound.default)
        #expect(Bundle.main.url(forResource: "RestSilence", withExtension: "wav") != nil)
    }

    @Test("Total weight has one format, and km/h is not translated on screen")
    func formats() {
        #expect(HistoryText.volume(5932, unit: .kg).contains("5,932 kg"))
        let walk = CardioRecord(date: start, type: "walk", speedKmh: 5, updatedAt: start)
        #expect(HistoryText.cardioDetails(walk, language: .hebrew).contains("5 km/h"))
    }
}
