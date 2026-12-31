import Foundation
import Testing
@testable import LiftCore

// MARK: - Starting a plan day: the records

@Suite("Session: starting a plan day")
struct SessionStartTests {
    @Test("the workout takes the plan day's id, name and colour and is open from now")
    func workoutFields() {
        let workout = SessionKit.start()
        #expect(workout.id == SessionKit.id(0))
        #expect(workout.planDayID == SessionKit.upperA)
        #expect(workout.name == "Upper A")
        #expect(workout.colorHex == "#C8202F")
        #expect(workout.startedAt == SessionKit.now)
        #expect(workout.endedAt == nil)
        #expect(workout.status == .open)
        #expect(workout.notes == "")
        #expect(workout.cardio.isEmpty)
        #expect(workout.notFeelingWell == false)
        #expect(workout.isDeload == false)
        #expect(workout.updatedAt == SessionKit.now)
    }

    @Test("the switches are stored on the workout")
    func switchesAreStored() {
        let workout = SessionKit.start(notFeelingWell: true, isDeload: true)
        #expect(workout.notFeelingWell)
        #expect(workout.isDeload)
    }

    @Test("one exercise per plan item, in plan order, numbered from 0 and marked as from the plan")
    func oneEntryPerItemInPlanOrder() {
        // The items are given out of order; their `order` decides.
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.cableCrunch, order: 7, sets: 2),
            SessionKit.item(SessionKit.chestPress, order: 1, sets: 3),
            SessionKit.item(SessionKit.latPulldown, order: 4, sets: 2),
        ])
        let workout = SessionKit.start(day)
        #expect(workout.exercises.map(\.exerciseID) == [SessionKit.chestPress, SessionKit.latPulldown, SessionKit.cableCrunch])
        #expect(workout.exercises.map(\.order) == [0, 1, 2])
        #expect(workout.exercises.allSatisfy { $0.isFromPlan })
        #expect(workout.exercises.allSatisfy { $0.suggestionAccepted == nil })
        #expect(workout.exercises.allSatisfy { $0.notes.isEmpty })
    }

    @Test("rep range, rest and step are the item's overrides where it has them, else the exercise's")
    func effectiveValues() {
        let workout = SessionKit.start()
        let chest = SessionKit.entry(SessionKit.chestPress, in: workout)
        #expect(chest.plannedSets == 3)
        #expect(chest.repMin == 10)
        #expect(chest.repMax == 12)
        #expect(chest.restSeconds == 150)
        #expect(chest.stepKg == 2.5)

        // Lat pulldown: 8–10, rest 90 and step 2.5 are overrides (the exercise says 10–12, 120, 5).
        let lat = SessionKit.entry(SessionKit.latPulldown, in: workout)
        #expect(lat.plannedSets == 2)
        #expect(lat.repMin == 8)
        #expect(lat.repMax == 10)
        #expect(lat.restSeconds == 90)
        #expect(lat.stepKg == 2.5)

        let crunch = SessionKit.entry(SessionKit.cableCrunch, in: workout)
        #expect(crunch.plannedSets == 2)
        #expect(crunch.repMin == 10)
        #expect(crunch.repMax == 15)
        #expect(crunch.restSeconds == 90)
    }

    @Test("a single override leaves the other values to the exercise")
    func partialOverride() {
        let day = SessionKit.planDay([SessionKit.item(SessionKit.latPulldown, order: 0, sets: 4, repMax: 15)])
        let lat = SessionKit.start(day).exercises[0]
        #expect(lat.plannedSets == 4)
        #expect(lat.repMin == 10)
        #expect(lat.repMax == 15)
        #expect(lat.restSeconds == 120)
        #expect(lat.stepKg == 5)
    }

    @Test("planned sets are at least 1, a reversed rep range is swapped, a negative rest becomes 0")
    func capturedValuesAreNormalized() {
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.chestPress, order: 0, sets: 0, repMin: 12, repMax: 8, rest: -5),
        ])
        let chest = SessionKit.start(day).exercises[0]
        #expect(chest.plannedSets == 1)
        #expect(chest.repMin == 8)
        #expect(chest.repMax == 12)
        #expect(chest.restSeconds == 0)
        #expect(chest.sets.count == 1)
    }

    @Test("the machine is prefilled from the exercise's remembered setting")
    func machineIsPrefilled() {
        let workout = SessionKit.start()
        #expect(SessionKit.entry(SessionKit.chestPress, in: workout).machine == "Seat 4")
        #expect(SessionKit.entry(SessionKit.latPulldown, in: workout).machine == nil)
    }

    @Test("a blank remembered machine setting is stored as none", arguments: ["", "   ", "\n"])
    func blankMachineIsNil(text: String) {
        var library = SessionKit.library
        library[0].machineSetting = text
        let workout = SessionKit.start(library: library)
        #expect(SessionKit.entry(SessionKit.chestPress, in: workout).machine == nil)
    }

    @Test("the superset group comes from the plan item")
    func supersetGroupIsCopied() {
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.chestPress, order: 0, sets: 3, superset: 1),
            SessionKit.item(SessionKit.latPulldown, order: 1, sets: 3, superset: 1),
            SessionKit.item(SessionKit.cableCrunch, order: 2, sets: 2),
        ])
        #expect(SessionKit.start(day).exercises.map(\.supersetGroup) == [1, 1, nil])
    }

    @Test("a plan item whose exercise is not in the library is left out")
    func unknownExerciseIsSkipped() {
        let day = SessionKit.planDay([
            SessionKit.item(Fixed.uuid(8999), order: 0, sets: 3),
            SessionKit.item(SessionKit.chestPress, order: 1, sets: 3),
        ])
        let workout = SessionKit.start(day)
        #expect(workout.exercises.map(\.exerciseID) == [SessionKit.chestPress])
        #expect(workout.exercises.map(\.order) == [0])
    }

    @Test("a plan day without items gives an open workout without exercises")
    func emptyPlanDay() {
        let workout = SessionKit.start(SessionKit.planDay([]))
        #expect(workout.exercises.isEmpty)
        #expect(workout.isOpen)
    }

    @Test("ids are drawn in a fixed order: workout, then each exercise followed by its sets")
    func idsAreDeterministic() {
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.chestPress, order: 0, sets: 3),
            SessionKit.item(SessionKit.latPulldown, order: 1, sets: 2),
        ])
        let workout = SessionKit.start(day)
        #expect(workout.id == SessionKit.id(0))
        #expect(workout.exercises[0].id == SessionKit.id(1))
        #expect(workout.exercises[0].orderedSets.map(\.id) == [SessionKit.id(2), SessionKit.id(3), SessionKit.id(4)])
        #expect(workout.exercises[1].id == SessionKit.id(5))
        #expect(workout.exercises[1].orderedSets.map(\.id) == [SessionKit.id(6), SessionKit.id(7)])
    }

    @Test("the same input gives the same workout")
    func isDeterministic() {
        let history = SessionKit.increaseHistory
        #expect(SessionKit.start(SessionKit.increaseDay, history: history) == SessionKit.start(SessionKit.increaseDay, history: history))
    }

    @Test("every record created has updatedAt = now")
    func everythingIsStampedNow() {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        #expect(workout.updatedAt == SessionKit.now)
        #expect(workout.exercises.allSatisfy { $0.updatedAt == SessionKit.now })
        #expect(workout.exercises.flatMap(\.sets).allSatisfy { $0.updatedAt == SessionKit.now })
    }

    @Test("by default every record gets its own random id")
    func defaultIdsAreUnique() {
        let workout = WorkoutBuilder.start(
            planDay: SessionKit.standardDay, exercises: SessionKit.library, history: [], now: SessionKit.now
        )
        let ids = [workout.id] + workout.exercises.map(\.id) + workout.exercises.flatMap(\.sets).map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(ids.count == 1 + 3 + 7)
    }
}

