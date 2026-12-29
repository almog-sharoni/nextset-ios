import Foundation
import Testing
@testable import LiftCore

/// A logged workout for the finish tests.
private enum FinishKit {
    static let historyID = Fixed.uuid(8401)
    /// Chest press a week ago: 40 kg × 12 / 11 / 10.
    static let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10], id: historyID)]

    /// One hour after the start.
    static let end = Fixed.time(3_600)

    /// The standard workout (chest press, lat pulldown, cable crunch) part-way logged:
    ///
    /// - chest press: 42.5 × 10 done, 40 × 11 done, the third set (40 × 10) not done;
    /// - lat pulldown: 50 × 10 done, the second set blank and not done;
    /// - cable crunch: nothing done (two blank sets).
    static func logged() -> WorkoutRecord {
        var workout = SessionKit.start(history: history)
        let chest = workout.exercises[0].orderedSets
        let lat = workout.exercises[1].orderedSets
        workout = WorkoutEditor.updateSet(chest[0].id, in: workout, now: SessionKit.later) {
            $0.weightKg = 42.5
            $0.reps = 10
            $0.rir = 2
        }
        workout = WorkoutEditor.markSetDone(chest[0].id, in: workout, now: SessionKit.later).workout
        workout = WorkoutEditor.markSetDone(chest[1].id, in: workout, now: SessionKit.later).workout
        workout = WorkoutEditor.updateSet(lat[0].id, in: workout, now: SessionKit.later) {
            $0.weightKg = 50
            $0.reps = 10
        }
        workout = WorkoutEditor.markSetDone(lat[0].id, in: workout, now: SessionKit.evenLater).workout
        return workout
    }

    static func summary(_ workout: WorkoutRecord, history: [WorkoutRecord] = history, now: Date = end) -> FinishSummary {
        WorkoutFinisher.summary(of: workout, exercises: SessionKit.library, history: history, now: now)
    }
}

// MARK: - Finish

