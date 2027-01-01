import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// The rest of each exercise on a real store: what the screen, the Lock Screen and the bar are told, and what is still there
/// after the app was closed (docs/DECISIONS.md, D-540 to D-546). The rules themselves are tested in LiftCore.
@MainActor
@Suite("Workout model: every exercise has its own rest")
struct RestPerExerciseModelTests {
    private typealias World = WorkoutModelTests.World

    private func open() throws -> (world: World, model: WorkoutModel) {
        let world = try World()
        try world.fill()
        return (world, world.model())
    }

    /// Goes to an exercise and logs its next set.
    private func log(_ exercise: Int, _ world: World, _ model: WorkoutModel) {
        model.go(to: model.entries[exercise].id)
        model.log(reps: model.dialReps)
    }

    private func left(_ exercise: Int, _ world: World, _ model: WorkoutModel) -> TimeInterval? {
        model.rest(of: model.entries[exercise].id)?.remaining(at: world.time.date)
    }

    @Test("Logging B leaves the rest of A; going back shows its true time, and that one sounds then")
    func ownRest() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        let timer = world.services.restTimer
        let a = model.entries[0].id, b = model.entries[1].id, restOfB = TimeInterval(model.entries[1].restSeconds)
        log(0, world, model)
        let first = try #require(timer.state)
        world.pass(20)
        model.go(to: b)
        // B is free; the rest of A goes on in the Dynamic Island.
        #expect(model.rest == .waiting(seconds: Int(restOfB)))
        #expect(timer.state == first)
        world.pass(20)
        model.log(reps: model.dialReps)
        #expect(model.entryID == b && timer.state?.workoutExerciseID == b)
        #expect(left(0, world, model) == 110 && left(1, world, model) == restOfB)
        let second = try #require(timer.state)
        #expect(RestTimerNextSet.make(for: second, services: world.services)?.exerciseName == model.currentExercise?.name)

