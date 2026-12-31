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

    @Test("Total weight has one format, and km/h is in the language of the screen")
    func formats() {
        #expect(HistoryText.volume(5932, unit: .kg).contains("5,932 kg"))
        let walk = CardioRecord(date: start, type: "walk", speedKmh: 5, updatedAt: start)
        #expect(HistoryText.cardioDetails(walk, language: .hebrew).contains(LTR.measure("5", unit: "קמ״ש", in: .hebrew)))
        #expect(HistoryText.cardioDetails(walk, language: .english).contains("5 km/h"))
    }
}
