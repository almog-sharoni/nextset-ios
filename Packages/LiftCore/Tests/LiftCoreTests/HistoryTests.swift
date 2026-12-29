import Foundation
import Testing
@testable import LiftCore

private typealias K = ProgressionKit

@Suite("History: sessions")
struct HistorySessionTests {
    @Test func noWorkoutsNoSessions() {
        #expect(History.sessions(of: K.chestPress, in: []).isEmpty)
        #expect(History.sessions(of: K.chestPress, in: [K.simple(day: -1, K.latPulldown, weight: 50, reps: [12])]).isEmpty)
    }

    @Test func sessionsAreOldestFirstWhateverTheInputOrder() {
        let first = K.simple(day: -9, weight: 35, reps: [12])
        let second = K.simple(day: -6, weight: 37.5, reps: [12])
        let third = K.simple(day: -2, weight: 40, reps: [12])
        for history in [[first, second, third], [third, first, second], [second, third, first]] {
            let sessions = History.sessions(of: K.chestPress, in: history)
            #expect(sessions.map(\.workoutID) == [first.id, second.id, third.id])
            #expect(sessions.map(\.date) == [K.day(-9), K.day(-6), K.day(-2)])
        }
    }

    @Test func onlyFinishedWorkoutsAreHistory() {
        let done = K.simple(day: -3, weight: 40, reps: [12])
        let open = K.workout(day: -1, status: .open, [K.entry(K.chestPress, K.sets(45, [12]))])
        let sessions = History.sessions(of: K.chestPress, in: [open, done])
        #expect(sessions.map(\.workoutID) == [done.id])
    }

    @Test func beforeIsExclusive() {
        let early = K.simple(day: -3, weight: 40, reps: [12])
        let late = K.simple(day: -1, weight: 42.5, reps: [12])
        #expect(History.sessions(of: K.chestPress, in: [early, late], before: K.day(-1)).map(\.workoutID) == [early.id])
        #expect(History.sessions(of: K.chestPress, in: [early, late], before: K.day(-3)).isEmpty)
        #expect(History.sessions(of: K.chestPress, in: [early, late], before: K.now).count == 2)
        #expect(History.sessions(of: K.chestPress, in: [early, late], before: nil).count == 2)
    }

