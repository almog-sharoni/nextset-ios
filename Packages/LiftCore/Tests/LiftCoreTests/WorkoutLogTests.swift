import Foundation
import Testing
@testable import LiftCore

/// Logging with a question and Undo step by step (docs/DESIGN.md 5.2–5.4).
@Suite("Session: question, undo steps and sets without an answer")
struct WorkoutLogTests {
    private typealias F = RestFixtures

    /// Two exercises with three sets of 45 kg × 11.
    private func start(types: [SetType] = [.working, .working, .working]) -> LoggedWorkout {
        var workout = F.workout([F.exercise(1, rest: 150, types: types), F.exercise(2, rest: 90, types: types)])
        for index in workout.exercises.indices {
            for set in workout.exercises[index].sets.indices {
                workout.exercises[index].sets[set].weightKg = 45
                workout.exercises[index].sets[set].reps = 11
            }
        }
        return LoggedWorkout(workout: workout, log: WorkoutLog())
    }

    private func time(_ seconds: Double) -> Date { Fixed.time(seconds) }
    private func rest(_ start: Double) -> RestTimerState { .start(duration: 150, now: time(start)) }
    private func set(_ exercise: Int, _ number: Int, in logged: LoggedWorkout) -> SetRecord? {
        logged.workout.exercises.flatMap(\.sets).first { $0.id == F.setID(exercise, number) }
    }
    private func log(_ exercise: Int, _ number: Int, _ logged: LoggedWorkout, rest: RestTimerState? = nil, at seconds: Double = 60) -> LoggedWorkout {
        WorkoutEditor.logSet(F.setID(exercise, number), in: logged, rest: rest, now: time(seconds)).logged
    }

    @Test func loggingAsksAndStartsTheRest() {
        let result = WorkoutEditor.logSet(F.setID(1, 1), in: start(), rest: nil, now: time(60))
        #expect(set(1, 1, in: result.logged)?.completedAt == time(60))
        #expect(result.logged.log.questionSetID == F.setID(1, 1))
        #expect(result.logged.log.question(in: result.logged.workout)?.reps == 11)
        #expect(result.restDecision == .start(seconds: 150))
        #expect(result.logged.log.lastStep(in: result.logged.workout)?.kind == .logged)
    }

    @Test func aSecondTapOnADoneSetIsNoStep() {
        let once = log(1, 1, start())
        let twice = WorkoutEditor.logSet(F.setID(1, 1), in: once, rest: nil, now: time(61))
        #expect(twice.logged == once)
        #expect(twice.restDecision == .noRest)
    }

    @Test func theRepsOfTheDialAreWrittenInTheSameStep() throws {
        let ready = start()
        let logged = WorkoutEditor.logSet(F.setID(1, 1), in: ready, rest: nil, reps: 9, now: time(60)).logged
        #expect(set(1, 1, in: logged)?.reps == 9 && set(1, 1, in: logged)?.isDone == true)
        #expect(set(1, 2, in: logged) == set(1, 2, in: ready), "The next set keeps its plan")
        #expect(logged.log.steps.count == 1)
        // A set that is done already keeps its number.
        #expect(WorkoutEditor.logSet(F.setID(1, 1), in: logged, rest: nil, reps: 5, now: time(61)).logged == logged)

        let undone = try #require(WorkoutEditor.undoLastStep(in: logged, now: time(70)))
        let reopened = try #require(set(1, 1, in: undone.logged))
        #expect(!reopened.isDone && reopened.reps == 11, "One Undo brings the set and its plan back")
        #expect(undone.logged.log == WorkoutLog())
    }

    @Test func theLastLoggedSetFollowsTheOrderOfLogging() {
        #expect(start().lastLoggedSet == nil)
        let logged = log(1, 1, log(2, 1, start(), at: 200), at: 60)
        #expect(logged.lastLoggedSet?.id == F.setID(1, 1))
    }

    @Test func warmUpsAskNothing() {
        let logged = log(1, 1, start(types: [.warmup, .working]))
        #expect(logged.log.questionSetID == nil)
        #expect(logged.log.steps.count == 1)
    }