@Suite("Session: finishing a workout")
struct SessionFinishTests {
    @Test("the workout becomes done and ends now")
    func statusAndEnd() {
        let result = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end)
        #expect(result.workout.status == .done)
        #expect(result.workout.endedAt == FinishKit.end)
        #expect(result.workout.updatedAt == FinishKit.end)
        #expect(result.workout.duration == 3_600)
        #expect(result.workout.startedAt == SessionKit.now)
    }

    @Test("sets that are not marked done are removed and counted")
    func dropsNotDoneSets() {
        let workout = FinishKit.logged()
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        // Chest press 1, lat pulldown 1, cable crunch 2.
        #expect(result.droppedSetCount == 4)
        #expect(result.droppedSetCount == workout.notDoneSetCount)
        #expect(result.workout.notDoneSetCount == 0)
        #expect(result.workout.doneSetCount == 3)
        #expect(result.workout.exercises.flatMap(\.sets).allSatisfy { $0.isDone })
    }

    @Test("the sets that were done are kept exactly as they were")
    func keepsDoneSets() {
        let workout = FinishKit.logged()
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.workout.exercises[0].orderedSets == Array(workout.exercises[0].orderedSets.prefix(2)))
        #expect(result.workout.exercises[1].orderedSets == Array(workout.exercises[1].orderedSets.prefix(1)))
        #expect(SessionKit.values(result.workout.exercises[0]) == [SetValues(42.5, 10), SetValues(40, 11)])
    }

    @Test("an exercise left without sets is removed and reported")
    func removesExercisesWithoutSets() {
        let workout = FinishKit.logged()
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(SessionKit.exerciseIDs(result.workout) == [SessionKit.chestPress, SessionKit.latPulldown])
        #expect(result.removedWorkoutExerciseIDs == [workout.exercises[2].id])
        // The exercises that stay keep their place.
        #expect(result.workout.exercises.map(\.order) == [0, 1])
    }

    @Test("the kept sets keep their order numbers")
    func keptSetsKeepTheirOrder() {
        var workout = SessionKit.start(SessionKit.chestDay, history: FinishKit.history)
        let sets = workout.exercises[0].orderedSets
        workout = WorkoutEditor.markSetDone(sets[0].id, in: workout, now: SessionKit.later).workout
        workout = WorkoutEditor.markSetDone(sets[2].id, in: workout, now: SessionKit.later).workout
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.workout.exercises[0].orderedSets.map(\.order) == [0, 2])
        #expect(result.workout.exercises[0].orderedSets.map(\.reps) == [12, 10])
    }

    @Test("an exercise that lost a set is stamped; one that was complete is not touched")
    func stampsOnlyWhatChanged() {
        var workout = FinishKit.logged()
        // Finish the lat pulldown's second set too: that exercise is then complete.
        let second = workout.exercises[1].orderedSets[1]
        workout = WorkoutEditor.updateSet(second.id, in: workout, now: SessionKit.evenLater) {
            $0.weightKg = 50
            $0.reps = 9
        }
        workout = WorkoutEditor.markSetDone(second.id, in: workout, now: SessionKit.evenLater).workout

        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.workout.exercises[0].updatedAt == FinishKit.end)
        // No set lost, and a first-time suggestion has no weight to compare with.
        #expect(result.workout.exercises[1] == workout.exercises[1])
        #expect(result.droppedSetCount == 3)
    }

    @Test("the machine settings to remember are those of the exercises that stay")
    func machineSettings() {
        var workout = FinishKit.logged()
        workout = WorkoutEditor.updateExercise(workout.exercises[1].id, in: workout, now: SessionKit.later) { $0.machine = "Pin 7" }
        // The cable crunch is dropped (nothing done), so its machine note is not remembered.
        workout = WorkoutEditor.updateExercise(workout.exercises[2].id, in: workout, now: SessionKit.later) { $0.machine = "Low pulley" }
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.machineSettings == [SessionKit.chestPress: "Seat 4", SessionKit.latPulldown: "Pin 7"])
    }

    @Test("an exercise without a machine note has no setting to remember")
    func machineSettingsOnlyNonEmpty() {
        var workout = FinishKit.logged()
        workout = WorkoutEditor.updateExercise(workout.exercises[0].id, in: workout, now: SessionKit.later) { $0.machine = nil }
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.machineSettings.isEmpty)
    }

    @Test("when an exercise is in the workout twice, the later entry's machine setting wins")
    func machineSettingsLaterEntryWins() {
        var workout = SessionKit.start(SessionKit.chestDay)
        let addition = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.chestPress), to: workout, history: [], now: SessionKit.later
        )
        workout = WorkoutEditor.updateExercise(addition.workoutExerciseID, in: addition.workout, now: SessionKit.later) {
            $0.machine = "Seat 6"
        }
        for entry in workout.exercises {
            workout = WorkoutEditor.markSetDone(entry.orderedSets[0].id, in: workout, now: SessionKit.later).workout
        }
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.machineSettings == [SessionKit.chestPress: "Seat 6"])
    }

    @Test("a workout with nothing done ends up without exercises")
    func nothingDone() {
        let workout = SessionKit.start()
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.workout.exercises.isEmpty)
        #expect(result.workout.isDone)
        #expect(result.droppedSetCount == 7)
        #expect(result.removedWorkoutExerciseIDs == workout.exercises.map(\.id))
        #expect(result.machineSettings.isEmpty)
    }

    @Test("an empty workout can be finished")
    func emptyWorkout() {
        let workout = WorkoutBuilder.startEmpty(name: "Workout", colorHex: "#336699", now: SessionKit.now)
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.workout.isDone)
        #expect(result.workout.endedAt == FinishKit.end)
        #expect(result.droppedSetCount == 0)
        #expect(result.removedWorkoutExerciseIDs.isEmpty)
    }

    @Test("the end is never before the start")
    func endNotBeforeStart() {
        let result = WorkoutFinisher.finish(FinishKit.logged(), now: Fixed.time(-100))
        #expect(result.workout.endedAt == SessionKit.now)
        #expect(result.workout.duration == 0)
    }

    @Test("workout fields other than status, end and updatedAt are kept")
    func keepsWorkoutFields() {
        var workout = FinishKit.logged()
        workout.notes = "Good one"
        workout.averageHeartRate = 131
        workout.cardio = [CardioRecord(workoutID: workout.id, date: SessionKit.later, type: .walk, minutes: 10, updatedAt: SessionKit.later)]
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end).workout
        #expect(result.id == workout.id)
        #expect(result.planDayID == workout.planDayID)
        #expect(result.name == workout.name)
        #expect(result.notes == "Good one")
        #expect(result.averageHeartRate == 131)
        #expect(result.cardio == workout.cardio)
        #expect(result.notFeelingWell == workout.notFeelingWell)
    }

    @Test("it is recorded whether the suggested weight was used, when the lifter did not say")
    func derivesSuggestionAccepted() {
        // Suggested: keep 40 kg.
        var followed = SessionKit.start(SessionKit.chestDay, history: FinishKit.history)
        for set in followed.exercises[0].orderedSets {
            followed = WorkoutEditor.markSetDone(set.id, in: followed, now: SessionKit.later).workout
        }
        #expect(followed.exercises[0].suggestionAccepted == nil)
        #expect(WorkoutFinisher.finish(followed, now: FinishKit.end).workout.exercises[0].suggestionAccepted == true)

        var ignored = SessionKit.start(SessionKit.chestDay, history: FinishKit.history)
        for set in ignored.exercises[0].orderedSets {
            ignored = WorkoutEditor.updateSet(set.id, in: ignored, now: SessionKit.later) { $0.weightKg = 37.5 }
            ignored = WorkoutEditor.markSetDone(set.id, in: ignored, now: SessionKit.later).workout
        }
        let result = WorkoutFinisher.finish(ignored, now: FinishKit.end).workout.exercises[0]
        #expect(result.suggestionAccepted == false)
        #expect(result.updatedAt == FinishKit.end)
    }

    @Test("a decision the lifter recorded is kept as it is")
    func keepsRecordedDecision() {
        var workout = SessionKit.start(SessionKit.chestDay, history: SessionSuggestionTests.tooHardHistory)
        workout = WorkoutEditor.acceptAlternative(forExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        // … and then lifted the suggested 42.5 kg after all.
        for set in workout.exercises[0].orderedSets {
            workout = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) { $0.weightKg = 42.5 }
            workout = WorkoutEditor.markSetDone(set.id, in: workout, now: SessionKit.later).workout
        }
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end).workout.exercises[0]
        #expect(result.suggestionAccepted == false)
        #expect(result == workout.exercises[0])
    }

    @Test("without a suggested weight nothing is recorded")
    func noDecisionWithoutSuggestedWeight() {
        var workout = SessionKit.start(SessionKit.chestDay)
        for set in workout.exercises[0].orderedSets {
            workout = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
                $0.weightKg = 30
                $0.reps = 12
            }
            workout = WorkoutEditor.markSetDone(set.id, in: workout, now: SessionKit.later).workout
        }
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end).workout.exercises[0]
        #expect(result.suggestionAccepted == nil)
        #expect(result == workout.exercises[0])
    }

    @Test("finishing does not change the input and gives the same result every time")
    func isPure() {
        let workout = FinishKit.logged()
        let copy = workout
        let first = WorkoutFinisher.finish(workout, now: FinishKit.end)
        let second = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(workout == copy)
        #expect(first == second)
    }
}

