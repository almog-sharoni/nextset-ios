import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// The model of the workout screen on a real (in-memory) store: every action is one store call, the
/// rest timer starts from the store's decision, and nothing lives only in memory.
@MainActor
@Suite("Workout screen model")
struct WorkoutScreenModelTests {
    /// A seeded store with an open "Upper A" workout, settings of its own and a clock the test moves.
    @MainActor
    final class World {
        let scratch: ScratchDefaults
        let settings: SharedSettings
        let time = TestClock()
        let services: AppServices
        let workoutID: UUID

        init() throws {
            scratch = try ScratchDefaults()
            settings = SharedSettings(defaults: scratch.defaults)
            let container = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
            services = AppServices(container: container, settings: settings, clock: time.clock)
            try services.seed.install(examplePlan: true)
            workoutID = try services.workouts.start(planDay: SeedData.PlanID.upperA, now: time.date).id
        }

        /// A model that has read the workout, as the screen does when it appears.
        func model() -> WorkoutScreenModel {
            let model = WorkoutScreenModel(workoutID: workoutID, services: services)
            model.load()
            return model
        }

        /// The workout as the store has it now.
        func stored() throws -> WorkoutRecord {
            try #require(try services.workouts.workout(id: workoutID))
        }

        func storedSet(_ id: UUID) throws -> SetRecord {
            try #require(WorkoutLogic.location(ofSet: id, in: try stored())).set
        }

        /// The id of a set by position.
        func setID(exercise: Int, set: Int) throws -> UUID {
            try stored().orderedExercises[exercise].orderedSets[set].id
        }
    }

