import Foundation
import Testing
@testable import LiftCore

private typealias K = ProgressionKit

private let loadTypes: [UUID: LoadType] = [
    K.chestPress: .total, K.latPulldown: .total, K.dumbbellRow: .perHand, K.assistedPullUp: .assistance,
    K.legPress: .perLeg,
]

private func events(_ workout: WorkoutRecord, _ history: [WorkoutRecord]) -> [PersonalRecordEvent] {
    PersonalRecords.newRecords(in: workout, history: history, loadTypes: loadTypes)
}

@Suite("PersonalRecords: standing records")
struct PersonalRecordsStandingTests {
    @Test func noHistoryNoRecords() {
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [])
        #expect(records.isEmpty)
        #expect(records.heaviestWeight == nil)
        #expect(records.bestE1RM == nil)
        #expect(records.bestRepsAtWeight.isEmpty)
        #expect(records.exerciseID == K.chestPress)
        #expect(records.loadType == .total)
        #expect(records.bestReps(atWeightKg: 40) == nil)
    }

    @Test func heaviestWeight() throws {
        let light = K.simple(day: -9, weight: 37.5, reps: [12, 12])
        let heavySet = K.set(42.5, 8)
        let heavy = K.workout(day: -6, [K.entry(K.chestPress, [K.set(40, 12), heavySet])])
        let later = K.simple(day: -3, weight: 40, reps: [12])
        let record = try #require(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [later, light, heavy]).heaviestWeight)
        #expect(record.kind == .heaviestWeight)
        #expect(record.value == 42.5)
        #expect(record.weightKg == 42.5)
        #expect(record.reps == 8)
        #expect(record.workoutID == heavy.id)
        #expect(record.setID == heavySet.id)
        #expect(record.date == K.day(-6))
        #expect(record.exerciseID == K.chestPress)
    }

    @Test func atTheSameHeaviestWeightTheSetWithMoreRepsHoldsTheRecord() throws {
        let first = K.simple(day: -9, weight: 42.5, reps: [8])
        let better = K.simple(day: -6, weight: 42.5, reps: [10])
        let equal = K.simple(day: -3, weight: 42.5, reps: [10])
        let record = try #require(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [first, better, equal]).heaviestWeight)
        #expect(record.reps == 10)
        #expect(record.workoutID == better.id)
    }

    @Test func bestEstimatedOneRepMax() throws {
        let a = K.simple(day: -9, weight: 40, reps: [12])       // 56
        let b = K.simple(day: -6, weight: 45, reps: [6])        // 54
        let c = K.simple(day: -3, weight: 42.5, reps: [10])     // 56.67
        let record = try #require(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [a, b, c]).bestE1RM)
        #expect(record.kind == .bestE1RM)
        #expect(abs(record.value - 42.5 * (1 + 10.0 / 30)) < 1e-9)
        #expect(record.weightKg == 42.5)
        #expect(record.reps == 10)
        #expect(record.workoutID == c.id)
    }

    @Test func anEqualEstimateDoesNotTakeTheRecordOver() throws {
        let first = K.simple(day: -9, weight: 40, reps: [12])
        let second = K.simple(day: -6, weight: 40, reps: [12])
        let record = try #require(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [second, first]).bestE1RM)
        #expect(record.workoutID == first.id)
    }

    @Test func setsOfMoreThanFifteenRepsHaveNoEstimateButStillCountOtherwise() {
        let workout = K.simple(day: -3, weight: 20, reps: [20])
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [workout])
        #expect(records.bestE1RM == nil)
        #expect(records.heaviestWeight?.value == 20)
        #expect(records.bestReps(atWeightKg: 20)?.value == 20)
        #expect(!records.isEmpty)
    }

    @Test func bestRepsAtEachWeightHeaviestFirst() {
        let a = K.workout(day: -9, [K.entry(K.chestPress, [K.set(40, 10), K.set(40, 12), K.set(37.5, 12)])])
        let b = K.workout(day: -6, [K.entry(K.chestPress, [K.set(42.5, 8), K.set(40, 11), K.set(37.5, 14)])])
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [b, a])
        #expect(records.bestRepsAtWeight.map(\.weightKg) == [42.5, 40, 37.5])
        #expect(records.bestRepsAtWeight.map(\.value) == [8, 12, 14])
        #expect(records.bestRepsAtWeight.map(\.reps) == [8, 12, 14])
        #expect(records.bestRepsAtWeight.allSatisfy { $0.kind == .bestRepsAtWeight })
        #expect(records.bestReps(atWeightKg: 40)?.workoutID == a.id)
        #expect(records.bestReps(atWeightKg: 37.5)?.workoutID == b.id)
        #expect(records.bestReps(atWeightKg: 41) == nil)
    }

    @Test func theFirstSetToReachARepCountKeepsTheRecord() {
        let first = K.simple(day: -9, weight: 40, reps: [12])
        let second = K.simple(day: -6, weight: 40, reps: [12])
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [second, first])
        #expect(records.bestReps(atWeightKg: 40)?.workoutID == first.id)
    }

    @Test func weightsAreComparedToTheGram() {
        let a = K.simple(day: -9, weight: 40, reps: [10])
        let b = K.simple(day: -6, weight: 40.0000001, reps: [12])
        let c = K.simple(day: -3, weight: 40.25, reps: [9])
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [a, b, c])
        #expect(records.bestRepsAtWeight.count == 2)
        #expect(records.bestReps(atWeightKg: 40)?.value == 12)
        #expect(records.bestReps(atWeightKg: 40.25)?.value == 9)
    }

    @Test func warmUpsUnfinishedAndIncompleteSetsNeverHoldARecord() {
        let workout = K.workout(day: -3, [K.entry(K.chestPress, [
            K.set(100, 5, type: .warmup),
            K.set(90, 5, done: false),
            K.set(80, nil),
            K.set(nil, 30),
            K.set(70, 0),
            K.set(40, 12),
        ])])
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [workout])
        #expect(records.heaviestWeight?.value == 40)
        #expect(records.bestRepsAtWeight.map(\.weightKg) == [40])
        #expect(records.bestE1RM?.weightKg == 40)
    }

    @Test func dropAndFailureSetsCanHoldARecord() {
        let workout = K.workout(day: -3, [K.entry(K.chestPress, [K.set(40, 12), K.set(45, 5, type: .failure), K.set(30, 20, type: .drop)])])
        let records = PersonalRecords.records(of: K.chestPress, loadType: .total, in: [workout])
        #expect(records.heaviestWeight?.value == 45)
        #expect(records.bestReps(atWeightKg: 30)?.value == 20)
    }

    @Test func openWorkoutsAreNotHistory() {
        let open = K.workout(day: -1, status: .open, [K.entry(K.chestPress, K.sets(60, [12]))])
        #expect(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [open]).isEmpty)
    }

    @Test func recordsBeforeADate() {
        let early = K.simple(day: -9, weight: 40, reps: [12])
        let late = K.simple(day: -3, weight: 45, reps: [12])
        #expect(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [early, late], before: K.day(-3)).heaviestWeight?.value == 40)
        #expect(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [early, late], before: K.now).heaviestWeight?.value == 45)
        #expect(PersonalRecords.records(of: K.chestPress, loadType: .total, in: [early, late], before: K.day(-9)).isEmpty)
    }

    @Test func assistanceHeaviestIsTheLeastAssistance() throws {
        let a = K.simple(day: -9, K.assistedPullUp, weight: 30, reps: [8, 8])
        let b = K.workout(day: -6, [K.entry(K.assistedPullUp, [K.set(25, 6), K.set(27.5, 8)])])
        let c = K.simple(day: -3, K.assistedPullUp, weight: 27.5, reps: [9])
        let records = PersonalRecords.records(of: K.assistedPullUp, loadType: .assistance, in: [a, b, c])
        let heaviest = try #require(records.heaviestWeight)
        #expect(heaviest.value == 25)
        #expect(heaviest.reps == 6)
        #expect(heaviest.workoutID == b.id)
        #expect(records.bestE1RM == nil)
        // Least assistance first.
        #expect(records.bestRepsAtWeight.map(\.weightKg) == [25, 27.5, 30])
        #expect(records.bestRepsAtWeight.map(\.value) == [6, 9, 8])
        #expect(records.loadType == .assistance)
    }

    @Test func zeroAssistanceIsTheBestPossibleAssistanceRecord() {
        let a = K.simple(day: -9, K.assistedPullUp, weight: 10, reps: [8])
        let b = K.simple(day: -6, K.assistedPullUp, weight: 0, reps: [3])
        let records = PersonalRecords.records(of: K.assistedPullUp, loadType: .assistance, in: [a, b])
        #expect(records.heaviestWeight?.value == 0)
        #expect(records.heaviestWeight?.workoutID == b.id)
    }

    @Test func allRecordsByExercise() {
        let history = [
            K.workout(day: -9, [
                K.entry(K.chestPress, K.sets(40, [12])),
                K.entry(K.assistedPullUp, K.sets(30, [8])),
                K.entry(K.latPulldown, [K.set(50, 12, done: false)]),
            ]),
            K.workout(day: -6, [K.entry(K.chestPress, K.sets(42.5, [10])), K.entry(K.dumbbellRow, K.sets(20, [10]))]),
            K.workout(day: -1, status: .open, [K.entry(K.legPress, K.sets(100, [10]))]),
        ]
        let all = PersonalRecords.allRecords(in: history, loadTypes: loadTypes)
        #expect(Set(all.keys) == [K.chestPress, K.assistedPullUp, K.dumbbellRow])
        #expect(all[K.chestPress]?.heaviestWeight?.value == 42.5)
        #expect(all[K.assistedPullUp]?.loadType == .assistance)
        #expect(all[K.assistedPullUp]?.bestE1RM == nil)
        #expect(all[K.dumbbellRow]?.loadType == .perHand)
        #expect(all[K.chestPress] == PersonalRecords.records(of: K.chestPress, loadType: .total, in: history))
        #expect(PersonalRecords.allRecords(in: [], loadTypes: loadTypes).isEmpty)
    }

    @Test func anExerciseMissingFromTheTableIsReadAsTotal() {
        let history = [K.simple(day: -9, K.assistedPullUp, weight: 30, reps: [8]), K.simple(day: -6, K.assistedPullUp, weight: 25, reps: [8])]
        let all = PersonalRecords.allRecords(in: history, loadTypes: [:])
        #expect(all[K.assistedPullUp]?.loadType == .total)
        #expect(all[K.assistedPullUp]?.heaviestWeight?.value == 30)
    }

    @Test func kindsAreStableStrings() throws {
        #expect(PersonalRecordKind.allCases == [.heaviestWeight, .bestRepsAtWeight, .bestE1RM])
        #expect(PersonalRecordKind.allCases.map(\.rawValue) == ["heaviestWeight", "bestRepsAtWeight", "bestE1RM"])
        let data = try JSONEncoder().encode(PersonalRecordKind.allCases)
        #expect(try JSONDecoder().decode([PersonalRecordKind].self, from: data) == PersonalRecordKind.allCases)
        requireSendable(PersonalRecord.self)
        requireSendable(ExercisePersonalRecords.self)
        requireSendable(PersonalRecordEvent.self)
    }
}