// MARK: - Editing a past workout

@Suite("Session: editing a workout that is already done")
struct SessionEditPastWorkoutTests {
    @Test("finishing a done workout again keeps its end time")
    func endTimeIsKept() {
        let done = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        let again = WorkoutFinisher.finish(done, now: Fixed.time(90_000))
        #expect(again.workout.status == .done)
        #expect(again.workout.endedAt == FinishKit.end)
        #expect(again.workout.updatedAt == Fixed.time(90_000))
        #expect(again.droppedSetCount == 0)
        #expect(again.removedWorkoutExerciseIDs.isEmpty)
        #expect(again.workout.exercises == done.exercises)
    }

    @Test("a done workout without an end time gets one")
    func missingEndTimeIsSet() {
        var done = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        done.endedAt = nil
        #expect(WorkoutFinisher.finish(done, now: Fixed.time(90_000)).workout.endedAt == Fixed.time(90_000))
    }

    @Test("the editing functions work on a done workout and leave its status alone")
    func editsWorkOnADoneWorkout() {
        let done = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        let editTime = Fixed.time(90_000)
        let setID = done.exercises[0].orderedSets[1].id

        var edited = WorkoutEditor.updateSet(setID, in: done, now: editTime) { $0.reps = 12 }
        #expect(edited.status == .done)
        #expect(edited.endedAt == FinishKit.end)
        #expect(edited.exercises[0].orderedSets[1].reps == 12)
        #expect(edited.exercises[0].orderedSets[1].updatedAt == editTime)
        #expect(edited.exercises[0].orderedSets[1].isDone)

        // A set added while editing is dropped again unless it is marked done.
        edited = WorkoutEditor.addSet(toExercise: done.exercises[0].id, in: edited, now: editTime, idGenerator: { Fixed.uuid(71_000) })
        let dropped = WorkoutFinisher.finish(edited, now: editTime)
        #expect(dropped.droppedSetCount == 1)
        #expect(dropped.workout.exercises[0].sets.count == 2)

        let marked = WorkoutEditor.markSetDone(Fixed.uuid(71_000), in: edited, now: editTime).workout
        let kept = WorkoutFinisher.finish(marked, now: editTime)
        #expect(kept.droppedSetCount == 0)
        #expect(kept.workout.exercises[0].sets.count == 3)
        #expect(kept.workout.endedAt == FinishKit.end)
    }