    @Test func aSessionKeepsOnlyDoneSetsInLoggingOrder() {
        let warmup = K.set(20, 10, type: .warmup)
        let one = K.set(40, 12)
        let skipped = K.set(40, 12, done: false)
        let two = K.set(40, 11)
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [warmup, one, skipped, two])])
        let session = History.session(of: K.chestPress, in: workout)
        #expect(session?.sets.map(\.id) == [warmup.id, one.id, two.id])
        #expect(session?.workingSets.map(\.id) == [one.id, two.id])
        #expect(session?.sets.map(\.order) == [0, 1, 3])
    }

    @Test func setsAreReadInTheirOrderNotTheirArrayPosition() {
        var first = K.set(40, 12)
        var second = K.set(40, 11)
        first.order = 0
        second.order = 1
        var entry = K.entry(K.chestPress, [])
        entry.sets = [second, first]
        let session = History.session(of: K.chestPress, in: K.workout(day: -1, [entry]))
        #expect(session?.sets.map(\.id) == [first.id, second.id])
    }

    @Test func noSessionWithoutADoneSet() {
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(40, 12, done: false)]), K.entry(K.latPulldown, [])])
        #expect(History.session(of: K.chestPress, in: workout) == nil)
        #expect(History.session(of: K.latPulldown, in: workout) == nil)
        #expect(History.session(of: K.legPress, in: workout) == nil)
        #expect(History.sessions(of: K.chestPress, in: [workout]).isEmpty)
    }

    @Test func aSessionCarriesTheWorkoutAndTheTargetsOfThatDay() throws {
        let workout = K.workout(day: -4, planDay: K.upperB, isDeload: true, notFeelingWell: true, name: "Upper B", [
            K.entry(K.chestPress, K.sets(40, [12]), planned: 4, repMin: 8, repMax: 10, step: 5, machine: "Seat 4", notes: "Slow"),
        ])
        let session = try #require(History.session(of: K.chestPress, in: workout))
        #expect(session.exerciseID == K.chestPress)
        #expect(session.workoutID == workout.id)
        #expect(session.id == workout.id)
        #expect(session.planDayID == K.upperB)
        #expect(session.workoutName == "Upper B")
        #expect(session.colorHex == "#C8202F")
        #expect(session.date == K.day(-4))
        #expect(session.isDeload)
        #expect(session.notFeelingWell)
        #expect(session.plannedSets == 4)
        #expect(session.repMin == 8)
        #expect(session.repMax == 10)
        #expect(session.stepKg == 5)
        #expect(session.machine == "Seat 4")
        #expect(session.notes == "Slow")
    }

    @Test func theSameExerciseTwiceInAWorkoutIsOneSession() throws {
        let a = K.set(40, 12)
        let b = K.set(40, 11)
        let c = K.set(37.5, 12)
        let workout = K.workout(day: -1, [
            K.entry(K.chestPress, [a, b], planned: 3, repMin: 10, repMax: 12, order: 0, notes: "First"),
            K.entry(K.latPulldown, K.sets(50, [12]), order: 1),
            K.entry(K.chestPress, [c], planned: 1, repMin: 6, repMax: 8, order: 2, machine: "Seat 5", notes: "Second"),
        ])
        let sessions = History.sessions(of: K.chestPress, in: [workout])
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.sets.map(\.id) == [a.id, b.id, c.id])
        #expect(session.plannedSets == 3)
        #expect(session.repMin == 10)
        #expect(session.repMax == 12)
        #expect(session.machine == "Seat 5")
        #expect(session.notes == "First\nSecond")
    }

    @Test func sessionFigures() throws {
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [
            K.set(60, 5, type: .warmup),
            K.set(40, 12),
            K.set(40, 12),
            K.set(42.5, 8, type: .failure),
            K.set(30, 15, type: .drop),
            K.set(nil, 10),
        ])])
        let session = try #require(History.session(of: K.chestPress, in: workout))
        #expect(session.scoredSets.count == 4)
        // Progression looks at working sets only; charts at every set that is not a warm-up.
        #expect(session.referenceWeightKg(loadType: .total) == 40)
        #expect(session.topWeightKg(loadType: .total) == 42.5)
        #expect(session.bestE1RMKg(loadType: .total) == E1RM.estimate(weightKg: 40, reps: 12))
        #expect(session.volumeKg(loadType: .total) == 1750.0)
        #expect(session.bestE1RMKg(loadType: .assistance) == nil)
        #expect(session.volumeKg(loadType: .assistance) == nil)
        #expect(session.referenceWeightKg(loadType: .assistance) == 40)
        #expect(session.topWeightKg(loadType: .assistance) == 30)
    }

    @Test func theInitialiserDropsSetsThatAreNotDone() {
        let session = ExerciseSession(
            exerciseID: K.chestPress, workoutID: Fixed.uuid(1), date: K.now, plannedSets: 3, repMin: 10, repMax: 12,
            stepKg: 2.5, sets: [K.set(40, 12), K.set(40, 12, done: false)]
        )
        #expect(session.sets.count == 1)
        #expect(session.planDayID == nil)
        #expect(session.machine == nil)
    }

    @Test func workoutsThatStartedAtTheSameInstantHaveAFixedOrder() {
        let a = K.simple(day: -1, weight: 40, reps: [12], id: Fixed.uuid(2))
        let b = K.simple(day: -1, weight: 42.5, reps: [12], id: Fixed.uuid(1))
        var longer = K.simple(day: -1, weight: 45, reps: [12], id: Fixed.uuid(0))
        longer.endedAt = K.day(-1).addingTimeInterval(7200)
        let expected = [b.id, a.id, longer.id]
        #expect(History.chronological([a, b, longer]).map(\.id) == expected)
        #expect(History.chronological([longer, b, a]).map(\.id) == expected)
        #expect(History.chronological([b, longer, a]).map(\.id) == expected)
    }

    @Test func chronologicalLeavesOutOpenWorkoutsAndLaterOnes() {
        let done = K.simple(day: -2, weight: 40, reps: [12])
        let open = K.workout(day: -1, status: .open, [])
        let later = K.simple(day: 1, weight: 40, reps: [12])
        #expect(History.chronological([later, open, done]).map(\.id) == [done.id, later.id])
        #expect(History.chronological([later, open, done], before: K.now).map(\.id) == [done.id])
        #expect(History.chronological([]).isEmpty)
    }
}