// MARK: - Starting a plan day: prefill

@Suite("Session: sets prefilled from last time")
struct SessionPrefillTests {
    @Test("with no history there are the planned working sets with a blank weight and the lowest reps")
    func noHistoryIsBlank() {
        let workout = SessionKit.start()
        let chest = SessionKit.entry(SessionKit.chestPress, in: workout)
        #expect(chest.sets.count == 3)
        #expect(chest.sets.map(\.order) == [0, 1, 2])
        #expect(chest.sets.allSatisfy { $0.type == .working })
        #expect(chest.sets.allSatisfy { $0.weightKg == nil && $0.reps == 10 && $0.rir == nil })
        #expect(chest.sets.allSatisfy { !$0.isDone })
        #expect(chest.suggestion?.kind == .firstTime)
        #expect(chest.suggestion?.reason == .noHistory)
        #expect(chest.suggestion?.weightKg == nil)
        #expect(SessionKit.entry(SessionKit.latPulldown, in: workout).sets.count == 2)
    }

    @Test("each set gets the weight and reps of the same set last time")
    func prefilledFromLastTime() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])]
        let chest = SessionKit.start(SessionKit.chestDay, history: history).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
        #expect(chest.suggestion?.kind == .hold)
        #expect(chest.suggestion?.weightKg == 40)
    }

    @Test("sets of different weights last time keep their own weight")
    func mixedWeightsArePrefilledPerSet() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(40, 12), ProgressionKit.set(42.5, 10), ProgressionKit.set(37.5, 12),
            ]),
        ])
        let chest = SessionKit.start(SessionKit.chestDay, history: [last]).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(42.5, 10), SetValues(37.5, 12)])
    }

    @Test("RIR is never prefilled and no set is done, whatever was logged last time")
    func rirAndDoneMarkAreNotPrefilled() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10], rir: 1.5)]
        let chest = SessionKit.start(SessionKit.chestDay, history: history).exercises[0]
        #expect(chest.sets.allSatisfy { $0.rir == nil })
        #expect(chest.sets.allSatisfy { $0.completedAt == nil })
    }

    @Test("the last time in the same plan day wins over a newer session elsewhere")
    func sameDayFirst() {
        let sameDay = SessionKit.chestHistory(day: -10, weight: 40, reps: [12, 11, 10], id: Fixed.uuid(8401))
        let elsewhere = SessionKit.chestHistory(day: -3, weight: 45, reps: [10, 10, 9], planDay: SessionKit.upperB, id: Fixed.uuid(8402))
        let chest = SessionKit.start(SessionKit.chestDay, history: [elsewhere, sameDay]).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
        #expect(chest.suggestion?.basedOnWorkoutID == Fixed.uuid(8401))
        #expect(chest.suggestion?.comparedSameDay == true)
    }

    @Test("without a session in the same plan day the last time anywhere is used")
    func anywhereWhenNoSameDay() {
        let older = SessionKit.chestHistory(day: -10, weight: 40, reps: [12, 11, 10], planDay: SessionKit.upperB, id: Fixed.uuid(8401))
        let newer = SessionKit.chestHistory(day: -3, weight: 45, reps: [10, 10, 9], planDay: SessionKit.otherDay, id: Fixed.uuid(8402))
        let chest = SessionKit.start(SessionKit.chestDay, history: [older, newer]).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(45, 10), SetValues(45, 10), SetValues(45, 9)])
        #expect(chest.suggestion?.basedOnWorkoutID == Fixed.uuid(8402))
        #expect(chest.suggestion?.comparedSameDay == false)
    }

    @Test("fewer working sets last time than planned: the extra sets repeat the last one")
    func fewerSetsLastTime() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11])]
        let chest = SessionKit.start(SessionKit.chestDay, history: history).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 11)])
        #expect(chest.suggestion?.reason == .missingSets(done: 2, planned: 3))
    }

    @Test("more working sets last time than planned: only the planned number is created")
    func moreSetsLastTime() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.latPulldown, ProgressionKit.sets(50, [10, 9, 9, 8]), planned: 2, repMin: 8, repMax: 10),
        ])
        let lat = SessionKit.entry(SessionKit.latPulldown, in: SessionKit.start(history: [last]))
        #expect(SessionKit.values(lat) == [SetValues(50, 10), SetValues(50, 9)])
    }

    @Test("warm-up sets of last time come back as warm-ups with their weights, before the working sets")
    func warmupsAreRecreated() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(20, 10, rir: nil, type: .warmup),
                ProgressionKit.set(30, 5, rir: nil, type: .warmup),
                ProgressionKit.set(40, 12), ProgressionKit.set(40, 11), ProgressionKit.set(40, 10),
            ]),
        ])
        let chest = SessionKit.start(SessionKit.chestDay, history: [last]).exercises[0]
        #expect(chest.orderedSets.map(\.type) == [.warmup, .warmup, .working, .working, .working])
        #expect(SessionKit.values(chest) == [
            SetValues(20, 10), SetValues(30, 5), SetValues(40, 12), SetValues(40, 11), SetValues(40, 10),
        ])
        #expect(chest.sets.map(\.order) == [0, 1, 2, 3, 4])
        #expect(chest.sets.allSatisfy { !$0.isDone && $0.rir == nil })
    }

    @Test("drop and failure sets of last time are not created again")
    func dropAndFailureSetsAreNotRecreated() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(40, 12), ProgressionKit.set(40, 11), ProgressionKit.set(40, 10),
                ProgressionKit.set(30, 15, type: .drop), ProgressionKit.set(30, 9, type: .failure),
            ]),
        ])
        let chest = SessionKit.start(SessionKit.chestDay, history: [last]).exercises[0]
        #expect(chest.orderedSets.map(\.type) == [.working, .working, .working])
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
    }

    @Test("sets that were not marked done last time do not exist for the prefill")
    func notDoneSetsOfLastTimeAreIgnored() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(40, 12), ProgressionKit.set(99, 1, done: false), ProgressionKit.set(40, 10),
            ]),
        ])
        let chest = SessionKit.start(SessionKit.chestDay, history: [last]).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 10), SetValues(40, 10)])
    }

    @Test("a missing weight or missing reps last time stays blank")
    func missingValuesStayBlank() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(40, nil), ProgressionKit.set(nil, 11), ProgressionKit.set(40, 10),
            ]),
        ])
        let chest = SessionKit.start(SessionKit.chestDay, history: [last]).exercises[0]
        #expect(SessionKit.values(chest) == [SetValues(40, nil), SetValues(nil, 11), SetValues(40, 10)])
    }

    @Test("open workouts and workouts started at or after now are not history")
    func onlyFinishedEarlierWorkoutsCount() {
        let open = ProgressionKit.workout(day: -2, planDay: SessionKit.upperA, status: .open, [
            ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(60, [12, 12, 12])),
        ])
        let future = SessionKit.chestHistory(day: 1, weight: 70, reps: [12, 12, 12])
        let sameInstant = SessionKit.chestHistory(day: 0, weight: 80, reps: [12, 12, 12])
        let chest = SessionKit.start(SessionKit.chestDay, history: [open, future, sameInstant]).exercises[0]
        #expect(chest.sets.allSatisfy { $0.weightKg == nil && $0.reps == 10 })
        #expect(chest.suggestion?.kind == .firstTime)
    }

    @Test("each exercise is prefilled from its own history")
    func eachExerciseHasItsOwnHistory() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 11, 10])),
            ProgressionKit.entry(SessionKit.cableCrunch, ProgressionKit.sets(25, [14, 12]), planned: 2, repMin: 10, repMax: 15),
        ])
        let workout = SessionKit.start(history: [last])
        #expect(SessionKit.values(SessionKit.entry(SessionKit.chestPress, in: workout)) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
        #expect(SessionKit.values(SessionKit.entry(SessionKit.latPulldown, in: workout)) == [SetValues(nil, 8), SetValues(nil, 8)])
        #expect(SessionKit.values(SessionKit.entry(SessionKit.cableCrunch, in: workout)) == [SetValues(25, 14), SetValues(25, 12)])
    }

    @Test("logging a set that matches the last one takes one call")
    func oneTapMatch() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])]
        let workout = SessionKit.start(SessionKit.chestDay, history: history)
        let firstSet = workout.exercises[0].orderedSets[0]

        let completion = WorkoutEditor.markSetDone(firstSet.id, in: workout, now: SessionKit.later)

        let logged = completion.workout.exercises[0].orderedSets[0]
        #expect(logged.isDone)
        #expect(logged.completedAt == SessionKit.later)
        #expect(logged.weightKg == 40)
        #expect(logged.reps == 12)
        #expect(completion.restDecision == .start(seconds: 150))
        // The set now exists for history exactly as it was done last time.
        let session = History.session(of: SessionKit.chestPress, in: completion.workout)
        #expect(session?.sets.map(\.weightKg) == [40])
        #expect(session?.sets.map(\.reps) == [12])
    }
}