    @Test("an exercise added to a past workout compares with the history before that workout")
    func addToAPastWorkout() throws {
        let done = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        let before = ProgressionKit.workout(day: -3, planDay: SessionKit.upperB, [
            ProgressionKit.entry(SessionKit.legPress, ProgressionKit.sets(100, [15, 14, 13]), repMin: 12, repMax: 15),
        ])
        let after = ProgressionKit.workout(day: 2, planDay: SessionKit.upperB, [
            ProgressionKit.entry(SessionKit.legPress, ProgressionKit.sets(120, [15, 15, 15]), repMin: 12, repMax: 15),
        ])
        let addition = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.legPress), to: done, history: [before, after, done], now: Fixed.time(5 * 86_400)
        )
        let added = try #require(addition.workout.exercises.first { $0.id == addition.workoutExerciseID })
        #expect(SessionKit.values(added) == [SetValues(100, 15), SetValues(100, 14), SetValues(100, 13)])
        #expect(addition.workout.status == .done)
    }

    @Test("the summary of a past workout compares with what came before it")
    func summaryOfAPastWorkout() {
        let done = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        // A heavier session afterwards does not take the records away from the older workout.
        let later = SessionKit.chestHistory(day: 7, weight: 50, reps: [12, 12, 12])
        let summary = FinishKit.summary(done, history: FinishKit.history + [later, done], now: Fixed.time(30 * 86_400))
        #expect(summary.newRecords.map(\.kind) == [.heaviestWeight, .bestE1RM])
        #expect(summary.duration == 3_600)
    }
}

// MARK: - Summary

@Suite("Session: the finish summary")
struct SessionFinishSummaryTests {
    @Test("an open workout has run until now")
    func durationOfAnOpenWorkout() {
        #expect(FinishKit.summary(FinishKit.logged(), now: Fixed.time(2_700)).duration == 2_700)
        #expect(FinishKit.summary(FinishKit.logged(), now: Fixed.time(-50)).duration == 0)
    }

    @Test("done sets are counted by type")
    func doneSetsByType() {
        var workout = FinishKit.logged()
        let chestID = workout.exercises[0].id
        workout = WorkoutEditor.addSet(toExercise: chestID, in: workout, now: SessionKit.later, type: .warmup, idGenerator: { Fixed.uuid(71_000) })
        workout = WorkoutEditor.addSet(toExercise: chestID, in: workout, now: SessionKit.later, type: .drop, idGenerator: { Fixed.uuid(71_001) })
        workout = WorkoutEditor.addSet(toExercise: chestID, in: workout, now: SessionKit.later, type: .failure, idGenerator: { Fixed.uuid(71_002) })
        workout = WorkoutEditor.markSetDone(Fixed.uuid(71_000), in: workout, now: SessionKit.later).workout
        workout = WorkoutEditor.markSetDone(Fixed.uuid(71_001), in: workout, now: SessionKit.later).workout

        let summary = FinishKit.summary(workout)
        #expect(summary.doneSets == SetCounts(warmup: 1, working: 3, drop: 1, failure: 0))
        #expect(summary.doneSets.total == 5)
        // Third chest set, second lat set, two crunch sets and the failure set.
        #expect(summary.notDoneSetCount == 5)
    }

    @Test("volume is the weight moved in the done sets")
    func volume() {
        // 42.5 × 10 + 40 × 11 + 50 × 10.
        #expect(FinishKit.summary(FinishKit.logged()).volumeKg == 1_365)
    }