@Suite("History: last session and last result")
struct HistoryLastSessionTests {
    private func last(_ history: [WorkoutRecord], _ exerciseID: UUID = K.chestPress, planDay: UUID? = K.upperA,
                      before: Date = K.now, includeDeloads: Bool = true) -> SessionMatch? {
        History.lastSession(of: exerciseID, planDayID: planDay, in: history, before: before, includeDeloads: includeDeloads)
    }

    @Test func noHistoryNoMatch() {
        #expect(last([]) == nil)
        #expect(last([K.simple(day: -1, K.latPulldown, weight: 50, reps: [12])]) == nil)
    }

    @Test func theNewestSessionOfTheSamePlanDayWins() {
        let old = K.simple(day: -14, weight: 37.5, reps: [12])
        let sameDay = K.simple(day: -7, weight: 40, reps: [12])
        let otherDay = K.simple(day: -2, weight: 45, reps: [12], planDay: K.upperB)
        let match = last([otherDay, old, sameDay])
        #expect(match?.session.workoutID == sameDay.id)
        #expect(match?.isSamePlanDay == true)
    }

    @Test func withoutASessionOnThatDayTheLastOneAnywhereIsUsed() {
        let older = K.simple(day: -9, weight: 40, reps: [12], planDay: K.upperB)
        let newer = K.simple(day: -3, weight: 42.5, reps: [12], planDay: nil)
        let match = last([newer, older])
        #expect(match?.session.workoutID == newer.id)
        #expect(match?.isSamePlanDay == false)
    }

    @Test func aWorkoutOutsideThePlanLooksAnywhere() {
        let planned = K.simple(day: -9, weight: 40, reps: [12])
        let free = K.simple(day: -3, weight: 42.5, reps: [12], planDay: nil)
        #expect(last([planned, free], planDay: nil)?.session.workoutID == free.id)
        #expect(last([planned, free], planDay: nil)?.isSamePlanDay == false)
        // A free workout is never "the same plan day" as another free workout.
        #expect(last([free], planDay: nil)?.isSamePlanDay == false)
    }

    @Test func theOpenWorkoutIsNeverTheLastSession() {
        let done = K.simple(day: -7, weight: 40, reps: [12])
        let open = K.workout(day: -1, status: .open, [K.entry(K.chestPress, K.sets(45, [12]))])
        #expect(last([done, open])?.session.workoutID == done.id)
        #expect(last([open]) == nil)
    }

    @Test func onlyWorkoutsStartedBeforeTheDateCount() {
        let first = K.simple(day: -7, weight: 40, reps: [12])
        let second = K.simple(day: -3, weight: 42.5, reps: [12])
        #expect(last([first, second], before: K.day(-3))?.session.workoutID == first.id)
        #expect(last([first, second], before: K.day(-3).addingTimeInterval(1))?.session.workoutID == second.id)
        #expect(last([first, second], before: K.day(-7)) == nil)
    }

    @Test func aSessionWithoutADoneWorkingSetIsSkipped() {
        let real = K.simple(day: -7, weight: 40, reps: [12])
        let warmupsOnly = K.workout(day: -3, [K.entry(K.chestPress, [K.set(20, 10, type: .warmup)])])
        let dropsOnly = K.workout(day: -2, [K.entry(K.chestPress, [K.set(30, 10, type: .drop), K.set(30, 8, type: .failure)])])
        let nothingDone = K.workout(day: -1, [K.entry(K.chestPress, [K.set(45, 12, done: false)])])
        #expect(last([real, warmupsOnly, dropsOnly, nothingDone])?.session.workoutID == real.id)
        #expect(last([warmupsOnly, dropsOnly, nothingDone]) == nil)
    }

