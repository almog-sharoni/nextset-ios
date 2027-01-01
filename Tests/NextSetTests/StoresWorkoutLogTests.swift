import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// The open question and the undo steps, saved with the open workout (docs/DESIGN.md 5.2–5.4).
@MainActor
@Suite("Stores: question and undo steps of the open workout")
struct StoresWorkoutLogTests {
    private func start() throws -> (world: StoreWorld, open: WorkoutRecord, sets: [UUID]) {
        let world = try StoreWorld()
        let open = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: Sample.time(0), idGenerator: IDSource().next)
        return (world, open, open.orderedExercises[0].orderedSets.map(\.id))
    }

    @Test("Question and steps come back after a restart, and Undo goes on from there")
    func restart() throws {
        let (world, open, sets) = try start()
        let rest = RestTimerState.start(duration: 90, now: Sample.time(10))
        #expect(try world.workouts.log(of: open.id) == WorkoutLog())
        let first = try world.workouts.logSet(sets[0], in: open.id, rest: nil, now: Sample.time(60))
        #expect(first.restDecision.startsTimer)
        try world.workouts.answerQuestion(2, in: open.id, rest: rest, now: Sample.time(70))
        let second = try world.workouts.logSet(sets[1], in: open.id, rest: rest, now: Sample.time(200))
        #expect(second.logged.log.questionSetID == sets[1])

        // A new context reads what is on disk: the app was closed.
        let reopened = WorkoutStore(context: ModelContext(world.store.container))
        let saved = try reopened.log(of: open.id)
        #expect(saved == second.logged.log)
        #expect(saved.steps.map(\.kind) == [.logged, .answered, .logged])

        let undone = try reopened.undoLastStep(in: open.id, now: Sample.time(210))
        #expect(undone.undone?.step.setID == sets[1])
        #expect(undone.undone?.rest == rest)
        #expect(undone.logged.log.questionSetID == nil)
        #expect(try reopened.undoLastStep(in: open.id, now: Sample.time(211)).undone?.step.kind == .answered)
        #expect(try reopened.undoLastStep(in: open.id, now: Sample.time(212)).undone?.step.kind == .logged)
        #expect(try reopened.undoLastStep(in: open.id, now: Sample.time(213)).undone == nil)
        #expect(try reopened.workout(id: open.id)?.doneSetCount == 0)
    }

    @Test("Skip, change, not done and delete are saved and can be taken back")
    func steps() throws {
        let (world, open, sets) = try start()
        let workouts = world.workouts
        try workouts.logSet(sets[0], in: open.id, rest: nil, now: Sample.time(60))
        #expect(try workouts.answerQuestion(nil, in: open.id, rest: nil, now: Sample.time(65)).workout.unansweredSets.map(\.id) == [sets[0]])
        try workouts.changeLoggedSet(sets[0], in: open.id, rest: nil, now: Sample.time(70)) {
            $0.weightKg = 40
            $0.reps = 9
            $0.rir = 1.5
        }
        try workouts.reopenSet(sets[0], in: open.id, rest: nil, now: Sample.time(80))
        let deleted = try workouts.deleteSet(sets[0], in: open.id, rest: nil, now: Sample.time(90))
        #expect(!deleted.workout.exercises.flatMap(\.sets).contains { $0.id == sets[0] })
        #expect(world.undo.pending == nil, "Undo stands above the chips, not in the message")

        try workouts.undoLastStep(in: open.id, now: Sample.time(100))
        let back = try workouts.undoLastStep(in: open.id, now: Sample.time(101)).logged
        let set = try #require(back.workout.exercises.flatMap(\.sets).first { $0.id == sets[0] })
        #expect(set.isDone && set.weightKg == 40 && set.reps == 9 && set.rir == 1.5)
        #expect(try workouts.workout(id: open.id) == back.workout, "What is returned is what is stored")
    }

    @Test("\"Start now\" and a corrected time are saved as steps, and Undo after a restart gives the same rest back")
    func startNowAndTime() throws {
        let (world, open, sets) = try start()
        let workouts = world.workouts, entry = open.orderedExercises[0].id
        func rest(_ seconds: TimeInterval) throws -> RestTimerState? { try workouts.logged(open.id).rest(of: entry, now: Sample.time(seconds)) }
        try workouts.logSet(sets[0], in: open.id, rest: nil, reps: 9, now: Sample.time(60))
        let first = try #require(try rest(60))
        try workouts.endRest(afterSet: sets[0], in: open.id, now: Sample.time(90))
        #expect(try rest(91)?.wasSkipped == true)
        try workouts.logSet(sets[1], in: open.id, rest: nil, now: Sample.time(95))
        let second = try #require(try rest(95))
        try workouts.setEnded(.keepRest, in: open.id, rest: second, now: Sample.time(97))
        #expect(try rest(97)?.endDate == first.endDate)
        #expect(try workouts.logged(open.id).workout.set(sets[1])?.completedAt == Sample.time(60))

        let reopened = WorkoutStore(context: ModelContext(world.store.container))
        #expect(try reopened.log(of: open.id).steps.map(\.kind) == [.logged, .restEnded, .logged, .timed])
        let time = try reopened.undoLastStep(in: open.id, now: Sample.time(98))
        #expect(time.undone?.step.kind == .timed && time.undone?.rest == second)
        #expect(time.logged.workout.set(sets[1])?.completedAt == Sample.time(95))
        #expect(time.logged.rest(of: entry, now: Sample.time(98)) == second)
        #expect(try reopened.undoLastStep(in: open.id, now: Sample.time(99)).undone?.step.setID == sets[1])
        let back = try reopened.undoLastStep(in: open.id, now: Sample.time(100))
        #expect(back.undone?.step.kind == .restEnded)
        #expect(back.logged.rest(of: entry, now: Sample.time(100)) == first)
        #expect(back.logged.workout.set(sets[0])?.reps == 9 && back.logged.workout.set(sets[0])?.isDone == true)
    }

    @Test("Other edits keep the log; finishing removes it; a backup never has it")
    func lifetime() throws {
        let (world, open, sets) = try start()
        try world.workouts.logSet(sets[0], in: open.id, rest: nil, now: Sample.time(60))
        try world.workouts.setReps(7, forSet: sets[1], in: open.id, now: Sample.time(65))
        #expect(try world.workouts.log(of: open.id).questionSetID == sets[0])

        let export = try BackupStore(context: world.store.context).exportData(now: Sample.time(70))
        let text = String(decoding: export, as: UTF8.self)
        #expect(!text.contains("questionSetID") && !text.contains("logData"))

        try world.workouts.finish(open.id, now: Sample.time(600))
        #expect(try world.workouts.log(of: open.id) == WorkoutLog())
        #expect(try world.workouts.workout(id: open.id)?.doneSetCount == 1)
    }

    @Test("The order after an exercise was logged early is stored, comes back in a backup, and Undo after a restart restores the old one")
    func order() throws {
        let (world, open, _) = try start()
        let ids = open.orderedExercises.map(\.id)
        let set = open.orderedExercises[3].orderedSets[0].id
        let logged = try world.workouts.logSet(set, in: open.id, rest: nil, now: Sample.time(60)).logged
        let moved: [UUID] = [ids[3], ids[0], ids[1], ids[2]] + ids[4...]
        #expect(logged.workout.orderedExercises.map(\.id) == moved)
        #expect(logged.log.steps.last?.move?.skippedIDs == Array(ids[..<3]))
        #expect(try world.workouts.workout(id: open.id) == logged.workout)

        let export = try BackupStore(context: world.store.context).exportData(now: Sample.time(70))
        let other = try TestStore()
        try BackupStore(context: other.context).restore(BackupCoder.decode(export))
        #expect(try WorkoutStore(context: other.context).workout(id: open.id)?.orderedExercises.map(\.id) == moved)

        let reopened = WorkoutStore(context: ModelContext(world.store.container))
        let undone = try reopened.undoLastStep(in: open.id, now: Sample.time(80))
        #expect(undone.undone?.movedBack == true)
        #expect(try reopened.workout(id: open.id)?.orderedExercises.map(\.id) == ids)
        #expect(try world.upperA().orderedItems.map(\.exerciseID) == open.orderedExercises.map(\.exerciseID))

        // A past workout keeps its order when a set is ticked later.
        try reopened.logSet(set, in: open.id, rest: nil, now: Sample.time(90))
        try reopened.markSetDone(open.orderedExercises[0].orderedSets[0].id, in: open.id, now: Sample.time(95))
        let finished = try reopened.finish(open.id, now: Sample.time(600)).workout
        #expect(finished.orderedExercises.map(\.id) == [ids[3], ids[0]])
        try reopened.markSetUndone(open.orderedExercises[3].orderedSets[0].id, in: open.id, now: Sample.time(700))
        try reopened.markSetUndone(open.orderedExercises[0].orderedSets[0].id, in: open.id, now: Sample.time(700))
        try reopened.markSetDone(open.orderedExercises[0].orderedSets[0].id, in: open.id, now: Sample.time(710))
        #expect(try reopened.workout(id: open.id)?.orderedExercises.map(\.id) == [ids[3], ids[0]])
    }

    @Test("A log that cannot be read is an empty one: the workout still opens")
    func unreadable() throws {
        let (world, open, sets) = try start()
        try world.workouts.logSet(sets[0], in: open.id, rest: nil, now: Sample.time(60))
        let model = try #require(try world.store.records.model(Workout.self, uuid: open.id))
        model.logData = Data("{".utf8)
        try world.store.context.save()
        #expect(try world.workouts.log(of: open.id) == WorkoutLog())
        #expect(try world.workouts.undoLastStep(in: open.id).undone == nil)
        #expect(try world.workouts.workout(id: open.id)?.doneSetCount == 1)
    }
}