// MARK: - Starting a plan day: suggestions

@Suite("Session: suggestion-driven prefill")
struct SessionSuggestionPrefillTests {
    @Test("an earned increase prefills every working set with the new weight and the bottom of the range")
    func increaseIsPrefilled() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])]
        let chest = SessionKit.start(SessionKit.chestDay, history: history).exercises[0]
        #expect(chest.suggestion?.kind == .increase)
        #expect(chest.suggestion?.weightKg == 42.5)
        #expect(SessionKit.values(chest) == [SetValues(42.5, 10), SetValues(42.5, 10), SetValues(42.5, 10)])
        #expect(chest.suggestionAccepted == nil)
    }

    @Test("with an increase, warm-up sets still come back with last time's weights")
    func increaseKeepsWarmups() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(20, 10, rir: nil, type: .warmup),
                ProgressionKit.set(40, 12), ProgressionKit.set(40, 12), ProgressionKit.set(40, 12),
            ]),
        ])
        let chest = SessionKit.start(SessionKit.chestDay, history: [last]).exercises[0]
        #expect(chest.orderedSets.map(\.type) == [.warmup, .working, .working, .working])
        #expect(SessionKit.values(chest) == [SetValues(20, 10), SetValues(42.5, 10), SetValues(42.5, 10), SetValues(42.5, 10)])
    }

    @Test("the increase uses the plan item's step override")
    func increaseUsesEffectiveStep() {
        // Only the lat pulldown, so that its increase is within the two rule 7 recommends.
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.latPulldown, order: 0, sets: 2, repMin: 8, repMax: 10, rest: 90, step: 2.5),
        ])
        let workout = SessionKit.start(day, history: SessionKit.increaseHistory)
        let lat = SessionKit.entry(SessionKit.latPulldown, in: workout)
        // Step override 2.5 (the exercise says 5), rep range override 8–10.
        #expect(lat.suggestion?.weightKg == 52.5)
        #expect(lat.suggestion?.exceedsRecommendedIncreases == false)
        #expect(SessionKit.values(lat) == [SetValues(52.5, 8), SetValues(52.5, 8)])
    }

    @Test("a low RIR keeps the weight: the sets repeat last time")
    func lowRIRHolds() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12], rir: 1)]
        let chest = SessionKit.start(SessionKit.chestDay, history: history).exercises[0]
        #expect(chest.suggestion?.kind == .hold)
        #expect(chest.suggestion?.reason == .lowRIR(lowestRIR: 1))
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])
    }

    @Test("a missing RIR keeps the weight: the sets repeat last time")
    func missingRIRHolds() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12], rir: nil)]
        let chest = SessionKit.start(SessionKit.chestDay, history: history).exercises[0]
        #expect(chest.suggestion?.kind == .hold)
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])
    }

    @Test("an assistance exercise steps down: less assistance, bottom of the range")
    func assistanceIncrease() {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, [
            ProgressionKit.entry(SessionKit.assistedPullUp, ProgressionKit.sets(30, [10, 10, 10]), repMin: 6, repMax: 10, step: 5),
        ])
        let day = SessionKit.planDay([SessionKit.item(SessionKit.assistedPullUp, order: 0, sets: 3)])
        let pullUp = SessionKit.start(day, history: [last]).exercises[0]
        #expect(pullUp.suggestion?.kind == .increase)
        #expect(SessionKit.values(pullUp) == [SetValues(25, 6), SetValues(25, 6), SetValues(25, 6)])
    }

    @Test("not feeling well hides the increase: the sets repeat last time")
    func notFeelingWellHolds() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])]
        let chest = SessionKit.start(SessionKit.chestDay, history: history, notFeelingWell: true).exercises[0]
        #expect(chest.suggestion?.kind == .hold)
        #expect(chest.suggestion?.reason == .notFeelingWell)
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])
    }

    @Test("a planned lighter week prefills the lighter weight and the bottom of the range")
    func deloadIsPrefilled() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])]
        let chest = SessionKit.start(SessionKit.chestDay, history: history, isDeload: true).exercises[0]
        #expect(chest.suggestion?.kind == .hold)
        #expect(chest.suggestion?.reason == .deloadWeek)
        #expect(chest.suggestion?.weightKg == 35)
        #expect(SessionKit.values(chest) == [SetValues(35, 10), SetValues(35, 10), SetValues(35, 10)])
    }

    @Test("a lighter week in the history is skipped: prefill and suggestion use the session before it")
    func deloadSessionsAreNotTheReference() {
        let normal = SessionKit.chestHistory(day: -14, weight: 40, reps: [12, 11, 10], id: Fixed.uuid(8401))
        let lighter = SessionKit.chestHistory(day: -7, weight: 35, reps: [12, 12, 12], isDeload: true, id: Fixed.uuid(8402))
        let chest = SessionKit.start(SessionKit.chestDay, history: [normal, lighter]).exercises[0]
        #expect(chest.suggestion?.basedOnWorkoutID == Fixed.uuid(8401))
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
    }

    @Test("when the only history is a lighter week, the sets have no weight, like the suggestion")
    func onlyDeloadHistoryIsBlank() {
        let lighter = SessionKit.chestHistory(day: -7, weight: 35, reps: [12, 12, 12], isDeload: true)
        let chest = SessionKit.start(SessionKit.chestDay, history: [lighter]).exercises[0]
        #expect(chest.suggestion?.kind == .firstTime)
        #expect(SessionKit.values(chest) == [SetValues(nil, 10), SetValues(nil, 10), SetValues(nil, 10)])
    }

    @Test("rule 7: the third increase of a workout is flagged and offered, but not prefilled")
    func ruleSevenAcrossTheWorkout() {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        #expect(workout.exercises.map { $0.suggestion?.kind } == [.increase, .increase, .increase])
        #expect(workout.exercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true])
        #expect(SessionKit.values(workout.exercises[1]) == [SetValues(32.5, 12), SetValues(32.5, 12), SetValues(32.5, 12)])
        // SPEC rule 7: "Recommend at most two increases per workout. Allow more, with a notice."
        // The third one keeps its suggestion (52.5 kg), and its sets repeat last time until the
        // lifter takes it.
        #expect(workout.exercises[2].suggestion?.weightKg == 52.5)
        #expect(SessionKit.values(workout.exercises[2]) == [SetValues(50, 10), SetValues(50, 10)])
    }

    @Test("rule 7: taking the flagged increase writes it into the sets")
    func takingTheFlaggedIncrease() {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        let taken = WorkoutEditor.applySuggestion(toExercise: workout.exercises[2].id, in: workout, now: SessionKit.later)
        #expect(SessionKit.values(taken.exercises[2]) == [SetValues(52.5, 8), SetValues(52.5, 8)])
        #expect(taken.exercises[2].suggestionAccepted == true)
        #expect(taken.exercises[2].suggestion?.exceedsRecommendedIncreases == true)
    }

    @Test("the stored suggestion is the engine's suggestion")
    func suggestionMatchesTheEngine() {
        let history = SessionKit.increaseHistory
        let workout = SessionKit.start(SessionKit.increaseDay, history: history)
        let targets = SessionKit.increaseDay.orderedItems.map {
            ProgressionTarget(exercise: SessionKit.exercise($0.exerciseID), planItem: $0)
        }
        let expected = ProgressionEngine.suggestions(
            for: targets, planDayID: SessionKit.upperA, history: history, before: SessionKit.now
        )
        #expect(workout.exercises.map(\.suggestion) == expected)
    }
}