    @Test("volume follows the load type: both hands count, assistance does not")
    func volumeFollowsLoadType() {
        var workout = WorkoutBuilder.startEmpty(name: "Workout", colorHex: "#336699", now: SessionKit.now)
        for exerciseID in [SessionKit.dbBench, SessionKit.assistedPullUp] {
            let addition = WorkoutEditor.addExercise(
                SessionKit.exercise(exerciseID), to: workout, history: [], now: SessionKit.later, plannedSets: 1
            )
            workout = addition.workout
            let set = workout.exercises.first { $0.id == addition.workoutExerciseID }!.sets[0]
            workout = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
                $0.weightKg = 20
                $0.reps = 10
            }
            workout = WorkoutEditor.markSetDone(set.id, in: workout, now: SessionKit.later).workout
        }
        // DB bench: 20 kg in each hand × 10 = 400. The assisted pull-up adds nothing.
        #expect(FinishKit.summary(workout, history: []).volumeKg == 400)
    }

    @Test("new records are listed: heavier weight and better estimated one-rep max")
    func newRecords() {
        let summary = FinishKit.summary(FinishKit.logged())
        #expect(summary.newRecords.map(\.kind) == [.heaviestWeight, .bestE1RM])
        #expect(summary.newRecords.allSatisfy { $0.exerciseID == SessionKit.chestPress })
        let heaviest = summary.newRecords[0]
        #expect(heaviest.oldValue == 40)
        #expect(heaviest.newValue == 42.5)
        #expect(heaviest.reps == 10)
        // 40 × 12 estimated 56 kg; 42.5 × 10 estimates 56.67 kg.
        #expect(summary.newRecords[1].oldValue == 56)
        #expect(abs(summary.newRecords[1].newValue - 42.5 * (1 + 10.0 / 30.0)) < 1e-9)
    }

    @Test("more reps at a weight used before is a record too")
    func repsRecord() {
        var workout = SessionKit.start(SessionKit.chestDay, history: FinishKit.history)
        let second = workout.exercises[0].orderedSets[1]
        workout = WorkoutEditor.updateSet(second.id, in: workout, now: SessionKit.later) { $0.reps = 13 }
        workout = WorkoutEditor.markSetDone(second.id, in: workout, now: SessionKit.later).workout
        let summary = FinishKit.summary(workout)
        #expect(summary.newRecords.map(\.kind) == [.bestE1RM, .bestRepsAtWeight])
        #expect(summary.newRecords.last?.oldValue == 12)
        #expect(summary.newRecords.last?.newValue == 13)
    }

    @Test("a first session sets no records, and sets that are not done never do")
    func noRecords() {
        // The lat pulldown has no history: its 50 × 10 is a first time.
        #expect(!FinishKit.summary(FinishKit.logged()).newRecords.contains { $0.exerciseID == SessionKit.latPulldown })

        var workout = SessionKit.start(SessionKit.chestDay, history: FinishKit.history)
        workout = WorkoutEditor.updateSet(workout.exercises[0].sets[0].id, in: workout, now: SessionKit.later) { $0.weightKg = 60 }
        #expect(FinishKit.summary(workout).newRecords.isEmpty)
    }

    @Test("it says how many sets will be dropped and which exercises have nothing done")
    func whatWillBeDropped() {
        let workout = FinishKit.logged()
        let summary = FinishKit.summary(workout)
        #expect(summary.notDoneSetCount == 4)
        #expect(summary.exercisesWithoutDoneSets == [workout.exercises[2].id])
        #expect(summary.doneExerciseCount == 2)
        #expect(summary.hasDoneSets)
        // The summary announces exactly what finish then does.
        let result = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(result.droppedSetCount == summary.notDoneSetCount)
        #expect(result.removedWorkoutExerciseIDs == summary.exercisesWithoutDoneSets)
    }

    @Test("the summary is the same after finishing, except that nothing is left to drop")
    func sameAfterFinish() {
        let workout = FinishKit.logged()
        let before = FinishKit.summary(workout)
        let finished = WorkoutFinisher.finish(workout, now: FinishKit.end).workout
        let after = FinishKit.summary(finished, history: FinishKit.history + [finished], now: Fixed.time(99_999))
        #expect(after.duration == before.duration)
        #expect(after.doneSets == before.doneSets)
        #expect(after.volumeKg == before.volumeKg)
        #expect(after.newRecords == before.newRecords)
        #expect(after.doneExerciseCount == before.doneExerciseCount)
        #expect(after.notDoneSetCount == 0)
        #expect(after.exercisesWithoutDoneSets.isEmpty)
    }

    @Test("a workout with nothing done says so")
    func nothingDone() {
        let workout = SessionKit.start()
        let summary = FinishKit.summary(workout, history: [])
        #expect(summary.hasDoneSets == false)
        #expect(summary.doneSets == SetCounts())
        #expect(summary.volumeKg == 0)
        #expect(summary.newRecords.isEmpty)
        #expect(summary.notDoneSetCount == 7)
        #expect(summary.exercisesWithoutDoneSets == workout.exercises.map(\.id))
        #expect(summary.doneExerciseCount == 0)
    }

    @Test("an empty workout has an empty summary")
    func emptyWorkout() {
        let workout = WorkoutBuilder.startEmpty(name: "Workout", colorHex: "#336699", now: SessionKit.now)
        let summary = FinishKit.summary(workout, history: [])
        #expect(summary.duration == 3_600)
        #expect(summary.hasDoneSets == false)
        #expect(summary.notDoneSetCount == 0)
        #expect(summary.exercisesWithoutDoneSets.isEmpty)
    }
}