    @Test func lighterWeeksCanBeLeftOut() {
        let normal = K.simple(day: -14, weight: 40, reps: [12])
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12]))])
        #expect(last([normal, deload])?.session.workoutID == deload.id)
        #expect(last([normal, deload], includeDeloads: false)?.session.workoutID == normal.id)
        #expect(last([deload], includeDeloads: false) == nil)
    }

    @Test func aLighterWeekOnTheSameDayDoesNotHideAnOlderSameDaySession() {
        let sameDay = K.simple(day: -14, weight: 40, reps: [12])
        let otherDay = K.simple(day: -10, weight: 45, reps: [12], planDay: K.upperB)
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12]))])
        let match = last([sameDay, otherDay, deload], includeDeloads: false)
        #expect(match?.session.workoutID == sameDay.id)
        #expect(match?.isSamePlanDay == true)
    }

    // MARK: Last result

    @Test func lastResultSummarisesTheWorkingSets() throws {
        let workout = K.workout(day: -7, [K.entry(K.chestPress, [
            K.set(20, 10, type: .warmup),
            K.set(40, 12, rir: 3),
            K.set(40, 12, rir: 2.5),
            K.set(40, 11, rir: nil),
            K.set(30, 10, type: .drop),
        ], machine: "Seat 4")])
        let result = try #require(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [workout], before: K.now))
        #expect(result.workoutID == workout.id)
        #expect(result.date == K.day(-7))
        #expect(result.isSamePlanDay)
        #expect(!result.isDeload)
        #expect(result.sets == [
            LastResult.WorkingSet(weightKg: 40, reps: 12, rir: 3),
            LastResult.WorkingSet(weightKg: 40, reps: 12, rir: 2.5),
            LastResult.WorkingSet(weightKg: 40, reps: 11, rir: nil),
        ])
        #expect(result.topWeightKg == 40)
        #expect(result.repsAtTopWeight == [12, 12, 11])
        #expect(result.machine == "Seat 4")
        #expect(result.hasUniformWeight)
        #expect(Formatting.lastResult(result, in: .kg) == "40 × 12, 12, 11")
    }

    @Test func lastResultWithMixedWeightsReportsTheTopWeight() throws {
        let workout = K.workout(day: -7, [K.entry(K.chestPress, [K.set(37.5, 12), K.set(40, 10), K.set(40, 9), K.set(35, 12)])])
        let result = try #require(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [workout], before: K.now))
        #expect(result.topWeightKg == 40)
        #expect(result.repsAtTopWeight == [10, 9])
        #expect(!result.hasUniformWeight)
        #expect(result.sets.count == 4)
    }

    @Test func lastResultOfAnAssistanceExerciseUsesTheLeastAssistance() throws {
        let workout = K.workout(day: -7, [K.entry(K.assistedPullUp, [K.set(30, 8), K.set(25, 6), K.set(30, 7)])])
        let result = try #require(History.lastResult(of: K.assistedPullUp, planDayID: K.upperA, loadType: .assistance, in: [workout], before: K.now))
        #expect(result.topWeightKg == 25)
        #expect(result.repsAtTopWeight == [6])
    }

    @Test func lastResultKeepsMissingValuesMissing() throws {
        let workout = K.workout(day: -7, [K.entry(K.chestPress, [K.set(nil, 12, rir: nil), K.set(nil, nil, rir: nil)])])
        let result = try #require(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [workout], before: K.now))
        #expect(result.topWeightKg == nil)
        #expect(result.repsAtTopWeight == [12, nil])
        #expect(result.sets.map(\.weightKg) == [nil, nil])
        #expect(result.sets.map(\.rir) == [nil, nil])
        #expect(!result.hasUniformWeight)
    }

    @Test func lastResultFallsBackToAnywhereAndSaysSo() throws {
        let other = K.simple(day: -3, weight: 42.5, reps: [12, 11], planDay: K.upperB)
        let result = try #require(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [other], before: K.now))
        #expect(!result.isSamePlanDay)
        #expect(result.workoutID == other.id)
    }

    @Test func lastResultShowsALighterWeekAsWhatWasDoneLast() throws {
        let normal = K.simple(day: -14, weight: 40, reps: [12])
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12]))])
        let result = try #require(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [normal, deload], before: K.now))
        #expect(result.isDeload)
        #expect(result.topWeightKg == 35)
    }

    @Test func noLastResultWithoutHistory() {
        #expect(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [], before: K.now) == nil)
    }

    @Test func aSetWithoutAWeightNextToSetsWithOneIsNotATopSet() throws {
        let workout = K.workout(day: -7, [K.entry(K.chestPress, [K.set(40, 12), K.set(nil, 12)])])
        let result = try #require(History.lastResult(of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [workout], before: K.now))
        #expect(result.topWeightKg == 40)
        #expect(result.repsAtTopWeight == [12])
        #expect(!result.hasUniformWeight)
    }
}