// MARK: - Empty workout

@Suite("Session: a workout outside the plan")
struct SessionStartEmptyTests {
    @Test("an empty workout is open, has no plan day and no exercises")
    func startEmpty() {
        let ids = SessionKit.IDs()
        let workout = WorkoutBuilder.startEmpty(
            name: "Workout", colorHex: "#336699", now: SessionKit.now, idGenerator: ids.next
        )
        #expect(workout.id == SessionKit.id(0))
        #expect(workout.planDayID == nil)
        #expect(workout.name == "Workout")
        #expect(workout.colorHex == "#336699")
        #expect(workout.startedAt == SessionKit.now)
        #expect(workout.updatedAt == SessionKit.now)
        #expect(workout.status == .open)
        #expect(workout.exercises.isEmpty)
        #expect(!workout.notFeelingWell)
        #expect(!workout.isDeload)
    }

    @Test("the switches are stored")
    func startEmptySwitches() {
        let workout = WorkoutBuilder.startEmpty(
            name: "Workout", colorHex: "#336699", now: SessionKit.now, notFeelingWell: true, isDeload: true
        )
        #expect(workout.notFeelingWell)
        #expect(workout.isDeload)
    }

    @Test("exercises added to it compare with the last time anywhere")
    func addToEmptyWorkout() {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])]
        let empty = WorkoutBuilder.startEmpty(name: "Workout", colorHex: "#336699", now: SessionKit.now)
        let added = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.chestPress), to: empty, history: history, now: SessionKit.later
        )
        let chest = added.workout.exercises[0]
        #expect(chest.id == added.workoutExerciseID)
        #expect(chest.suggestion?.comparedSameDay == false)
        #expect(SessionKit.values(chest) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
    }
}