    @Test(arguments: [(SetType.working, true), (.drop, true), (.warmup, false), (.failure, false)])
    func whichSetsAreAskedAbout(type: SetType, isAsked: Bool) {
        let ready = start(types: [type, .working, .working])
        let logged = log(1, 1, ready)
        #expect((logged.log.questionSetID == F.setID(1, 1)) == isAsked)
        #expect(logged.workout.unansweredSets.map(\.id) == (isAsked ? [F.setID(1, 1)] : []))
        let none = WorkoutEditor.logSet(F.setID(1, 1), in: ready, rest: nil, reps: 0, now: time(60)).logged
        #expect(none.log.questionSetID == nil && none.workout.unansweredSets.isEmpty, "0 reps")
    }

    @Test func aSetThatIsNotAskedAboutClosesTheQuestionBeforeIt() throws {
        let logged = log(1, 2, log(1, 1, start(types: [.working, .failure, .working])), at: 200)
        #expect(logged.log.questionSetID == nil)
        let undone = try #require(WorkoutEditor.undoLastStep(in: logged, now: time(210)))
        #expect(undone.logged.log.questionSetID == F.setID(1, 1))
    }

    @Test func aSetThatIsDoneAgainHasNoAnswerYet() throws {
        let answered = WorkoutEditor.answerQuestion(2, in: log(1, 1, start()), rest: nil, now: time(65))
        let open = WorkoutEditor.reopenSet(F.setID(1, 1), in: answered, rest: nil, now: time(70))
        #expect(set(1, 1, in: open)?.rir == 2, "kept for Undo")
        for reps in [nil, 6, 0] {
            let again = WorkoutEditor.logSet(F.setID(1, 1), in: open, rest: nil, reps: reps, now: time(80)).logged
            #expect(set(1, 1, in: again)?.rir == nil)
            #expect((again.log.questionSetID == F.setID(1, 1)) == (reps != 0))
            let back = try #require(WorkoutEditor.undoLastStep(in: again, now: time(90))).logged
            #expect(set(1, 1, in: back)?.rir == 2)
            let first = try #require(WorkoutEditor.undoLastStep(in: back, now: time(91))).logged
            #expect(set(1, 1, in: first)?.rir == 2 && set(1, 1, in: first)?.isDone == true)
        }
    }

    @Test func aCorrectionToZeroTakesTheQuestionAndItsAnswer() throws {
        let logged = log(1, 1, start())
        let zero: (inout SetRecord) -> Void = { $0.reps = 0; $0.rir = nil }
        let open = WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: logged, rest: nil, now: time(70), zero)
        #expect(open.log.questionSetID == nil && open.workout.unansweredSets.isEmpty)
        #expect(try #require(WorkoutEditor.undoLastStep(in: open, now: time(80))).logged.log.questionSetID == F.setID(1, 1))