// MARK: - Whole flow

@Suite("Session: from start to the next start")
struct SessionFlowTests {
    @Test("a workout logged at the top of the range earns the increase next time")
    func startLogFinishStartAgain() throws {
        // First time: nothing to prefill.
        var workout = SessionKit.start(SessionKit.chestDay)
        for set in workout.exercises[0].orderedSets {
            workout = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
                $0.weightKg = 40
                $0.reps = 12
                $0.rir = 2
            }
            workout = WorkoutEditor.markSetDone(set.id, in: workout, now: SessionKit.later).workout
        }
        workout = WorkoutEditor.updateExercise(workout.exercises[0].id, in: workout, now: SessionKit.later) { $0.machine = "Seat 5" }
        let finished = WorkoutFinisher.finish(workout, now: FinishKit.end)
        #expect(finished.machineSettings == [SessionKit.chestPress: "Seat 5"])

        // The app stores the remembered machine setting on the exercise.
        var library = SessionKit.library
        let index = try #require(library.firstIndex { $0.id == SessionKit.chestPress })
        library[index].machineSetting = finished.machineSettings[SessionKit.chestPress]

        // A week later.
        let ids = SessionKit.IDs(start: 72_000)
        let next = WorkoutBuilder.start(
            planDay: SessionKit.chestDay, exercises: library, history: [finished.workout],
            now: Fixed.time(7 * 86_400), idGenerator: ids.next
        )
        let chest = next.exercises[0]
        #expect(chest.machine == "Seat 5")
        #expect(chest.suggestion?.kind == .increase)
        #expect(chest.suggestion?.basedOnWorkoutID == finished.workout.id)
        #expect(chest.suggestion?.comparedSameDay == true)
        #expect(SessionKit.values(chest) == [SetValues(42.5, 10), SetValues(42.5, 10), SetValues(42.5, 10)])
    }

    @Test("sets that were not done do not exist next time")
    func droppedSetsAreGoneNextTime() {
        let finished = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        let ids = SessionKit.IDs(start: 72_000)
        let next = WorkoutBuilder.start(
            planDay: SessionKit.standardDay, exercises: SessionKit.library, history: FinishKit.history + [finished],
            now: Fixed.time(7 * 86_400), idGenerator: ids.next
        )
        // Chest press: two sets were done; the third planned set repeats the last one.
        #expect(SessionKit.values(next.exercises[0]) == [SetValues(42.5, 10), SetValues(40, 11), SetValues(40, 11)])
        #expect(next.exercises[0].suggestion?.reason == .missingSets(done: 2, planned: 3))
        #expect(SessionKit.values(next.exercises[1]) == [SetValues(50, 10), SetValues(50, 10)])
        // The cable crunch was dropped from that workout: still a first time.
        #expect(next.exercises[2].suggestion?.kind == .firstTime)
    }

    @Test("repeating the finished workout brings back exactly what was done")
    func repeatAfterFinish() {
        let finished = WorkoutFinisher.finish(FinishKit.logged(), now: FinishKit.end).workout
        let ids = SessionKit.IDs(start: 72_000)
        let again = WorkoutBuilder.repeatWorkout(
            past: finished, exercises: SessionKit.library, history: FinishKit.history + [finished],
            now: Fixed.time(7 * 86_400), idGenerator: ids.next
        )
        #expect(SessionKit.exerciseIDs(again) == [SessionKit.chestPress, SessionKit.latPulldown])
        #expect(SessionKit.values(again.exercises[0]) == [SetValues(42.5, 10), SetValues(40, 11)])
        #expect(SessionKit.values(again.exercises[1]) == [SetValues(50, 10)])
        #expect(again.exercises.map(\.plannedSets) == [3, 2])
        #expect(again.isOpen)
    }
}