// MARK: - Repeating a workout

@Suite("Session: repeating a past workout")
struct SessionRepeatTests {
    static let pastID = Fixed.uuid(8501)

    /// A finished Upper A ten days ago: chest press with a warm-up, three working sets and a drop
    /// set; lat pulldown with two working sets, one of them not done.
    static func past(machine: String? = "Seat 2") -> WorkoutRecord {
        var workout = ProgressionKit.workout(day: -10, planDay: SessionKit.upperA, id: pastID, [
            ProgressionKit.entry(
                SessionKit.chestPress,
                [
                    ProgressionKit.set(20, 10, rir: nil, type: .warmup),
                    ProgressionKit.set(40, 12), ProgressionKit.set(40, 12), ProgressionKit.set(40, 12),
                    ProgressionKit.set(30, 15, type: .drop),
                ],
                planned: 3, repMin: 8, repMax: 12, step: 5, machine: machine, notes: "Felt strong"
            ),
            ProgressionKit.entry(
                SessionKit.latPulldown,
                [ProgressionKit.set(50, 10), ProgressionKit.set(50, 9, done: false)],
                planned: 2
            ),
        ])
        workout.notes = "Good day"
        workout.notFeelingWell = true
        workout.isDeload = false
        workout.exercises[1].supersetGroup = 3
        workout.exercises[1].isFromPlan = false
        workout.cardio = [CardioRecord(date: workout.startedAt, type: .walk, minutes: 10, updatedAt: Fixed.now)]
        return workout
    }