        let answered = WorkoutEditor.answerQuestion(2, in: logged, rest: nil, now: time(65))
        let gone = WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: answered, rest: nil, now: time(70), zero)
        #expect(set(1, 1, in: gone)?.rir == nil && gone.log.questionSetID == nil)
        let back = try #require(WorkoutEditor.undoLastStep(in: gone, now: time(80))).logged
        #expect(set(1, 1, in: back)?.rir == 2 && set(1, 1, in: back)?.reps == 11 && back.log.questionSetID == nil)
    }

    @Test func zeroByMistakeIsAskedAboutAfterTheCorrection() throws {
        let logged = WorkoutEditor.logSet(F.setID(1, 1), in: start(), rest: nil, reps: 0, now: time(60)).logged
        let corrected = WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: logged, rest: nil, now: time(70)) { $0.reps = 8 }
        #expect(corrected.log.questionSetID == F.setID(1, 1))
        let undone = try #require(WorkoutEditor.undoLastStep(in: corrected, now: time(80))).logged
        #expect(undone.log == logged.log && set(1, 1, in: undone)?.reps == 0)
        // Not for an older set, and not again for one whose question was closed.
        let older = log(1, 2, logged, at: 200)
        let next = WorkoutEditor.answerQuestion(1, in: older, rest: nil, now: time(210))
        #expect(WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: next, rest: nil, now: time(220)) { $0.reps = 8 }.log.questionSetID == nil)
        let skipped = WorkoutEditor.answerQuestion(nil, in: log(1, 1, start()), rest: nil, now: time(70))
        #expect(WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: skipped, rest: nil, now: time(80)) { $0.reps = 8 }.log.questionSetID == nil)
    }

    @Test func undoTakesTheAnswerFirstAndThenTheSet() throws {
        let earlier = rest(10)
        let ready = start()
        let logged = log(1, 1, ready, rest: earlier)
        let answered = WorkoutEditor.answerQuestion(2, in: logged, rest: rest(60), now: time(70))
        #expect(set(1, 1, in: answered)?.rir == 2)
        #expect(answered.log.questionSetID == nil)

        let first = try #require(WorkoutEditor.undoLastStep(in: answered, now: time(80)))
        #expect(first.undone.step.kind == .answered)
        #expect(!first.undone.changesRest)
        #expect(set(1, 1, in: first.logged)?.isDone == true, "The set stays")
        #expect(set(1, 1, in: first.logged)?.rir == nil)
        #expect(first.logged.log.questionSetID == F.setID(1, 1), "The question returns")

        let second = try #require(WorkoutEditor.undoLastStep(in: first.logged, now: time(90)))
        #expect(second.undone.step.kind == .logged)
        #expect(second.undone.changesRest)
        #expect(second.undone.rest == earlier, "The earlier rest comes back")
        let reopened = try #require(set(1, 1, in: second.logged))
        #expect(!reopened.isDone && reopened.weightKg == 45 && reopened.reps == 11)
        #expect(second.logged.log == WorkoutLog())
        #expect(WorkoutEditor.undoLastStep(in: second.logged, now: time(95)) == nil)
    }

    @Test func aSkippedQuestionReturnsToo() throws {
        let skipped = WorkoutEditor.answerQuestion(nil, in: log(1, 1, start()), rest: nil, now: time(70))
        #expect(skipped.log.questionSetID == nil)
        #expect(set(1, 1, in: skipped)?.rir == nil)
        let undone = try #require(WorkoutEditor.undoLastStep(in: skipped, now: time(80)))
        #expect(undone.undone.step.kind == .skipped)
        #expect(undone.logged.log.questionSetID == F.setID(1, 1))
    }

    @Test func undoOfASetBringsTheQuestionBeforeItBack() throws {
        let second = log(1, 2, log(1, 1, start()), at: 200)
        #expect(second.log.questionSetID == F.setID(1, 2), "The next set takes the question over")
        #expect(second.workout.unansweredSets.map(\.number) == [1, 2])
        let undone = try #require(WorkoutEditor.undoLastStep(in: second, now: time(210)))
        #expect(undone.logged.log.questionSetID == F.setID(1, 1))
        #expect(set(1, 2, in: undone.logged)?.isDone == false)
        #expect(set(1, 1, in: undone.logged)?.isDone == true)
    }

    @Test func undoLeavesOtherSetsAlone() throws {
        var logged = log(1, 1, start())
        logged.workout = WorkoutEditor.updateSet(F.setID(1, 2), in: logged.workout, now: time(70)) { $0.weightKg = 47.5 }
        let undone = try #require(WorkoutEditor.undoLastStep(in: logged, now: time(80)))
        #expect(set(1, 2, in: undone.logged)?.weightKg == 47.5)
    }

    @Test func changeASetIsOneStep() throws {
        let logged = WorkoutEditor.answerQuestion(1, in: log(1, 1, start()), rest: nil, now: time(65))
        let changed = WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: logged, rest: nil, now: time(70)) {
            $0.weightKg = 40
            $0.reps = 12
            $0.rir = 1.5
            $0.type = .drop
        }
        #expect(set(1, 1, in: changed)?.weightKg == 40)
        #expect(set(1, 1, in: changed)?.isDone == true)
        let undone = try #require(WorkoutEditor.undoLastStep(in: changed, now: time(80)))
        let back = try #require(set(1, 1, in: undone.logged))
        #expect(back.weightKg == 45 && back.reps == 11 && back.rir == 1 && back.type == .working && back.completedAt == time(60))
        #expect(WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: logged, rest: nil, now: time(90)) { _ in } == logged, "Nothing changed: no step")
    }

    @Test func anAnswerGivenInChangeASetClosesTheQuestion() throws {
        let logged = log(1, 1, start())
        let changed = WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: logged, rest: nil, now: time(70)) { $0.rir = 3 }
        #expect(changed.log.questionSetID == nil)
        let other = WorkoutEditor.changeLoggedSet(F.setID(1, 1), in: logged, rest: nil, now: time(70)) { $0.reps = 9 }
        #expect(other.log.questionSetID == F.setID(1, 1), "Still without an answer")
        let undone = try #require(WorkoutEditor.undoLastStep(in: changed, now: time(80)))
        #expect(undone.logged.log.questionSetID == F.setID(1, 1))
    }

    @Test func notDoneAndDeleteAreSteps() throws {
        let logged = log(1, 1, start())
        let reopened = WorkoutEditor.reopenSet(F.setID(1, 1), in: logged, rest: nil, now: time(70))
        #expect(reopened.log.questionSetID == nil)
        #expect(set(1, 1, in: reopened)?.isDone == false)
        let back = try #require(WorkoutEditor.undoLastStep(in: reopened, now: time(80)))
        #expect(set(1, 1, in: back.logged)?.completedAt == time(60))
        #expect(back.logged.log.questionSetID == F.setID(1, 1))

        let deleted = WorkoutEditor.deleteSet(F.setID(1, 1), in: logged, rest: nil, now: time(70))
        #expect(set(1, 1, in: deleted) == nil)
        #expect(deleted.log.lastStep(in: deleted.workout)?.kind == .deleted)
        let restored = try #require(WorkoutEditor.undoLastStep(in: deleted, now: time(80)))
        let returned = try #require(set(1, 1, in: restored.logged))
        #expect(returned.order == 0 && returned.isDone && returned.reps == 11)
    }

    @Test func aDeletedSetReturnsEvenWithoutItsExercise() throws {
        var deleted = WorkoutEditor.deleteSet(F.setID(1, 1), in: log(1, 1, start()), rest: nil, now: time(70))
        deleted.workout = WorkoutEditor.removeExercise(deleted.workout.exercises[0].id, from: deleted.workout, now: time(75))
        let restored = try #require(WorkoutEditor.undoLastStep(in: deleted, now: time(80)))
        #expect(set(1, 1, in: restored.logged)?.reps == 11, "A logged set is never lost")
    }

    @Test func stepsOfAnExerciseThatWasTakenOutAreSkipped() throws {
        var logged = log(2, 1, log(1, 1, start()), at: 200)
        logged.workout = WorkoutEditor.removeExercise(logged.workout.exercises[1].id, from: logged.workout, now: time(210))
        #expect(logged.log.question(in: logged.workout) == nil)
        #expect(logged.log.lastStep(in: logged.workout)?.setID == F.setID(1, 1))
        let undone = try #require(WorkoutEditor.undoLastStep(in: logged, now: time(220)))
        #expect(undone.undone.step.setID == F.setID(1, 1))
    }

    @Test func tenStepsAreKept() {
        var logged = start()
        for round in 0..<8 {
            logged = log(1, 1, logged, at: Double(round * 10))
            logged = WorkoutEditor.reopenSet(F.setID(1, 1), in: logged, rest: nil, now: time(Double(round * 10 + 5)))
        }
        #expect(logged.log.steps.count == WorkoutLog.maximumSteps)
        var count = 0
        while let undone = WorkoutEditor.undoLastStep(in: logged, now: time(500)) {
            logged = undone.logged
            count += 1
        }
        #expect(count == 10)
    }

    @Test func theLogSurvivesARestart() throws {
        let logged = WorkoutEditor.answerQuestion(2, in: log(1, 1, start(), rest: rest(10)), rest: rest(60), now: time(70))
        let data = try JSONEncoder().encode(logged.log)
        #expect(try JSONDecoder().decode(WorkoutLog.self, from: data) == logged.log)
    }

    @Test func setsWithoutAnAnswer() {
        var logged = log(1, 2, log(1, 1, start(types: [.warmup, .working, .failure])), at: 100)
        logged = log(1, 3, logged, at: 200)
        logged = WorkoutEditor.answerQuestion(0, in: logged, rest: nil, now: time(210))
        let sets = logged.workout.unansweredSets
        #expect(sets.map(\.set.id) == [F.setID(1, 2)], "No warm-up, no answered and no open set")
        #expect(sets.first?.number == 1, "Warm-ups are not counted")
    }
}