    @Test("The model reads an open workout in logging mode, with the library for its names")
    func loads() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        #expect(model.phase == .ready)
        #expect(model.mode == .logging)
        #expect(!model.isEditing)
        let stored = try world.stored()
        #expect(model.workout == stored)
        let first = try #require(model.workout?.orderedExercises.first)
        #expect(model.name(of: first) == "Chest Press Machine")
        #expect(!model.hasEndedElsewhere)
    }

    @Test("A tap on a set with blank values opens the editor and logs nothing")
    func blankSetOpensTheEditor() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let setID = try world.setID(exercise: 0, set: 0)
        #expect(try world.storedSet(setID).weightKg == nil)

        model.toggleDone(setID: setID)
        #expect(model.sheet == .setEditor(setID: setID))
        #expect(try !world.storedSet(setID).isDone)
        #expect(world.services.restTimer.state == nil)
        #expect(model.rirPrompt == nil)
    }

    @Test("One tap logs a filled set in the store, starts the rest the store decided and asks for the RIR")
    func oneTapLogs() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let setID = try world.setID(exercise: 0, set: 0)
        model.setWeight(40, forSet: setID)
        model.setReps(10, forSet: setID)
        #expect(try world.storedSet(setID).weightKg == 40)
        #expect(try world.storedSet(setID).reps == 10)

        world.time.advance(by: 90)
        model.toggleDone(setID: setID)
        #expect(model.sheet == nil)
        let stored = try world.storedSet(setID)
        #expect(stored.completedAt == world.time.date)
        let workout = try world.stored()
        #expect(model.workout == workout)
        // The Chest Press Machine rests 150 seconds.
        let timer = try #require(world.services.restTimer.state)
        #expect(timer.setID == setID)
        #expect(timer.workoutID == world.workoutID)
        #expect(timer.exerciseName == "Chest Press Machine")
        #expect(timer.startDate == world.time.date)
        #expect(timer.duration == 150)
        #expect(model.rirPrompt?.set.id == setID)

        // The answer is saved on the set and the question goes away.
        model.answerRIRPrompt(1.5)
        #expect(try world.storedSet(setID).rir == 1.5)
        #expect(model.rirPrompt == nil)
    }

    @Test("A set that already has a RIR, and a warm-up set, are not asked about")
    func noQuestionWhenNotNeeded() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let first = try world.setID(exercise: 0, set: 0)
        let second = try world.setID(exercise: 0, set: 1)
        for setID in [first, second] {
            model.setWeight(40, forSet: setID)
            model.setReps(10, forSet: setID)
        }
        model.setRIR(2, forSet: first)
        model.toggleDone(setID: first)
        #expect(try world.storedSet(first).isDone)
        #expect(model.rirPrompt == nil)

        model.setType(.warmup, forSet: second)
        model.toggleDone(setID: second)
        #expect(try world.storedSet(second).isDone)
        #expect(model.rirPrompt == nil)
    }

    @Test("A second tap right after logging is ignored; a later tap marks the set not done and clears its rest")
    func tapAgainUndoes() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let setID = try world.setID(exercise: 0, set: 0)
        model.setWeight(40, forSet: setID)
        model.setReps(10, forSet: setID)

        model.toggleDone(setID: setID)
        model.toggleDone(setID: setID)
        #expect(try world.storedSet(setID).isDone, "A double tap does not log and un-log")
        #expect(world.services.restTimer.state != nil)

        try await Task.sleep(for: .milliseconds(Int(WorkoutScreenModel.doubleTapGuard * 1000) + 200))
        model.toggleDone(setID: setID)
        let stored = try world.storedSet(setID)
        #expect(!stored.isDone)
        #expect(stored.weightKg == 40, "The values stay")
        #expect(stored.reps == 10)
        #expect(world.services.restTimer.state == nil)
        #expect(model.rirPrompt == nil)
    }

    @Test("− and + step by the exercise's step in kg and by the pound plate pair in lb, and store kg")
    func steps() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let setID = try world.setID(exercise: 0, set: 0)

        model.stepWeight(up: false, forSet: setID)
        #expect(try world.storedSet(setID).weightKg == nil, "− leaves a blank weight blank")
        model.stepWeight(up: true, forSet: setID)
        #expect(try world.storedSet(setID).weightKg == 2.5)
        model.stepWeight(up: true, forSet: setID)
        #expect(try world.storedSet(setID).weightKg == 5)

        world.settings.weightUnit = .lb
        model.setWeight(Units.kilograms(fromDisplayValue: 90, in: .lb), forSet: setID)
        model.stepWeight(up: true, forSet: setID)
        let stored = try #require(try world.storedSet(setID).weightKg)
        #expect(Units.displayValue(kilograms: stored, in: .lb) == 95)
        model.stepWeight(up: false, forSet: setID)
        model.stepWeight(up: false, forSet: setID)
        let lower = try #require(try world.storedSet(setID).weightKg)
        #expect(Units.displayValue(kilograms: lower, in: .lb) == 85)

        model.stepReps(up: true, forSet: setID)
        #expect(try world.storedSet(setID).reps == 10, "+ on blank reps starts at the bottom of the range")
        model.stepReps(up: true, forSet: setID)
        model.stepReps(up: true, forSet: setID)
        model.stepReps(up: false, forSet: setID)
        #expect(try world.storedSet(setID).reps == 11)
    }

    @Test("A set is added and deleted in the store; the delete can be undone")
    func addAndRemoveSet() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let entry = try #require(try world.stored().orderedExercises.first)
        let last = try #require(entry.orderedSets.last)
        model.setWeight(40, forSet: last.id)
        model.setReps(10, forSet: last.id)

        model.addSet(toEntry: entry.id)
        var sets = try #require(try world.stored().orderedExercises.first).orderedSets
        #expect(sets.count == 4)
        #expect(sets[3].weightKg == 40, "The new set copies the one before it")
        #expect(sets[3].reps == 10)
        #expect(!sets[3].isDone)

        let added = sets[3].id
        model.removeSet(added)
        sets = try #require(try world.stored().orderedExercises.first).orderedSets
        #expect(sets.count == 3)
        #expect(world.services.undo.canUndo)
        _ = try world.services.undo.performUndo(now: world.time.date)
        model.load()
        #expect(model.location(ofSet: added)?.set.weightKg == 40)
        #expect(try world.stored().orderedExercises.first?.orderedSets.count == 4)
    }

    @Test("An exercise added during the workout is not from the plan and leaves the plan as it was")
    func addExerciseKeepsThePlan() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let planBefore = try world.services.plans.plans()

        model.addExercise(SeedData.ExerciseID.gobletSquat)
        let stored = try world.stored()
        #expect(stored.orderedExercises.count == 8)
        let added = try #require(stored.orderedExercises.last)
        #expect(added.exerciseID == SeedData.ExerciseID.gobletSquat)
        #expect(!added.isFromPlan)
        #expect(!added.sets.isEmpty)
        #expect(model.scrollTarget == added.id)
        #expect(try world.services.plans.plans() == planBefore)

        // Removing it again can be undone.
        model.removeExercise(added.id)
        #expect(try world.stored().orderedExercises.count == 7)
        _ = try world.services.undo.performUndo(now: world.time.date)
        #expect(try world.stored().orderedExercises.count == 8)
    }

    @Test("Swapping replaces an exercise that has no done set and keeps the others in place")
    func swap() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let before = try world.stored().orderedExercises
        model.swap(entryID: before[0].id, with: SeedData.ExerciseID.inclineChestPressMachine)
        let after = try world.stored().orderedExercises
        #expect(after.count == 7)
        #expect(after[0].exerciseID == SeedData.ExerciseID.inclineChestPressMachine)
        #expect(after.dropFirst().map(\.exerciseID) == before.dropFirst().map(\.exerciseID))
        #expect(model.scrollTarget == after[0].id)

        model.move(entryID: after[0].id, up: false)
        #expect(try world.stored().orderedExercises[1].exerciseID == SeedData.ExerciseID.inclineChestPressMachine)
        model.move(entryID: after[0].id, up: true)
        model.move(entryID: after[0].id, up: true)
        #expect(try world.stored().orderedExercises[0].exerciseID == SeedData.ExerciseID.inclineChestPressMachine)
    }

    @Test("An action that fails says so and changes nothing, so its sheet stays open")
    func failureIsReported() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let before = try world.stored()
        let entry = try #require(before.orderedExercises.first)

        // An exercise the library does not have.
        #expect(!model.swap(entryID: entry.id, with: UUID()))
        #expect(model.actionFailure != nil)
        #expect(try world.stored() == before)
    }

    @Test("Notes, the machine setting, not feeling well and cardio are written to the store at once")
    func notesAndCardio() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let entry = try #require(try world.stored().orderedExercises.first)

        model.setWorkoutNotes("Slept badly")
        model.setNotes("Elbows in", forEntry: entry.id)
        model.setMachine("Seat 4", forEntry: entry.id)
        model.setNotFeelingWell(true)
        var stored = try world.stored()
        #expect(stored.notes == "Slept badly")
        #expect(stored.notFeelingWell)
        #expect(stored.orderedExercises[0].notes == "Elbows in")
        #expect(stored.orderedExercises[0].machine == "Seat 4")
        model.setMachine("  ", forEntry: entry.id)
        #expect(try world.stored().orderedExercises[0].machine == nil)

        #expect(model.saveCardio(.init(type: CardioType.treadmill.rawValue, minutes: 20, speedKmh: 5.5, inclinePercent: nil), cardioID: nil))
        stored = try world.stored()
        let cardio = try #require(stored.cardio.first)
        #expect(cardio.minutes == 20)
        #expect(cardio.speedKmh == 5.5)
        #expect(cardio.inclinePercent == nil, "A field left empty is not recorded, never 0")
        #expect(model.cardio(cardio.id) == cardio)

        #expect(model.saveCardio(.init(type: CardioType.walk.rawValue, minutes: 30, speedKmh: nil, inclinePercent: nil), cardioID: cardio.id))
        #expect(try world.stored().cardio.first?.minutes == 30)
        #expect(try world.stored().cardio.first?.type == CardioType.walk.rawValue)

        model.removeCardio(cardio.id)
        #expect(try world.stored().cardio.isEmpty)
        _ = try world.services.undo.performUndo(now: world.time.date)
        #expect(try world.stored().cardio.count == 1)
    }

    @Test("Finishing saves the done sets, drops the others, clears the rest timer and keeps the summary")
    func finish() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let setID = try world.setID(exercise: 0, set: 0)
        model.setWeight(40, forSet: setID)
        model.setReps(10, forSet: setID)
        world.time.advance(by: 600)
        model.markDone(setID: setID)
        #expect(world.services.restTimer.state != nil)

        let summary = try model.finishSummary()
        #expect(summary.doneSets.total == 1)
        #expect(summary.notDoneSetCount == 16)
        #expect(summary.volumeKg == 400)
        #expect(summary.duration == 600)
        #expect(WorkoutLogic.hasSomethingToSave(summary, workout: try world.stored()))

        model.finish()
        let finished = try #require(model.finished)
        #expect(finished.summary == summary)
        #expect(finished.workout.isDone)
        let stored = try world.stored()
        #expect(stored.isDone)
        #expect(stored.doneSetCount == 1)
        #expect(stored.notDoneSetCount == 0)
        #expect(try world.services.workouts.openWorkout() == nil)
        #expect(world.services.restTimer.state == nil)
        #expect(model.rirPrompt == nil)
        // The screen that finished the workout shows its own end; it is not "ended elsewhere".
        model.load()
        #expect(model.mode == .logging)
        #expect(!model.hasEndedElsewhere)
    }

    @Test("A finished workout opens in edit mode: no rest timer, no RIR question, and Done keeps it finished")
    func editing() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let logging = world.model()
        let setID = try world.setID(exercise: 0, set: 0)
        logging.setWeight(40, forSet: setID)
        logging.setReps(10, forSet: setID)
        logging.markDone(setID: setID)
        logging.finish()

        let model = world.model()
        #expect(model.mode == .editing)
        #expect(model.isEditing)
        #expect(!model.hasEndedElsewhere)
        let entry = try #require(model.workout?.orderedExercises.first)
        model.addSet(toEntry: entry.id)
        let added = try #require(try world.stored().orderedExercises.first?.orderedSets.last)
        #expect(!added.isDone)
        #expect(try world.stored().notDoneSetCount == 1)

        model.setReps(12, forSet: added.id)
        world.time.advance(by: 3600)
        model.markDone(setID: added.id)
        #expect(try world.storedSet(added.id).isDone)
        #expect(world.services.restTimer.state == nil, "Editing a finished workout never starts a rest")

        model.addSet(toEntry: entry.id)
        #expect(try world.stored().notDoneSetCount == 1)
        #expect(model.finishEditing())
        let stored = try world.stored()
        #expect(stored.isDone)
        #expect(stored.notDoneSetCount == 0, "Done drops the sets that are not marked done")
        #expect(stored.doneSetCount == 2)
        #expect(try world.services.workouts.openWorkout() == nil)
    }

    @Test("Discarding deletes the workout, clears its rest timer and can be undone")
    func discard() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let setID = try world.setID(exercise: 0, set: 0)
        model.setWeight(40, forSet: setID)
        model.setReps(10, forSet: setID)
        model.markDone(setID: setID)
        #expect(world.services.restTimer.state != nil)

        #expect(model.discard())
        #expect(try world.services.workouts.workout(id: world.workoutID) == nil)
        #expect(world.services.restTimer.state == nil)
        // The screen is closing: it is not reported as ended somewhere else and keeps what it showed.
        model.load()
        #expect(!model.hasEndedElsewhere)
        #expect(model.workout != nil)

        _ = try world.services.undo.performUndo(now: world.time.date)
        let restored = try world.stored()
        #expect(restored.isOpen)
        #expect(try world.storedSet(setID).isDone)
    }

    @Test("An open workout that was deleted or finished somewhere else is reported, so the screen can close")
    func endedElsewhere() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        #expect(!model.hasEndedElsewhere)
        try world.services.workouts.discard(world.workoutID, now: world.time.date, undo: world.services.undo)
        model.load()
        #expect(model.phase == .missing)
        #expect(model.hasEndedElsewhere)

        // A model for an id the store does not have.
        let missing = WorkoutScreenModel(workoutID: Sample.id(987_654), services: world.services)
        missing.load()
        #expect(missing.phase == .missing)
        #expect(missing.mode == nil)
        #expect(!missing.hasEndedElsewhere)
    }
}