    static func repeated(
        _ past: WorkoutRecord = past(),
        library: [ExerciseRecord] = SessionKit.library,
        notFeelingWell: Bool = false
    ) -> WorkoutRecord {
        let ids = SessionKit.IDs()
        return WorkoutBuilder.repeatWorkout(
            past: past, exercises: library, history: [past], now: SessionKit.now,
            notFeelingWell: notFeelingWell, idGenerator: ids.next
        )
    }

    @Test("the new workout is open, starts now and takes the plan day, name and colour")
    func workoutFields() {
        let workout = Self.repeated()
        #expect(workout.id == SessionKit.id(0))
        #expect(workout.id != Self.pastID)
        #expect(workout.planDayID == SessionKit.upperA)
        #expect(workout.name == "Upper A")
        #expect(workout.colorHex == "#C8202F")
        #expect(workout.status == .open)
        #expect(workout.startedAt == SessionKit.now)
        #expect(workout.endedAt == nil)
        #expect(workout.updatedAt == SessionKit.now)
    }

    @Test("notes, cardio and the switches of the past workout are not copied")
    func whatIsNotCopied() {
        let workout = Self.repeated()
        #expect(workout.notes == "")
        #expect(workout.cardio.isEmpty)
        #expect(workout.notFeelingWell == false)
        #expect(workout.exercises.allSatisfy { $0.notes.isEmpty })
        #expect(workout.exercises.allSatisfy { $0.suggestionAccepted == nil })
    }