@Suite("History: chart series and set history")
struct HistorySeriesTests {
    @Test func onePointPerSessionOldestFirst() {
        let first = K.simple(day: -9, weight: 37.5, reps: [12, 12, 12])
        let second = K.simple(day: -6, weight: 40, reps: [10, 10, 9])
        let other = K.simple(day: -4, K.latPulldown, weight: 50, reps: [12])
        let open = K.workout(day: -1, status: .open, [K.entry(K.chestPress, K.sets(45, [12]))])
        let series = History.series(of: K.chestPress, loadType: .total, in: [open, second, other, first])
        #expect(series.map(\.workoutID) == [first.id, second.id])
        #expect(series.map(\.id) == [first.id, second.id])
        #expect(series.map(\.date) == [K.day(-9), K.day(-6)])
        #expect(series.map(\.topWeightKg) == [37.5, 40])
        #expect(series.map(\.repsAtTopWeight) == [12, 10])
        #expect(series.map(\.volumeKg) == [37.5 * 36.0, 40.0 * 29.0])
        #expect(series.map(\.setCount) == [3, 3])
        #expect(series.map(\.isDeload) == [false, false])
    }

    @Test func aPointUsesEverySetThatIsNotAWarmUp() throws {
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [
            K.set(60, 5, type: .warmup),
            K.set(40, 12),
            K.set(40, 11),
            K.set(42.5, 6, type: .failure),
            K.set(30, 15, type: .drop),
        ])])
        let point = try #require(History.series(of: K.chestPress, loadType: .total, in: [workout]).first)
        #expect(point.topWeightKg == 42.5)
        #expect(point.repsAtTopWeight == 6)
        #expect(point.bestE1RMKg == E1RM.estimate(weightKg: 40, reps: 12))
        #expect(point.volumeKg == 1625.0)
        #expect(point.setCount == 4)
    }

    @Test func thePointOfAPerHandExerciseDoublesTheVolumeOnly() throws {
        let workout = K.simple(day: -1, K.dumbbellRow, weight: 20, reps: [10, 10])
        let point = try #require(History.series(of: K.dumbbellRow, loadType: .perHand, in: [workout]).first)
        #expect(point.topWeightKg == 20)
        #expect(point.volumeKg == 800)
        #expect(point.bestE1RMKg == E1RM.estimate(weightKg: 20, reps: 10))
    }

    @Test func thePointOfAnAssistanceExerciseHasNoEstimateAndNoVolume() throws {
        let workout = K.workout(day: -1, [K.entry(K.assistedPullUp, [K.set(30, 8), K.set(25, 6), K.set(25, 7)])])
        let point = try #require(History.series(of: K.assistedPullUp, loadType: .assistance, in: [workout]).first)
        #expect(point.topWeightKg == 25)
        #expect(point.repsAtTopWeight == 7)
        #expect(point.bestE1RMKg == nil)
        #expect(point.volumeKg == nil)
        #expect(point.setCount == 3)
    }

    @Test func aSessionOfWarmUpsOnlyHasNoPoint() {
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(20, 10, type: .warmup)])])
        #expect(History.series(of: K.chestPress, loadType: .total, in: [workout]).isEmpty)
    }

    @Test func aSessionWithoutValuesHasAPointWithMissingFigures() throws {
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(nil, nil), K.set(nil, 12)])])
        let point = try #require(History.series(of: K.chestPress, loadType: .total, in: [workout]).first)
        #expect(point.topWeightKg == nil)
        #expect(point.repsAtTopWeight == nil)
        #expect(point.bestE1RMKg == nil)
        // Unknown, not zero: a chart must not draw this session as "0 kg moved".
        #expect(point.volumeKg == nil)
        #expect(point.totalRepsAtTopWeight == nil)
        #expect(point.setCount == 2)
    }

    @Test func setsOfMoreThanFifteenRepsHaveATopWeightButNoEstimate() throws {
        let workout = K.simple(day: -1, weight: 20, reps: [20, 18])
        let point = try #require(History.series(of: K.chestPress, loadType: .total, in: [workout]).first)
        #expect(point.topWeightKg == 20)
        #expect(point.repsAtTopWeight == 20)
        #expect(point.bestE1RMKg == nil)
    }

    @Test func lighterWeeksAreMarked() {
        let normal = K.simple(day: -14, weight: 40, reps: [12])
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12]))])
        #expect(History.series(of: K.chestPress, loadType: .total, in: [normal, deload]).map(\.isDeload) == [false, true])
    }

    @Test func noHistoryNoSeries() {
        #expect(History.series(of: K.chestPress, loadType: .total, in: []).isEmpty)
        #expect(History.setHistory(of: K.chestPress, in: []).isEmpty)
    }

    // MARK: Set history

    @Test func setHistoryListsEveryDoneSetOldestSessionFirst() {
        let a1 = K.set(20, 10, type: .warmup)
        let a2 = K.set(37.5, 12)
        let a3 = K.set(37.5, 12, done: false)
        let b1 = K.set(40, 10)
        let b2 = K.set(30, 12, type: .drop)
        let first = K.workout(day: -9, name: "Upper A", [K.entry(K.chestPress, [a1, a2, a3])])
        let second = K.workout(day: -6, planDay: K.upperB, name: "Upper B", [
            K.entry(K.latPulldown, K.sets(50, [12])),
            K.entry(K.chestPress, [b1, b2]),
        ])
        let open = K.workout(day: -1, status: .open, [K.entry(K.chestPress, K.sets(45, [12]))])
        let entries = History.setHistory(of: K.chestPress, in: [open, second, first])
        #expect(entries.map(\.id) == [a1.id, a2.id, b1.id, b2.id])
        #expect(entries.map(\.numberInSession) == [1, 2, 1, 2])
        #expect(entries.map(\.workoutID) == [first.id, first.id, second.id, second.id])
        #expect(entries.map(\.workoutName) == ["Upper A", "Upper A", "Upper B", "Upper B"])
        #expect(entries.map(\.date) == [K.day(-9), K.day(-9), K.day(-6), K.day(-6)])
        #expect(entries.map(\.set.type) == [.warmup, .working, .working, .drop])
        #expect(entries.map(\.set.weightKg) == [20, 37.5, 40, 30])
        #expect(entries.allSatisfy { $0.colorHex == "#C8202F" })
    }

    // MARK: Shared rules

    @Test func scoredSets() {
        #expect(History.isScored(K.set(40, 12)))
        #expect(History.isScored(K.set(40, 12, rir: nil)))
        #expect(History.isScored(K.set(0, 12)))
        #expect(History.isScored(K.set(40, 1, type: .drop)))
        #expect(History.isScored(K.set(40, 1, type: .failure)))
        #expect(!History.isScored(K.set(40, 12, type: .warmup)))
        #expect(!History.isScored(K.set(40, 12, done: false)))
        #expect(!History.isScored(K.set(nil, 12)))
        #expect(!History.isScored(K.set(40, nil)))
        #expect(!History.isScored(K.set(40, 0)))
        #expect(!History.isScored(K.set(-1, 12)))
        #expect(!History.isScored(K.set(.nan, 12)))
    }

    @Test func bestWeight() {
        let sets = [K.set(40, 12), K.set(42.5, 8), K.set(nil, 12), K.set(37.5, 12)]
        #expect(History.bestWeight(of: sets, loadType: .total) == 42.5)
        #expect(History.bestWeight(of: sets, loadType: .perHand) == 42.5)
        #expect(History.bestWeight(of: sets, loadType: .assistance) == 37.5)
        #expect(History.bestWeight(of: [K.set(nil, 12)], loadType: .total) == nil)
        #expect(History.bestWeight(of: [], loadType: .assistance) == nil)
    }

    @Test func valueTypesAreSendable() {
        requireSendable(ExerciseSession.self)
        requireSendable(SessionMatch.self)
        requireSendable(ExerciseSeriesPoint.self)
        requireSendable(SetHistoryEntry.self)
        requireSendable(LastResult.self)
    }
}