@Suite("PersonalRecords: new records in a workout")
struct PersonalRecordsNewRecordsTests {
    @Test func theFirstEverSessionProducesNoRecord() {
        let first = K.simple(day: -1, weight: 40, reps: [12, 12, 11])
        #expect(events(first, []).isEmpty)
        #expect(events(first, [first]).isEmpty)
        // Other exercises in the history do not change that.
        #expect(events(first, [K.simple(day: -5, K.latPulldown, weight: 50, reps: [12])]).isEmpty)
    }

    @Test func aHeavierWeightIsARecordWithOldAndNewValue() throws {
        let before = K.simple(day: -7, weight: 40, reps: [12, 12, 12])
        let top = K.set(42.5, 10)
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [top, K.set(42.5, 9)])])
        let found = events(workout, [before, workout])
        let event = try #require(found.first { $0.kind == .heaviestWeight })
        #expect(event.exerciseID == K.chestPress)
        #expect(event.oldValue == 40)
        #expect(event.newValue == 42.5)
        #expect(event.change == 2.5)
        #expect(event.weightKg == 42.5)
        #expect(event.reps == 10)
        #expect(event.workoutID == workout.id)
        #expect(event.setID == top.id)
    }

    @Test func aHeavierWeightAlsoRaisesTheEstimateButANewWeightIsNoRepsRecord() {
        let before = K.simple(day: -7, weight: 40, reps: [12])            // e1RM 56
        let workout = K.simple(day: -1, weight: 42.5, reps: [10])         // e1RM 56.67
        let found = events(workout, [before])
        #expect(found.map(\.kind) == [.heaviestWeight, .bestE1RM])
        #expect(abs(found[1].oldValue - 56) < 1e-9)
        #expect(abs(found[1].newValue - 42.5 * (1 + 10.0 / 30)) < 1e-9)
        #expect(found[1].change > 0)
    }

    @Test func aHeavierWeightWithFewRepsIsOnlyAWeightRecord() {
        let before = K.simple(day: -7, weight: 40, reps: [12])            // e1RM 56
        let workout = K.simple(day: -1, weight: 42.5, reps: [5])          // e1RM 49.58
        #expect(events(workout, [before]).map(\.kind) == [.heaviestWeight])
    }

    @Test func moreRepsAtAKnownWeightIsARepsAndAnEstimateRecord() throws {
        let before = K.simple(day: -7, weight: 40, reps: [10, 10, 9])
        let best = K.set(40, 12)
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(40, 11), best, K.set(40, 10)])])
        let found = events(workout, [before])
        #expect(found.map(\.kind) == [.bestE1RM, .bestRepsAtWeight])
        let reps = try #require(found.last)
        #expect(reps.oldValue == 10)
        #expect(reps.newValue == 12)
        #expect(reps.change == 2)
        #expect(reps.weightKg == 40)
        #expect(reps.reps == 12)
        #expect(reps.setID == best.id)
    }

    @Test func equallingARecordIsNotANewRecord() {
        let before = K.simple(day: -7, weight: 40, reps: [12, 12, 12])
        let workout = K.simple(day: -1, weight: 40, reps: [12, 12, 12])
        #expect(events(workout, [before]).isEmpty)
    }

    @Test func aWorseSessionProducesNothing() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        #expect(events(K.simple(day: -1, weight: 40, reps: [10, 9]), [before]).isEmpty)
        #expect(events(K.simple(day: -1, weight: 37.5, reps: [12]), [before]).isEmpty)
    }

    @Test func aWeightUsedForTheFirstTimeIsNoRepsRecord() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        // Lighter weight never used before, lots of reps: no "best reps at a weight" event, and
        // 37.5 x 15 = 56.25 beats the old estimate of 56.
        let workout = K.simple(day: -1, weight: 37.5, reps: [15])
        #expect(events(workout, [before]).map(\.kind) == [.bestE1RM])
    }

    @Test func onlyOneEventPerRecordEvenWhenSeveralSetsBeatIt() {
        let before = K.simple(day: -7, weight: 40, reps: [10])
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(42.5, 8), K.set(45, 6), K.set(40, 11), K.set(40, 12)])])
        let found = events(workout, [before])
        #expect(found.count { $0.kind == .heaviestWeight } == 1)
        #expect(found.count { $0.kind == .bestE1RM } == 1)
        #expect(found.count { $0.kind == .bestRepsAtWeight } == 1)
        #expect(found.first { $0.kind == .heaviestWeight }?.newValue == 45)
        #expect(found.first { $0.kind == .heaviestWeight }?.oldValue == 40)
        #expect(found.first { $0.kind == .bestRepsAtWeight }?.newValue == 12)
        #expect(found.first { $0.kind == .bestE1RM }?.weightKg == 40) // 40 x 12 = 56 beats 45 x 6 = 54
    }

    @Test func repsRecordsAtSeveralWeightsAreListedHeaviestFirst() {
        let before = K.workout(day: -7, [K.entry(K.chestPress, [K.set(40, 10), K.set(37.5, 10), K.set(35, 12)])])
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(35, 13), K.set(40, 11), K.set(37.5, 10)])])
        let reps = events(workout, [before]).filter { $0.kind == .bestRepsAtWeight }
        #expect(reps.map(\.weightKg) == [40, 35])
        #expect(reps.map(\.oldValue) == [10, 12])
        #expect(reps.map(\.newValue) == [11, 13])
    }

    @Test func theWorkoutIsComparedOnlyWithWhatCameBeforeIt() {
        let old = K.simple(day: -14, weight: 40, reps: [12])
        let workout = K.simple(day: -7, weight: 42.5, reps: [12])
        let newer = K.simple(day: -1, weight: 50, reps: [12])
        // Looking at the old workout again still shows the record it set back then.
        let found = events(workout, [newer, workout, old])
        #expect(found.first { $0.kind == .heaviestWeight }?.oldValue == 40)
        #expect(found.first { $0.kind == .heaviestWeight }?.newValue == 42.5)
    }

    @Test func theWorkoutNeedNotBeFinished() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        let open = K.workout(day: 0, status: .open, [K.entry(K.chestPress, [K.set(42.5, 12), K.set(45, 12, done: false)])])
        let found = events(open, [before, open])
        #expect(found.first { $0.kind == .heaviestWeight }?.newValue == 42.5)
    }

    @Test func otherOpenWorkoutsAreNotHistory() {
        let abandoned = K.workout(day: -7, status: .open, [K.entry(K.chestPress, K.sets(40, [12]))])
        #expect(events(K.simple(day: -1, weight: 45, reps: [12]), [abandoned]).isEmpty)
    }

    @Test func warmUpsAndIncompleteSetsNeverSetARecord() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [
            K.set(60, 5, type: .warmup),
            K.set(50, nil),
            K.set(55, 12, done: false),
            K.set(40, 12),
        ])])
        #expect(events(workout, [before]).isEmpty)
    }

    @Test func aFailureSetCanSetARecord() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(40, 12), K.set(40, 14, type: .failure)])])
        #expect(events(workout, [before]).map(\.kind) == [.bestE1RM, .bestRepsAtWeight])
    }

    @Test func historyOfWarmUpsOnlyIsNotABaseline() {
        let warmups = K.workout(day: -7, [K.entry(K.chestPress, [K.set(20, 10, type: .warmup)])])
        #expect(events(K.simple(day: -1, weight: 40, reps: [12]), [warmups]).isEmpty)
    }

    @Test func assistanceLessAssistanceIsTheRecord() throws {
        let before = K.simple(day: -7, K.assistedPullUp, weight: 30, reps: [8, 8])
        let workout = K.simple(day: -1, K.assistedPullUp, weight: 27.5, reps: [6])
        let found = events(workout, [before])
        #expect(found.map(\.kind) == [.heaviestWeight])
        let event = try #require(found.first)
        #expect(event.oldValue == 30)
        #expect(event.newValue == 27.5)
        #expect(event.change == -2.5)
    }

    @Test func assistanceMoreAssistanceIsNeverARecord() {
        let before = K.simple(day: -7, K.assistedPullUp, weight: 30, reps: [8])
        #expect(events(K.simple(day: -1, K.assistedPullUp, weight: 32.5, reps: [12]), [before]).isEmpty)
    }

    @Test func assistanceMoreRepsAtTheSameAssistanceIsARepsRecordWithoutEstimate() {
        let before = K.simple(day: -7, K.assistedPullUp, weight: 30, reps: [8])
        let found = events(K.simple(day: -1, K.assistedPullUp, weight: 30, reps: [10]), [before])
        #expect(found.map(\.kind) == [.bestRepsAtWeight])
        #expect(found.first?.oldValue == 8)
        #expect(found.first?.newValue == 10)
    }

    @Test func eventsFollowTheWorkoutOrderAndSkipFirstTimeExercises() {
        let before = K.workout(day: -7, [
            K.entry(K.chestPress, K.sets(40, [12])),
            K.entry(K.dumbbellRow, K.sets(20, [10])),
        ])
        let workout = K.workout(day: -1, [
            K.entry(K.dumbbellRow, K.sets(22.5, [10]), order: 0),
            K.entry(K.legPress, K.sets(120, [10]), order: 1),          // first time: no event
            K.entry(K.chestPress, K.sets(42.5, [12]), order: 2),
        ])
        let found = events(workout, [before])
        #expect(found.map(\.exerciseID) == [K.dumbbellRow, K.dumbbellRow, K.chestPress, K.chestPress])
        #expect(found.map(\.kind) == [.heaviestWeight, .bestE1RM, .heaviestWeight, .bestE1RM])
        #expect(!found.contains { $0.exerciseID == K.legPress })
    }

    @Test func theSameExerciseTwiceInTheWorkoutIsJudgedOnce() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        let workout = K.workout(day: -1, [
            K.entry(K.chestPress, K.sets(42.5, [10]), order: 0),
            K.entry(K.latPulldown, K.sets(50, [12]), order: 1),
            K.entry(K.chestPress, K.sets(45, [8]), order: 2),
        ])
        let found = events(workout, [before])
        #expect(found.count { $0.kind == .heaviestWeight } == 1)
        #expect(found.first { $0.kind == .heaviestWeight }?.newValue == 45)
    }

    @Test func aWorkoutWithoutDoneSetsProducesNothing() {
        let before = K.simple(day: -7, weight: 40, reps: [12])
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(45, 12, done: false)])])
        #expect(events(workout, [before]).isEmpty)
        #expect(events(K.workout(day: -1, []), [before]).isEmpty)
    }

    @Test func aTinyDifferenceFromUnitConversionIsNotARecord() {
        // 90 lb typed twice, stored through two slightly different computations.
        let before = K.simple(day: -7, weight: Units.kilograms(fromPounds: 90), reps: [10])
        let workout = K.simple(day: -1, weight: 90 * 0.45359237 + 1e-9, reps: [10])
        #expect(events(workout, [before]).isEmpty)
    }

    @Test func oldValueIsNeverMissing() {
        let before = K.simple(day: -7, weight: 20, reps: [20])            // no estimate: more than 15 reps
        let workout = K.simple(day: -1, weight: 22.5, reps: [12])         // first set with an estimate
        let found = events(workout, [before])
        // The heaviest weight is beaten; the first estimate ever is a baseline, not a record.
        #expect(found.map(\.kind) == [.heaviestWeight])
    }
}