    @Test("the same exercises in the same order, with the values captured in the past workout")
    func sameExercisesWithCapturedValues() {
        let workout = Self.repeated()
        #expect(workout.exercises.map(\.exerciseID) == [SessionKit.chestPress, SessionKit.latPulldown])
        #expect(workout.exercises.map(\.order) == [0, 1])
        let chest = workout.exercises[0]
        // Captured in the past workout: 8–12 with a 5 kg step, although the exercise says 10–12 / 2.5.
        #expect(chest.plannedSets == 3)
        #expect(chest.repMin == 8)
        #expect(chest.repMax == 12)
        #expect(chest.stepKg == 5)
        #expect(chest.restSeconds == 120)
        #expect(chest.isFromPlan == true)
        let lat = workout.exercises[1]
        #expect(lat.supersetGroup == 3)
        #expect(lat.isFromPlan == false)
    }

    @Test("every done set of the past workout comes back with its type, weight and reps")
    func setsRepeatThePastWorkout() {
        let chest = Self.repeated().exercises[0]
        #expect(chest.orderedSets.map(\.type) == [.warmup, .working, .working, .working, .drop])
        #expect(SessionKit.values(chest) == [
            SetValues(20, 10), SetValues(40, 12), SetValues(40, 12), SetValues(40, 12), SetValues(30, 15),
        ])
        #expect(chest.sets.map(\.order) == [0, 1, 2, 3, 4])
        #expect(chest.sets.allSatisfy { $0.rir == nil && !$0.isDone })
    }

    @Test("sets that were not done in the past workout are not repeated")
    func notDoneSetsAreNotRepeated() {
        let lat = Self.repeated().exercises[1]
        #expect(SessionKit.values(lat) == [SetValues(50, 10)])
    }

    @Test("an exercise without a done set gets its planned number of blank working sets")
    func exerciseWithoutDoneSets() {
        var past = Self.past()
        past.exercises[1].sets = past.exercises[1].sets.map { set in
            var copy = set
            copy.completedAt = nil
            return copy
        }
        let lat = Self.repeated(past).exercises[1]
        #expect(lat.sets.count == 2)
        #expect(lat.sets.allSatisfy { $0.type == .working && $0.weightKg == nil && $0.reps == nil })
    }

    @Test("the suggestion is computed and stored, but the sets repeat the past workout")
    func suggestionDoesNotOverrideTheRepeat() {
        let chest = Self.repeated().exercises[0]
        // 3 × 12 at 40 kg with RIR 2 earns a step of 5 kg (the captured step).
        #expect(chest.suggestion?.kind == .increase)
        #expect(chest.suggestion?.weightKg == 45)
        #expect(chest.workingSets.map(\.weightKg) == [40, 40, 40])
        #expect(chest.workingSets.map(\.reps) == [12, 12, 12])
    }

    @Test("applying the suggestion afterwards moves the working sets to it")
    func suggestionCanBeApplied() {
        let workout = Self.repeated()
        let applied = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        let chest = applied.exercises[0]
        #expect(chest.workingSets.map(\.weightKg) == [45, 45, 45])
        #expect(chest.workingSets.map(\.reps) == [8, 8, 8])
        // Warm-up and drop set keep their values.
        #expect(chest.orderedSets.first?.weightKg == 20)
        #expect(chest.orderedSets.last?.weightKg == 30)
        #expect(chest.suggestionAccepted == true)
    }

    @Test("not feeling well applies to the new workout")
    func notFeelingWellOnRepeat() {
        let workout = Self.repeated(notFeelingWell: true)
        #expect(workout.notFeelingWell)
        #expect(workout.exercises[0].suggestion?.reason == .notFeelingWell)
    }

    @Test("the machine is the remembered setting, else the one noted in the past workout")
    func machineOnRepeat() {
        // The library remembers "Seat 4" for the chest press; the past workout says "Seat 2".
        #expect(Self.repeated().exercises[0].machine == "Seat 4")

        var library = SessionKit.library
        library[0].machineSetting = nil
        #expect(Self.repeated(library: library).exercises[0].machine == "Seat 2")
        #expect(Self.repeated(Self.past(machine: nil), library: library).exercises[0].machine == nil)
    }

    @Test("an exercise that is not in the library is left out")
    func unknownExerciseIsLeftOut() {
        let library = SessionKit.library.filter { $0.id != SessionKit.chestPress }
        let workout = Self.repeated(library: library)
        #expect(workout.exercises.map(\.exerciseID) == [SessionKit.latPulldown])
        #expect(workout.exercises.map(\.order) == [0])
    }

    @Test("ids are drawn in order and nothing is shared with the past workout")
    func idsAreNew() {
        let past = Self.past()
        let workout = Self.repeated(past)
        #expect(workout.exercises[0].id == SessionKit.id(1))
        #expect(workout.exercises[0].orderedSets.map(\.id) == (2...6).map(SessionKit.id))
        #expect(workout.exercises[1].id == SessionKit.id(7))
        let pastIDs = Set(past.exercises.map(\.id) + past.exercises.flatMap(\.sets).map(\.id))
        let newIDs = Set(workout.exercises.map(\.id) + workout.exercises.flatMap(\.sets).map(\.id))
        #expect(pastIDs.isDisjoint(with: newIDs))
    }

    @Test("a workout outside the plan can be repeated")
    func repeatWorkoutOutsideThePlan() {
        var past = Self.past()
        past.planDayID = nil
        past.name = "Hotel gym"
        let workout = Self.repeated(past)
        #expect(workout.planDayID == nil)
        #expect(workout.name == "Hotel gym")
        #expect(workout.exercises.count == 2)
    }
}