        world.pass(10)
        model.go(to: a)
        #expect(model.rest == .running(first) && timer.state == first)
        #expect(first.remaining(at: world.time.date) == 100)
        // Skipped here, and the one of B is still there.
        world.services.restTimer.skip()
        model.load()
        #expect(model.rest == .waiting(seconds: 150))
        model.go(to: b)
        #expect(left(1, world, model) == restOfB - 10 && timer.state?.workoutExerciseID == b)
        model.go(to: a)
        #expect(model.rest == .waiting(seconds: 150), "What was skipped stays skipped")
    }

    @Test("Both rests are there after the app was closed, also when the saved timer is gone; the buttons of the Lock Screen count")
    func restart() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        log(0, world, model)
        world.pass(30)
        log(1, world, model)
        world.pass(5)
        world.services.restTimer.extend(by: 30)
        model.load()
        let rests = model.entries.prefix(2).map { model.rest(of: $0.id) }
        // Only the settings lose their timer.
        world.settings.restTimerState = nil
        world.services.restTimer.restoreAfterLaunch()
        #expect(world.services.restTimer.state == nil)
        var again = world.model()
        #expect(again.entries.prefix(2).map { again.rest(of: $0.id) } == rests)
        let restOfB = try #require(rests[1])
        #expect(world.services.restTimer.state == restOfB && again.rest == .running(restOfB))

        // "Skip" while the app was not running: it only changes the settings.
        RestTimerHeadless.apply(.skip, to: world.settings, now: world.time.date)
        world.services.restTimer.restoreAfterLaunch()
        #expect(world.services.restTimer.state == nil)
        again = world.model()
        #expect(again.rest(of: again.entries[1].id)?.wasSkipped == true)
        #expect(again.rest == .waiting(seconds: again.entries[1].restSeconds))
        #expect(world.services.restTimer.state == nil, "The rest of the other exercise is not on this screen")
        again.go(to: again.entries[0].id)
        #expect(world.services.restTimer.state == rests[0])
    }

    @Test("After the last set of an exercise its rest is shown on the next one, with its first set on the Lock Screen")
    func restBeforeTheNextExercise() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for _ in 0..<3 {
            model.log(reps: model.dialReps)
            world.pass(200)
        }
        world.time.advance(by: -199)
        #expect(model.currentIndex == 1)
        guard case .running(let state) = model.rest else {
            Issue.record("The rest goes on")
            return
        }
        #expect(state.workoutExerciseID == model.entries[0].id && state.remaining(at: world.time.date) == 149)
        let next = try #require(RestTimerNextSet.make(for: state, services: world.services))
        #expect(next.exerciseName == model.currentExercise?.name && next.number == 1)
    }

    @Test("A superset: the Lock Screen names the next set of the round, and nothing rests in the middle of it")
    func superset() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for entry in model.entries.prefix(2) {
            try world.services.workouts.updateExercise(entry.id, in: world.workoutID, now: world.time.date) { $0.supersetGroup = 1 }
        }
        model.load()
        #expect(model.rest == .waiting(seconds: nil) && model.restSetting == nil)
        model.log(reps: model.dialReps)
        #expect(world.services.restTimer.state == nil)
        world.pass(1)
        #expect(model.currentIndex == 1)
        world.pass(3)
        model.log(reps: model.dialReps)
        let rest = try #require(world.services.restTimer.state)
        let next = try #require(RestTimerNextSet.make(for: rest, services: world.services))
        #expect(next.exerciseName == model.exercise(model.entries[0])?.name && next.number == 2)
        world.pass(1)
        #expect(model.currentIndex == 0 && model.rest == .running(rest))
        #expect(model.turns == nil)
    }

    @Test("Did it earlier: one tap keeps the rest that was running and corrects the stored time; nothing of the set is lost")
    func lateLog() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        model.log(reps: model.dialReps)
        let before = try #require(world.services.restTimer.state)
        #expect(model.lateLog == nil)
        world.pass(50)
        model.log(reps: model.dialReps)
        let late = try #require(model.lateLog)
        #expect(late.guess.choice == .keepRest && late.guess.remaining(at: world.time.date) == 100)
        #expect(world.services.restTimer.state?.remaining(at: world.time.date) == 150, "Until then a normal rest runs")
        world.pass(4)
        model.setEnded(.keepRest)
        #expect(model.lateLog == nil)
        #expect(world.services.restTimer.state?.endDate == before.endDate)
        let set = try world.set(0, 1)
        #expect(set.completedAt == before.startDate && set.weightKg == 40 && set.reps == 10)
        // In the window: the moment it was logged after all.
        #expect(model.minutesSinceSet == [0])
        model.setEnded(minutesAgo: 0)
        #expect(try world.set(0, 1).completedAt == before.startDate.addingTimeInterval(50))
        #expect(world.model().rest == model.rest)
        // It goes by itself.
        world.pass(10)
        #expect(model.lateLog == nil)
    }

    @Test("Long after the rest: two minutes ago; the rest is corrected without a sound")
    func longAgo() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        model.log(reps: model.dialReps)
        world.pass(150 + 170)
        #expect(model.waitingSet?.next.number == 2)
        world.services.restTimer.checkForEnd()
        model.log(reps: model.dialReps)
        #expect(model.waitingSet == nil)
        #expect(model.lateLog?.guess.choice == .minutesAgo(2))
        model.setEnded(.minutesAgo(3))
        #expect(world.services.restTimer.state == nil && model.rest == .waiting(seconds: 150), "Over, and not announced")
        model.setEnded(minutesAgo: 2)
        #expect(world.services.restTimer.state?.remaining(at: world.time.date) == 30)
    }

    @Test("A, B, A: from then on in turns, each with its own rest; it is said once and can be stopped")
    func turns() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        let a = model.entries[0].id, b = model.entries[1].id
        log(0, world, model)
        world.pass(60)
        log(1, world, model)
        world.pass(60)
        #expect(model.turns == nil)
        log(0, world, model)
        #expect(model.newTurns != nil && model.turns?.partner(of: a) == b)
        #expect(model.turnsPartnerName(of: a) == model.exercise(model.entries[1])?.name)
        #expect(world.services.restTimer.state?.workoutExerciseID == b, "The rest of the one that is next")
        #expect(model.entryID == b)
        world.pass(3)
        model.log(reps: model.dialReps)
        #expect(model.newTurns == nil && model.turns != nil)
        #expect(model.entryID == a && world.services.restTimer.state?.workoutExerciseID == a)

        // Closed and opened: still in turns, not said again.
        let again = world.model()
        #expect(again.turns == model.turns && again.newTurns == nil)
        again.stopTurns()
        #expect(again.turns == nil && world.model().turns == nil)
        let plan = try #require(try world.services.plans.planDay(id: SeedData.PlanID.upperA))
        #expect(plan.items.allSatisfy { $0.supersetGroup == nil })
        #expect(try world.stored().exercises.allSatisfy { $0.supersetGroup == nil })
    }

    @Test("Undo of the set that made it so ends taking turns")
    func undoTurns() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for exercise in [0, 1] {
            log(exercise, world, model)
            world.pass(60)
        }
        log(0, world, model)
        world.pass(10)
        #expect(model.turns != nil)
        model.undo()
        #expect(model.turns == nil && model.currentIndex == 0)
        #expect(world.services.restTimer.state?.workoutExerciseID == model.entries[0].id, "The rest of its first set is still running")
        #expect(world.services.restTimer.state?.remaining(at: world.time.date) == 20)
    }

    @Test("Only now: the running rest changes at once; too short is over without a sound; more lets it run again")
    func onlyNow() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        model.log(reps: model.dialReps)
        world.pass(60)
        let setting = try #require(model.restSetting)
        #expect(setting.seconds == 150 && setting.exerciseName == "Chest Press Machine" && setting.rest != nil)
        model.changeRest(by: 15, afterSet: setting.setID, always: false)
        #expect(world.services.restTimer.state?.remaining(at: world.time.date) == 105)
        model.setRest(60, afterSet: setting.setID, always: false)
        #expect(world.services.restTimer.state == nil && model.rest == .waiting(seconds: 150))
        #expect(model.restSetting(afterSet: setting.setID)?.seconds == 60)
        model.changeRest(by: 15, afterSet: setting.setID, always: false)
        #expect(world.services.restTimer.state?.remaining(at: world.time.date) == 15)
        #expect(try world.stored().orderedExercises[0].restSeconds == 150)
        #expect(world.services.undo.pending == nil)

        // Before the set: the rest it will start.
        world.pass(20)
        world.services.restTimer.clear()
        let next = try #require(model.restSetting)
        #expect(next.setID == model.currentSet?.id && next.rest == nil)
        model.setRest(90, afterSet: next.setID, always: false)
        #expect(model.rest == .waiting(seconds: 90))
        model.log(reps: model.dialReps)
        #expect(world.services.restTimer.state?.duration == 90)
    }

    @Test("Always: the exercise, today and the plans in one write; Undo puts all of it back, the running rest too")
    func always() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        let entry = model.entries[0], services = world.services
        func items() throws -> [PlanItemRecord] {
            try services.plans.plans().flatMap(\.days).flatMap(\.items).filter { $0.exerciseID == entry.exerciseID }
        }
        let item = try #require(try services.plans.planDay(id: SeedData.PlanID.upperA)?.items.first { $0.exerciseID == entry.exerciseID })
        try services.plans.updateItem(item.id, now: world.time.date) { $0.restSecondsOverride = 200 }
        let exercise = try #require(try services.exercises.exercise(id: entry.exerciseID)), overrides = try items().map(\.restSecondsOverride)
        model.log(reps: model.dialReps)
        world.pass(30)
        let set = try #require(model.restSetting).setID
        model.setRest(240, afterSet: set, always: true)
        #expect(services.restTimer.state?.remaining(at: world.time.date) == 210)
        #expect(try services.exercises.exercise(id: entry.exerciseID)?.restSeconds == 240)
        #expect(try items().allSatisfy { $0.restSecondsOverride == nil })
        #expect(try world.stored().orderedExercises.map(\.restSeconds) == [240] + model.entries.dropFirst().map(\.restSeconds))
        #expect(services.undo.pending?.kind == .restTime)
        // The next set of today has it too.
        #expect(model.restSetting(afterSet: model.entries[0].orderedSets[1].id)?.seconds == 240)

        try services.undo.performUndo(now: world.time.date)
        model.load()
        #expect(try services.exercises.exercise(id: entry.exerciseID)?.restSeconds == exercise.restSeconds)
        #expect(try items().map(\.restSecondsOverride) == overrides && overrides.contains(200))
        #expect(try world.stored().orderedExercises[0].restSeconds == 150)
        #expect(services.restTimer.state?.remaining(at: world.time.date) == 120)
        #expect(try world.stored().doneSetCount == 1)
    }

    @Test("Always, undone after the workout was finished: the exercise is as before, the finished workout stays as it is")
    func alwaysUndoneLater() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        let services = world.services, exerciseID = model.entries[0].exerciseID
        model.log(reps: model.dialReps)
        let set = try #require(model.restSetting).setID
        model.setRest(90, afterSet: set, always: true)
        try services.workouts.finish(world.workoutID, now: world.time.date)
        let finished = try world.stored()
        try services.undo.performUndo(now: world.time.date)
        #expect(try services.exercises.exercise(id: exerciseID)?.restSeconds == 150)
        #expect(try world.stored() == finished)
    }

    @Test("A set that is opened again or deleted takes its rest with it; Undo brings it back")
    func notDone() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        model.log(reps: model.dialReps)
        world.pass(10)
        let rest = try #require(world.services.restTimer.state)
        model.reopen(try #require(rest.setID))
        #expect(world.services.restTimer.state == nil && model.rest == .waiting(seconds: 150))
        model.undo()
        #expect(world.services.restTimer.state == rest)
    }

    @Test("A rest that belongs to no set is left alone")
    func foreignRest() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        world.services.restTimer.start(seconds: 90, exerciseName: "Squat", workoutID: world.workoutID)
        let rest = try #require(world.services.restTimer.state)
        model.load()
        #expect(world.services.restTimer.state == rest && model.rest == .running(rest))
    }

    @Test("The order in which the workout began is kept with a move by hand")
    func startOrder() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        let before = model.entries.map(\.id)
        model.move(before[0], up: false)
        #expect(model.entries.map(\.id) != before)
        #expect(model.log.startOrder == before)
        #expect(try world.services.workouts.log(of: world.workoutID).startOrder == before)
    }
}
