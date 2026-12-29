import Foundation
import Testing
@testable import LiftCore

private typealias K = ProgressionKit

// MARK: - Rule 1: which session is compared

@Suite("Progression rule 1: same workout first, else anywhere")
struct ProgressionRule1Tests {
    @Test func sameDaySessionIsPreferredOverANewerOneElsewhere() {
        let sameDay = K.simple(day: -7, weight: 40, reps: [12, 12, 12], planDay: K.upperA)
        let otherDay = K.simple(day: -3, weight: 50, reps: [8, 8, 8], planDay: K.upperB)
        let suggestion = K.suggest([otherDay, sameDay])
        #expect(suggestion.basedOnWorkoutID == sameDay.id)
        #expect(suggestion.comparedSameDay)
        #expect(suggestion.weightKg == 42.5)
    }

    @Test func fallsBackToTheLastSessionAnywhere() {
        let older = K.simple(day: -10, weight: 37.5, reps: [12, 12, 12], planDay: K.upperB)
        let newer = K.simple(day: -3, weight: 40, reps: [11, 10, 10], planDay: K.upperB)
        let suggestion = K.suggest([older, newer], planDay: K.upperA)
        #expect(suggestion.basedOnWorkoutID == newer.id)
        #expect(!suggestion.comparedSameDay)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
    }

    @Test func aWorkoutOutsideThePlanComparesWithTheLastSessionAnywhere() {
        let planned = K.simple(day: -7, weight: 40, reps: [12, 12, 12], planDay: K.upperA)
        let adHoc = K.simple(day: -2, weight: 42.5, reps: [10, 10, 10], planDay: nil)
        let suggestion = K.suggest([planned, adHoc], planDay: nil)
        #expect(suggestion.basedOnWorkoutID == adHoc.id)
        #expect(!suggestion.comparedSameDay)
    }

    @Test func aSessionWithoutPlanDayIsNotTheSameDayOfAPlannedWorkout() {
        let adHoc = K.simple(day: -2, weight: 42.5, reps: [10, 10, 10], planDay: nil)
        let suggestion = K.suggest([adHoc], planDay: K.upperA)
        #expect(suggestion.basedOnWorkoutID == adHoc.id)
        #expect(!suggestion.comparedSameDay)
    }

    @Test func theNewestSameDaySessionIsUsed() {
        let oldest = K.simple(day: -21, weight: 35, reps: [12, 12, 12])
        let middle = K.simple(day: -14, weight: 37.5, reps: [12, 12, 12])
        let newest = K.simple(day: -7, weight: 40, reps: [10, 10, 10])
        for history in [[oldest, middle, newest], [newest, oldest, middle], [middle, newest, oldest]] {
            let suggestion = K.suggest(history)
            #expect(suggestion.basedOnWorkoutID == newest.id)
            #expect(suggestion.weightKg == 40)
        }
    }

    @Test func anOpenWorkoutIsNeverHistory() {
        let done = K.simple(day: -7, weight: 40, reps: [10, 10, 10])
        let open = K.workout(day: -1, status: .open, [K.entry(K.chestPress, K.sets(45, [12, 12, 12]))])
        let suggestion = K.suggest([done, open])
        #expect(suggestion.basedOnWorkoutID == done.id)
        #expect(K.suggest([open]).kind == .firstTime)
    }

    @Test func workoutsStartedAtOrAfterTheGivenInstantAreIgnored() {
        let past = K.simple(day: -7, weight: 40, reps: [10, 10, 10])
        let atNow = K.simple(day: 0, weight: 45, reps: [12, 12, 12])
        let future = K.simple(day: 3, weight: 47.5, reps: [12, 12, 12])
        let suggestion = K.suggest([future, atNow, past])
        #expect(suggestion.basedOnWorkoutID == past.id)
    }

    @Test func aSameDayWorkoutInWhichTheExerciseWasSkippedIsPassedOver() {
        let withExercise = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let skipped = K.workout(day: -7, [
            K.entry(K.latPulldown, K.sets(50, [12, 12, 12])),
            K.entry(K.chestPress, []),
        ])
        let suggestion = K.suggest([withExercise, skipped])
        #expect(suggestion.basedOnWorkoutID == withExercise.id)
        #expect(suggestion.comparedSameDay)
    }

    @Test func aSessionNeedsAtLeastOneDoneWorkingSet() {
        let real = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let onlyWarmUpsAndUnticked = K.workout(day: -7, [
            K.entry(K.chestPress, [
                K.set(20, 10, type: .warmup),
                K.set(45, 12, type: .drop),
                K.set(45, 12, type: .failure),
                K.set(45, 12, done: false),
            ]),
        ])
        #expect(K.suggest([real, onlyWarmUpsAndUnticked]).basedOnWorkoutID == real.id)
        #expect(K.suggest([onlyWarmUpsAndUnticked]).kind == .firstTime)
    }

    @Test func aSkippedSameDaySessionDoesNotForceTheFallbackToAnotherDay() {
        // Same day two weeks ago has the exercise; the other day did it more recently.
        let sameDayOld = K.simple(day: -14, weight: 40, reps: [12, 12, 12], planDay: K.upperA)
        let otherDayNew = K.simple(day: -3, weight: 30, reps: [12, 12, 12], planDay: K.upperB)
        let sameDaySkipped = K.workout(day: -7, planDay: K.upperA, [K.entry(K.latPulldown, K.sets(50, [10]))])
        let suggestion = K.suggest([sameDayOld, otherDayNew, sameDaySkipped])
        #expect(suggestion.basedOnWorkoutID == sameDayOld.id)
        #expect(suggestion.comparedSameDay)
    }

    @Test func otherExercisesInTheWorkoutDoNotMatter() {
        let workout = K.workout(day: -7, [
            K.entry(K.latPulldown, K.sets(60, [12, 12, 12], rir: 0)),
            K.entry(K.chestPress, K.sets(40, [12, 12, 12], rir: 3)),
            K.entry(K.dumbbellRow, K.sets(20, [8, 8], rir: nil)),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 42.5)
    }

    @Test func theExerciseLoggedTwiceInOneWorkoutIsOneSession() {
        // 2 sets in the planned slot and 1 more added later: together 3 done working sets.
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, K.sets(40, [12, 12])),
            K.entry(K.latPulldown, K.sets(60, [12, 12, 12])),
            K.entry(K.chestPress, K.sets(40, [12])),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .increase)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2))
    }
}

// MARK: - Rules 2 and 3: the increase

@Suite("Progression rules 2 and 3: one step up, bottom of the range")
struct ProgressionRule2And3Tests {
    @Test func allPlannedSetsAtTheTopWithRIRTwoGiveOneStepUp() {
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 2)
        let suggestion = K.suggest([last])
        #expect(suggestion == Suggestion(
            kind: .increase,
            weightKg: 42.5,
            repsLow: 10,
            repsHigh: 10,
            reason: .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2),
            alternativeWeightKg: nil,
            exceedsRecommendedIncreases: false,
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
        #expect(suggestion.isIncrease)
    }

    @Test(arguments: [2.0, 2.5, 3.0, 3.5, 4.0])
    func anyLowestRIRFromTwoUpAllowsTheIncrease(rir: Double) {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: rir)])
        #expect(suggestion.kind == .increase)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: rir))
    }

    @Test func theLowestRIROfTheSetsIsReported() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12, rir: 4), K.set(40, 12, rir: 3), K.set(40, 12, rir: 2.5)]),
        ])
        #expect(K.suggest([workout]).reason == .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2.5))
    }

    @Test func repsAboveTheTopOfTheRangeCountAsReachingIt() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [15, 13, 12])])
        #expect(suggestion.kind == .increase)
    }

    @Test func afterAnIncreaseTheTargetIsTheBottomOfTheRange() {
        let target = K.target(repMin: 12, repMax: 15, step: 5)
        let suggestion = K.suggest([K.simple(day: -7, weight: 60, reps: [15, 15, 15])], target: target)
        #expect(suggestion.weightKg == 65)
        #expect(suggestion.repsLow == 12)
        #expect(suggestion.repsHigh == 12)
    }

    @Test(arguments: [(1.0, 16.0), (2.0, 17.0), (2.5, 17.5), (4.0, 19.0), (5.0, 20.0), (1.25, 16.25)])
    func theIncreaseIsExactlyOneStep(step: Double, expected: Double) {
        let target = K.target(step: step)
        let suggestion = K.suggest([K.simple(day: -7, weight: 15, reps: [12, 12, 12])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == expected)
    }

    @Test func theStepIsTakenFromTheLoggedWeightAndNotSnappedToAGrid() {
        // A stack that runs 7, 12, 17 kg with a 5 kg step: from 12 the next plate is 17, not 15 or 20.
        let stack = K.suggest([K.simple(day: -7, weight: 12, reps: [12, 12, 12])], target: K.target(step: 5))
        #expect(stack.weightKg == 17)
        // A logged weight between plates stays as logged and moves by one whole step.
        let odd = K.suggest([K.simple(day: -7, weight: 41, reps: [12, 12, 12])])
        #expect(odd.weightKg == 43.5)
    }

    @Test func theSteppedWeightHasNoFloatingPointNoise() {
        let target = K.target(step: 0.1)
        let suggestion = K.suggest([K.simple(day: -7, weight: 0.2, reps: [12, 12, 12])], target: target)
        #expect(suggestion.weightKg == 0.3)
    }

    @Test func aWeightEnteredInPoundsStepsByTheStepInKilograms() throws {
        let ninetyPounds = Units.kilograms(fromPounds: 90)
        let fivePounds = Units.kilograms(fromPounds: 5)
        let target = K.target(step: fivePounds)
        let suggestion = K.suggest([K.simple(day: -7, weight: ninetyPounds, reps: [12, 12, 12])], target: target)
        let weight = try #require(suggestion.weightKg)
        #expect(Units.displayValue(kilograms: weight, in: .lb) == 95)
    }

    @Test func aZeroWeightCanBeSteppedUp() {
        // A body-weight exercise logged with 0 kg: the first added load is one step.
        let suggestion = K.suggest([K.simple(day: -7, weight: 0, reps: [12, 12, 12])], target: K.target(step: 2))
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 2)
    }

    @Test func twoPlannedSetsNeedTwoSetsAtTheTop() {
        let target = K.target(planned: 2)
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.reason == .allSetsAtTop(sets: 2, topReps: 12, lowestRIR: 2))
    }

    @Test func oneSetBelowTheTopKeepsTheWeight() {
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 11])
        let suggestion = K.suggest([last])
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 40,
            repsLow: 10,
            repsHigh: 12,
            reason: .repsBelowTop(setsAtTop: 2, sets: 3, topReps: 12),
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
    }

    @Test func noSetAtTheTopKeepsTheWeight() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [10, 10, 9], rir: 3)])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 12))
    }

    @Test func onHoldTheTargetRepsAreTheWholeRange() {
        let target = K.target(repMin: 15, repMax: 18, step: 1)
        let suggestion = K.suggest([K.simple(day: -7, weight: 8, reps: [18, 17, 15])], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.repsLow == 15)
        #expect(suggestion.repsHigh == 18)
    }

    @Test func aLoggedWeightIsNeverChangedOnHold() {
        let logged = Units.kilograms(fromPounds: 92.5) // 41.957… kg, far from any 2.5 kg grid
        let suggestion = K.suggest([K.simple(day: -7, weight: logged, reps: [11, 10, 10])])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == logged)
    }

    @Test func theSessionIsJudgedAgainstTheTargetsInForceNow() {
        // Logged as 3 × 10–12; the plan now says 12–15, so 12 reps are no longer the top.
        let last = K.workout(day: -7, [K.entry(K.chestPress, K.sets(40, [12, 12, 12]), repMin: 10, repMax: 12)])
        let raised = K.suggest([last], target: K.target(repMin: 12, repMax: 15))
        #expect(raised.kind == .hold)
        #expect(raised.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 15))
        #expect(raised.repsLow == 12)
        #expect(raised.repsHigh == 15)
        // And the other way round: the plan now says 8–10, so 10 reps reach the top.
        let lowered = K.suggest(
            [K.workout(day: -7, [K.entry(K.chestPress, K.sets(40, [10, 10, 10]), repMin: 10, repMax: 12)])],
            target: K.target(repMin: 8, repMax: 10)
        )
        #expect(lowered.kind == .increase)
        #expect(lowered.repsLow == 8)
    }

    @Test func theStepInForceNowIsUsedNotTheOneCapturedInTheSession() {
        let last = K.workout(day: -7, [K.entry(K.chestPress, K.sets(40, [12, 12, 12]), step: 2.5)])
        #expect(K.suggest([last], target: K.target(step: 5)).weightKg == 45)
    }
}

// MARK: - Rule 4: low RIR

@Suite("Progression rule 4: lowest RIR below 2 keeps the weight")
struct ProgressionRule4Tests {
    @Test(arguments: [0.0, 0.5, 1.0, 1.5])
    func anRIRBelowTwoKeepsTheWeightEvenWithAllSetsAtTheTop(rir: Double) {
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: rir)
        let suggestion = K.suggest([last])
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 40,
            repsLow: 10,
            repsHigh: 12,
            reason: .lowRIR(lowestRIR: rir),
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
    }

    @Test func oneHardSetIsEnough() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12, rir: 3), K.set(40, 12, rir: 2), K.set(40, 12, rir: 1.5)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1.5))
    }

    @Test func aLowRIRIsReportedBeforeRepsBelowTheTop() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [11, 10, 9], rir: 1)])
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
    }

    @Test func aRecordedLowRIRIsReportedBeforeMissingSets() {
        // One of three sets done, at RIR 1: the answer is "keep" whatever the missing sets were.
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12], rir: 1)])
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
    }

    @Test func aRecordedLowRIRIsReportedBeforeAMissingRIR() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12, rir: nil), K.set(40, 12, rir: 1), K.set(40, 12, rir: nil)]),
        ])
        #expect(K.suggest([workout]).reason == .lowRIR(lowestRIR: 1))
    }

    @Test func theRIROfALighterBackOffSetIsJudgedToo() {
        // SPEC rule 4: "If the lowest RIR was 1 or lower: keep the weight". The lowest RIR of the
        // session is the lowest of any done working set, also of a lighter set taken to failure.
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12, rir: 2), K.set(40, 12, rir: 2), K.set(30, 20, rir: 0)]),
        ])
        let suggestion = K.suggest([workout], target: K.target(planned: 2))
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .lowRIR(lowestRIR: 0))
    }

    @Test func aLighterBackOffSetWithRoomLeftDoesNotStopTheIncrease() {
        // The reps of the lighter set are not judged (it is not a top set); its RIR is fine.
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12, rir: 2), K.set(40, 12, rir: 2), K.set(30, 8, rir: 3)]),
        ])
        let suggestion = K.suggest([workout], target: K.target(planned: 2))
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 42.5)
    }

    @Test func setsThatAreNotWorkingSetsDoNotLowerTheRIR() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [
                K.set(20, 10, rir: 0, type: .warmup),
                K.set(40, 12, rir: 2),
                K.set(40, 12, rir: 2),
                K.set(40, 12, rir: 2),
                K.set(30, 15, rir: 0, type: .drop),
                K.set(40, 6, rir: 0, type: .failure),
                K.set(40, 12, rir: 0, done: false),
            ]),
        ])
        #expect(K.suggest([workout]).kind == .increase)
    }
}

// MARK: - Rule 5: something is missing

@Suite("Progression rule 5: missing RIR, sets, weight or reps keeps the weight and says what")
struct ProgressionRule5Tests {
    @Test func aBlankRIROnOneSetKeepsTheWeightAndIsNotReadAsZero() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12, rir: 3), K.set(40, 12, rir: nil), K.set(40, 12, rir: 2)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 40,
            repsLow: 10,
            repsHigh: 12,
            reason: .missingRIR(missing: 1, sets: 3),
            basedOnWorkoutID: workout.id,
            comparedSameDay: true
        ))
    }

    @Test func allRIRBlankIsMissingNotLow() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: nil)])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .missingRIR(missing: 3, sets: 3))
        #expect(ProgressionEngine.assess(
            History.sessions(of: K.chestPress, in: [K.simple(day: -7, weight: 40, reps: [12], rir: nil)])[0],
            against: K.target()
        ).lowestRIR == nil)
    }

    @Test func aBlankRIRWithRepsBelowTheTopIsStillReportedAsMissing() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [10, 10, 10], rir: nil)])
        #expect(suggestion.reason == .missingRIR(missing: 3, sets: 3))
    }

    @Test func fewerDoneWorkingSetsThanPlannedKeepsTheWeight() {
        let last = K.simple(day: -7, weight: 40, reps: [12, 12], rir: 3)
        let suggestion = K.suggest([last])
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 40,
            repsLow: 10,
            repsHigh: 12,
            reason: .missingSets(done: 2, planned: 3),
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
    }

    @Test func aSetThatIsNotMarkedDoneIsMissing() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(40, 12), K.set(40, 12, done: false)]),
        ])
        #expect(K.suggest([workout]).reason == .missingSets(done: 2, planned: 3))
    }

    @Test func warmUpDropAndFailureSetsAreNotWorkingSets() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [
                K.set(20, 12, type: .warmup),
                K.set(40, 12),
                K.set(40, 12, type: .drop),
                K.set(40, 12, type: .failure),
            ]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .missingSets(done: 1, planned: 3))
    }

    @Test func missingSetsAreReportedBeforeAMissingRIR() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12], rir: nil)])
        #expect(suggestion.reason == .missingSets(done: 2, planned: 3))
    }

    @Test func missingRepsKeepTheWeightAndAreNamed() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, nil, 12])])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .missingReps(missing: 1, sets: 3))
    }

    @Test func aMissingWeightKeepsTheKnownWeightAndIsNamed() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(nil, 12), K.set(40, 12)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .missingWeight(missing: 1, sets: 3))
    }

    @Test func noWeightAtAllLeavesTheWeightBlank() {
        let last = K.simple(day: -7, weight: nil, reps: [12, 12, 12])
        let suggestion = K.suggest([last])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == nil)
        #expect(suggestion.reason == .missingWeight(missing: 3, sets: 3))
        #expect(suggestion.repsLow == 10)
        #expect(suggestion.repsHigh == 12)
        #expect(suggestion.basedOnWorkoutID == last.id)
    }

    @Test func aMissingWeightIsReportedBeforeMissingRepsAndRIR() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(nil, nil, rir: nil), K.set(40, nil, rir: nil), K.set(40, 12, rir: nil)]),
        ])
        #expect(K.suggest([workout]).reason == .missingWeight(missing: 1, sets: 3))
    }

    @Test func missingRepsAreReportedBeforeAMissingRIR() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, nil, rir: nil), K.set(40, 12, rir: nil), K.set(40, 12, rir: 3)]),
        ])
        #expect(K.suggest([workout]).reason == .missingReps(missing: 1, sets: 3))
    }

    @Test func aBlankRIROnALighterWorkingSetIsStillMissing() {
        // Completeness is judged on every done working set, also the lighter ones.
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(30, 12, rir: nil), K.set(40, 12), K.set(40, 12), K.set(40, 12)]),
        ])
        #expect(K.suggest([workout]).reason == .missingRIR(missing: 1, sets: 4))
    }

    @Test func theNewReasonsHaveAPinnedJSONFormat() throws {
        let weight = SuggestionReason.missingWeight(missing: 1, sets: 3)
        let reps = SuggestionReason.missingReps(missing: 2, sets: 3)
        #expect(try TestJSON.string(weight) == #"{"code":"missingWeight","missing":1,"sets":3}"#)
        #expect(try TestJSON.string(reps) == #"{"code":"missingReps","missing":2,"sets":3}"#)
        #expect(try TestJSON.roundTrip(weight) == weight)
        #expect(try TestJSON.roundTrip(reps) == reps)
        #expect(weight.code == "missingWeight")
        #expect(reps.code == "missingReps")
        #expect(weight != .missingRIR(missing: 1, sets: 3))
        let incomplete = try TestJSON.decode(SuggestionReason.self, from: #"{"code":"missingReps","sets":3}"#)
        #expect(incomplete == .unspecified)
    }
}

// MARK: - Mixed weights and extra sets

@Suite("Progression: mixed weights and extra sets")
struct ProgressionMixedWeightTests {
    @Test func theReferenceWeightIsTheHeaviestDoneWorkingSet() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [
                K.set(60, 5, type: .warmup),      // heavier, but not a working set
                K.set(37.5, 12),
                K.set(40, 10),
                K.set(42.5, 8),
                K.set(50, 3, done: false),         // heavier, but not done
                K.set(47.5, 6, type: .failure),    // heavier, but not a working set
            ]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 42.5)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 12))
    }

    @Test func aBackOffSetIsNotMissingButDoesNotCountAsReachingTheTop() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(40, 12), K.set(37.5, 12)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 2, sets: 3, topReps: 12))
    }

    @Test func aRampUpSetBeforeAllPlannedSetsAtTheTopStillEarnsTheStep() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(35, 12, rir: 4), K.set(40, 12), K.set(40, 12), K.set(40, 12)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 42.5)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2))
    }

    @Test func aHeavierExtraSetBecomesTheReferenceWeight() {
        // The lifter already tried 42.5 kg: next time work at 42.5 kg, no further step.
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(40, 12), K.set(40, 12), K.set(42.5, 10)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 42.5)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 12))
    }

    @Test func weightsThatDifferOnlyByFloatingPointNoiseAreTheSameWeight() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(40.0000001, 12), K.set(39.9999999, 12)]),
        ])
        #expect(K.suggest([workout]).kind == .increase)
    }

    @Test func moreSetsThanPlannedAllAtTheTopEarnTheStep() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12, 12])])
        #expect(suggestion.kind == .increase)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2))
    }

    @Test func anExtraSetBelowTheTopDoesNotTakeTheStepAway() {
        // Three planned sets reached 12; the fourth, extra set only got 9.
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12, 9])])
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 42.5)
    }

    @Test func anExtraSetWithALowRIRKeepsTheWeight() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(40, 12), K.set(40, 12), K.set(40, 10, rir: 1)]),
        ])
        let suggestion = K.suggest([workout])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
    }

    @Test func anExtraSetWithoutRIRIsReportedAsMissing() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(40, 12), K.set(40, 12), K.set(40, 12), K.set(40, 12, rir: nil)]),
        ])
        #expect(K.suggest([workout]).reason == .missingRIR(missing: 1, sets: 4))
    }

    @Test func moreSetsThanPlannedButTooFewAtTheTopKeepTheWeight() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 11, 12, 10])])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 2, sets: 3, topReps: 12))
    }

    @Test func assessmentReportsTheFactsOfAMixedSession() {
        let workout = K.workout(day: -7, [
            K.entry(K.chestPress, [
                K.set(20, 10, rir: nil, type: .warmup),
                K.set(35, 12, rir: nil),
                K.set(40, 12, rir: 2.5),
                K.set(40, 11, rir: 1.5),
                K.set(40, nil, rir: 3),
                K.set(nil, 12, rir: 3),
            ]),
        ])
        let session = History.sessions(of: K.chestPress, in: [workout])[0]
        let assessment = ProgressionEngine.assess(session, against: K.target())
        #expect(assessment.doneSets == 5)
        #expect(assessment.plannedSets == 3)
        #expect(assessment.referenceWeightKg == 40)
        #expect(assessment.topSets == 3)
        #expect(assessment.setsAtTop == 1)
        #expect(assessment.topReps == 12)
        #expect(assessment.lowestRIR == 1.5)
        #expect(assessment.missingRIR == 1)
        #expect(assessment.missingWeight == 1)
        #expect(assessment.missingReps == 1)
        #expect(!assessment.hasMissingSets)
        #expect(!assessment.isComplete)
        #expect(!assessment.allPlannedSetsAtTop)
    }
}

// MARK: - Assistance exercises

@Suite("Progression: assistance exercises (less weight is progress)")
struct ProgressionAssistanceTests {
    private let target = K.target(K.assistedPullUp, loadType: .assistance, repMin: 6, repMax: 10, step: 5)

    private func history(_ weight: Double, _ reps: [Int?], rir: Double? = 2, day: Int = -7) -> WorkoutRecord {
        K.simple(day: day, K.assistedPullUp, weight: weight, reps: reps, rir: rir)
    }

    @Test func theIncreaseIsOneStepLessAssistance() {
        let suggestion = K.suggest([history(30, [10, 10, 10])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 25)
        #expect(suggestion.repsLow == 6)
        #expect(suggestion.repsHigh == 6)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 10, lowestRIR: 2))
    }

    @Test func assistanceNeverGoesBelowZero() {
        let suggestion = K.suggest([history(3, [10, 10, 10])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 0)
    }

    @Test func atZeroAssistanceThereIsNoFurtherStep() {
        let suggestion = K.suggest([history(0, [10, 10, 10])], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 0)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 10, lowestRIR: 2))
        #expect(suggestion.repsLow == 6)
        #expect(suggestion.repsHigh == 10)
    }

    @Test func holdKeepsTheAssistance() {
        let suggestion = K.suggest([history(30, [10, 9, 8])], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 30)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 1, sets: 3, topReps: 10))
    }

    @Test func theReferenceWeightIsTheLowestAssistance() {
        let workout = K.workout(day: -7, [
            K.entry(K.assistedPullUp, [K.set(25, 8), K.set(30, 10), K.set(30, 10)]),
        ])
        let suggestion = K.suggest([workout], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 25)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 10))
    }

    @Test func setsWithMoreAssistanceAreNotTopSets() {
        // Three sets at the least assistance reach the top; an easier fourth set does not matter.
        let workout = K.workout(day: -7, [
            K.entry(K.assistedPullUp, [K.set(25, 10), K.set(25, 10), K.set(25, 10), K.set(35, 6)]),
        ])
        let suggestion = K.suggest([workout], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 20)
    }

    @Test func aLowRIROnASetWithMoreAssistanceKeepsTheAssistance() {
        // The lowest RIR is the lowest of any done working set (SPEC rule 4).
        let workout = K.workout(day: -7, [
            K.entry(K.assistedPullUp, [K.set(25, 10), K.set(25, 10), K.set(25, 10), K.set(35, 10, rir: 0)]),
        ])
        let suggestion = K.suggest([workout], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 25)
        #expect(suggestion.reason == .lowRIR(lowestRIR: 0))
    }

    @Test func lowRIRKeepsTheAssistance() {
        let suggestion = K.suggest([history(30, [10, 10, 10], rir: 1)], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 30)
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
    }

    @Test func ruleSixOffersThePreviousHigherAssistance() {
        let before = history(30, [10, 10, 10], day: -14)
        let last = history(25, [7, 6, 6], rir: 1, day: -7)
        let suggestion = K.suggest([before, last], target: target)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 25)
        #expect(suggestion.alternativeWeightKg == 30)
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
    }

    @Test func moreAssistanceThanBeforeIsNotAnIncrease() {
        let before = history(25, [10, 10, 10], day: -14)
        let last = history(30, [10, 10, 10], rir: 1, day: -7)
        let suggestion = K.suggest([before, last], target: target)
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func aBlankRIRIsMissingForAssistanceToo() {
        let suggestion = K.suggest([history(30, [10, 10, 10], rir: nil)], target: target)
        #expect(suggestion.reason == .missingRIR(missing: 3, sets: 3))
        #expect(suggestion.weightKg == 30)
    }

    @Test func notFeelingWellHidesTheStep() {
        let suggestion = K.suggest([history(30, [10, 10, 10])], target: target, notFeelingWell: true)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 30)
        #expect(suggestion.reason == .notFeelingWell)
    }

    @Test func aLighterWeekMeansMoreAssistance() {
        let suggestion = K.suggest([history(40, [10, 10, 10])], target: target, isDeload: true)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 45)
        #expect(suggestion.reason == .deloadWeek)
    }

    @Test(arguments: [LoadType.total, .perHand, .perLeg, .platesOnly])
    func everyOtherLoadTypeStepsUp(loadType: LoadType) {
        let target = K.target(loadType: loadType)
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.weightKg == 42.5)
    }
}

// MARK: - Rule 6

@Suite("Progression rule 6: an increase that was too hard offers the previous weight")
struct ProgressionRule6Tests {
    @Test func anIncreaseWithRIRBelowTwoKeepsTheWeightAndOffersThePreviousOne() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1)
        let suggestion = K.suggest([before, last])
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 42.5,
            repsLow: 10,
            repsHigh: 12,
            reason: .increaseTooHard(lowestRIR: 1),
            alternativeWeightKg: 40,
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
    }

    @Test func itAlsoAppliesWhenTheRepsStillReachedTheTop() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [12, 12, 12], rir: 0.5)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 0.5))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func theSameWeightAsBeforeIsNotAnIncrease() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 1)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func aLowerWeightThanBeforeIsNotAnIncrease() {
        let before = K.simple(day: -14, weight: 42.5, reps: [10, 10, 10])
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 1.5)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1.5))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func anIncreaseThatWentWellOffersNothing() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [10, 10, 10], rir: 2)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 12))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func withoutAnEarlierSessionThereIsNothingToOffer() {
        let suggestion = K.suggest([K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1)])
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func aBlankRIRDoesNotTriggerIt() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: nil)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .missingRIR(missing: 3, sets: 3))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func oneRecordedLowRIRAmongBlanksIsEnough() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(42.5, 10, rir: nil), K.set(42.5, 9, rir: 1), K.set(42.5, 8, rir: nil)]),
        ])
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func itAppliesBeforeMissingSets() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [8], rir: 0)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 0))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func thePreviousSessionIsLookedUpInTheSameChain() {
        // Same day: 40 kg two weeks ago, 42.5 kg last week. Another day used 45 kg in between.
        let sameDayBefore = K.simple(day: -14, weight: 40, reps: [12, 12, 12], planDay: K.upperA)
        let otherDay = K.simple(day: -10, weight: 45, reps: [8, 8, 8], planDay: K.upperB)
        let sameDayLast = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1, planDay: K.upperA)
        let suggestion = K.suggest([sameDayBefore, otherDay, sameDayLast])
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func thePreviousSessionFallsBackToAnywhereWhenTheSameDayHasNoEarlierOne() {
        // First time on this plan day last week; before that the exercise was done on another day.
        let otherDay = K.simple(day: -10, weight: 40, reps: [12, 12, 12], planDay: K.upperB)
        let sameDayLast = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1.5, planDay: K.upperA)
        let suggestion = K.suggest([otherDay, sameDayLast])
        #expect(suggestion.comparedSameDay)
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1.5))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func itWorksAlongTheAnywhereChain() {
        let first = K.simple(day: -10, weight: 40, reps: [12, 12, 12], planDay: K.upperB)
        let second = K.simple(day: -3, weight: 42.5, reps: [9, 9, 8], rir: 1, planDay: K.upperB)
        let suggestion = K.suggest([first, second], planDay: K.upperA)
        #expect(!suggestion.comparedSameDay)
        #expect(suggestion.basedOnWorkoutID == second.id)
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func thePreviousWeightIsOfferedAsLoggedEvenAfterABigJump() {
        let before = K.simple(day: -14, weight: 36, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 45, reps: [6, 5, 5], rir: 0)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.weightKg == 45)
        #expect(suggestion.alternativeWeightKg == 36)
    }

    @Test func theRIROfALighterSetMakesTheIncreaseTooHardToo() {
        // SPEC rule 6 reads "the lowest RIR" of the session: a third set that had to drop back to
        // 40 kg and still ended at RIR 1 says the step up was too much.
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(42.5, 10, rir: 2), K.set(42.5, 10, rir: 2), K.set(40, 12, rir: 1)]),
        ])
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
        #expect(suggestion.weightKg == 42.5)
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func lighterSetsWithRoomLeftDoNotMakeTheIncreaseTooHard() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.workout(day: -7, [
            K.entry(K.chestPress, [K.set(42.5, 10, rir: 2), K.set(42.5, 10, rir: 2), K.set(40, 12, rir: 2)]),
        ])
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 12))
        #expect(suggestion.alternativeWeightKg == nil)
    }

    @Test func notFeelingWellKeepsTheOffer() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1)
        let suggestion = K.suggest([before, last], notFeelingWell: true)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func aPreviousSessionWithoutWeightOffersNothing() {
        let before = K.simple(day: -14, weight: nil, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1)
        let suggestion = K.suggest([before, last])
        #expect(suggestion.reason == .lowRIR(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == nil)
    }
}

// MARK: - Rule 7

@Suite("Progression rule 7: at most two increases recommended per workout")
struct ProgressionRule7Tests {
    private func increase(_ weight: Double) -> Suggestion {
        Suggestion(kind: .increase, weightKg: weight, repsLow: 10, repsHigh: 10,
                   reason: .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2))
    }

    private func hold(_ weight: Double) -> Suggestion {
        Suggestion(kind: .hold, weightKg: weight, repsLow: 10, repsHigh: 12, reason: .lowRIR(lowestRIR: 1))
    }

    private let first = Suggestion(kind: .firstTime, reason: .noHistory)

    @Test func theThirdIncreaseIsFlaggedButStaysAnIncrease() {
        let limited = ProgressionEngine.limitIncreases([increase(40), increase(50), increase(60)])
        #expect(limited.map(\.exceedsRecommendedIncreases) == [false, false, true])
        #expect(limited.map(\.kind) == [.increase, .increase, .increase])
        #expect(limited.map(\.weightKg) == [40, 50, 60])
    }

    @Test func workoutOrderDecidesWhichIncreasesAreRecommended() {
        let suggestions = [hold(10), increase(20), first, increase(30), hold(40), increase(50), increase(60)]
        let limited = ProgressionEngine.limitIncreases(suggestions)
        #expect(limited.map(\.exceedsRecommendedIncreases) == [false, false, false, false, false, true, true])
    }

    @Test func twoIncreasesAreWithinTheRecommendation() {
        let limited = ProgressionEngine.limitIncreases([increase(40), hold(30), increase(50)])
        #expect(limited.allSatisfy { !$0.exceedsRecommendedIncreases })
        #expect(ProgressionEngine.recommendedMaxIncreases == 2)
    }

    @Test func onlyTheFlagChanges() {
        let suggestions = [increase(40), increase(50), increase(60), hold(20), first]
        let limited = ProgressionEngine.limitIncreases(suggestions)
        var expected = suggestions
        expected[2].exceedsRecommendedIncreases = true
        #expect(limited == expected)
    }

    @Test func holdsAndFirstTimesAreNeverFlaggedAndStaleFlagsAreCleared() {
        var staleHold = hold(40)
        staleHold.exceedsRecommendedIncreases = true
        var staleIncrease = increase(50)
        staleIncrease.exceedsRecommendedIncreases = true
        let limited = ProgressionEngine.limitIncreases([staleHold, staleIncrease, first])
        #expect(limited.map(\.exceedsRecommendedIncreases) == [false, false, false])
    }

    @Test func applyingItTwiceChangesNothing() {
        let once = ProgressionEngine.limitIncreases([increase(40), increase(50), increase(60), increase(70)])
        #expect(ProgressionEngine.limitIncreases(once) == once)
    }

    @Test(arguments: [(0, [true, true, true]), (-3, [true, true, true]), (1, [false, true, true]),
                      (3, [false, false, false]), (10, [false, false, false])])
    func theLimitCanBeChanged(max: Int, expected: [Bool]) {
        let limited = ProgressionEngine.limitIncreases([increase(40), increase(50), increase(60)], max: max)
        #expect(limited.map(\.exceedsRecommendedIncreases) == expected)
    }

    @Test func anEmptyListStaysEmpty() {
        #expect(ProgressionEngine.limitIncreases([]).isEmpty)
    }

    @Test func workoutExercisesAreLimitedInTheirOrderField() {
        // Array order differs from workout order: order 0, 1, 2, 3 are at indices 3, 1, 0, 2.
        let exercises = [
            K.entry(K.dumbbellRow, [], order: 2, suggestion: increase(30)),
            K.entry(K.latPulldown, [], order: 1, suggestion: increase(20)),
            K.entry(K.legPress, [], order: 3, suggestion: nil),
            K.entry(K.chestPress, [], order: 0, suggestion: increase(10)),
        ]
        let limited = ProgressionEngine.limitIncreases(in: exercises)
        #expect(limited.map(\.exerciseID) == exercises.map(\.exerciseID))
        #expect(limited.map { $0.suggestion?.exceedsRecommendedIncreases } == [true, false, nil, false])
        #expect(limited.map(\.updatedAt) == exercises.map(\.updatedAt))
        #expect(limited.map(\.id) == exercises.map(\.id))
    }

    @Test func workoutExercisesKeepHoldsUnflagged() {
        let exercises = [
            K.entry(K.chestPress, [], order: 0, suggestion: hold(10)),
            K.entry(K.latPulldown, [], order: 1, suggestion: increase(20)),
            K.entry(K.dumbbellRow, [], order: 2, suggestion: increase(30)),
            K.entry(K.legPress, [], order: 3, suggestion: increase(40)),
        ]
        let limited = ProgressionEngine.limitIncreases(in: exercises, max: 1)
        #expect(limited.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true, true])
    }

    @Test func suggestionsForAWholeWorkoutApplyTheLimit() {
        let last = K.workout(day: -7, [
            K.entry(K.chestPress, K.sets(40, [12, 12, 12])),
            K.entry(K.latPulldown, K.sets(50, [12, 12, 12], rir: 1)),
            K.entry(K.dumbbellRow, K.sets(20, [12, 12, 12])),
            K.entry(K.legPress, K.sets(100, [12, 12, 12])),
        ])
        let targets = [
            K.target(K.chestPress),
            K.target(K.latPulldown, step: 5),
            K.target(K.dumbbellRow, loadType: .perHand, step: 2),
            K.target(K.legPress, step: 5),
            K.target(K.assistedPullUp, loadType: .assistance),
        ]
        let suggestions = ProgressionEngine.suggestions(for: targets, planDayID: K.upperA, history: [last], before: K.now)
        #expect(suggestions.map(\.kind) == [.increase, .hold, .increase, .increase, .firstTime])
        #expect(suggestions.map(\.weightKg) == [42.5, 50, 22, 105, nil])
        #expect(suggestions.map(\.exceedsRecommendedIncreases) == [false, false, false, true, false])
        let allAllowed = ProgressionEngine.suggestions(
            for: targets, planDayID: K.upperA, history: [last], before: K.now, maxIncreases: 3
        )
        #expect(allAllowed.allSatisfy { !$0.exceedsRecommendedIncreases })
    }
}

// MARK: - Rule 8

@Suite("Progression rule 8: no history leaves the weight blank")
struct ProgressionRule8Tests {
    @Test func aFirstEverExerciseHasNoWeight() {
        let suggestion = K.suggest([])
        #expect(suggestion == Suggestion(
            kind: .firstTime,
            weightKg: nil,
            repsLow: 10,
            repsHigh: 12,
            reason: .noHistory,
            alternativeWeightKg: nil,
            exceedsRecommendedIncreases: false,
            basedOnWorkoutID: nil,
            comparedSameDay: false
        ))
        #expect(!suggestion.isIncrease)
    }

    @Test func historyOfOtherExercisesIsNoHistory() {
        let workout = K.workout(day: -7, [K.entry(K.latPulldown, K.sets(50, [12, 12, 12]))])
        #expect(K.suggest([workout]).kind == .firstTime)
        #expect(K.suggest([workout]).weightKg == nil)
    }

    @Test(arguments: [(false, true), (true, false), (true, true)])
    func theSwitchesDoNotInventAWeight(notFeelingWell: Bool, isDeload: Bool) {
        let suggestion = K.suggest([], notFeelingWell: notFeelingWell, isDeload: isDeload)
        #expect(suggestion.kind == .firstTime)
        #expect(suggestion.weightKg == nil)
        #expect(suggestion.reason == .noHistory)
    }

    @Test func onlyLighterWeekHistoryIsNoHistoryForProgression() {
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12, 12, 12]))])
        #expect(K.suggest([deload]).kind == .firstTime)
    }
}

// MARK: - Rule 9

@Suite("Progression rule 9: not feeling well hides increases")
struct ProgressionRule9Tests {
    @Test func anEarnedIncreaseBecomesAHold() {
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 3)
        let suggestion = K.suggest([last], notFeelingWell: true)
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 40,
            repsLow: 10,
            repsHigh: 12,
            reason: .notFeelingWell,
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
    }

    @Test func otherHoldsKeepTheirOwnReason() {
        #expect(K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 1)], notFeelingWell: true).reason
            == .lowRIR(lowestRIR: 1))
        #expect(K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12], rir: 3)], notFeelingWell: true).reason
            == .missingSets(done: 2, planned: 3))
        #expect(K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: nil)], notFeelingWell: true).reason
            == .missingRIR(missing: 3, sets: 3))
        #expect(K.suggest([K.simple(day: -7, weight: 40, reps: [11, 11, 11], rir: 3)], notFeelingWell: true).reason
            == .repsBelowTop(setsAtTop: 0, sets: 3, topReps: 12))
    }

    @Test func thereIsNeverAnIncreaseWhateverTheHistory() {
        let histories: [[WorkoutRecord]] = [
            [],
            [K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 4)],
            [K.simple(day: -7, weight: 40, reps: [15, 15, 15, 15], rir: 2)],
            [K.simple(day: -14, weight: 40, reps: [12, 12, 12]), K.simple(day: -7, weight: 42.5, reps: [12, 12, 12])],
            [K.simple(day: -7, weight: 0, reps: [12, 12, 12])],
            [K.simple(day: -7, weight: 40, reps: [12, 12, 12], planDay: K.upperB)],
        ]
        for history in histories {
            for loadType in LoadType.allCases {
                let suggestion = K.suggest(history, target: K.target(loadType: loadType), notFeelingWell: true)
                #expect(suggestion.kind != .increase)
                #expect(!suggestion.isIncrease)
            }
        }
    }

    @Test func aWorkoutLoggedWhileNotFeelingWellStillCountsAsHistory() {
        let unwell = K.workout(day: -7, notFeelingWell: true, [K.entry(K.chestPress, K.sets(37.5, [12, 12, 12]))])
        let suggestion = K.suggest([K.simple(day: -14, weight: 40, reps: [12, 12, 12]), unwell])
        #expect(suggestion.basedOnWorkoutID == unwell.id)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.kind == .increase)
    }
}

// MARK: - Lighter (deload) week

@Suite("Progression: planned lighter week")
struct ProgressionDeloadTests {
    @Test func aLighterWeekSuggestsAboutTenPercentLessAndTheSameReps() {
        let last = K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 3)
        let suggestion = K.suggest([last], isDeload: true)
        #expect(suggestion == Suggestion(
            kind: .hold,
            weightKg: 35,
            repsLow: 10,
            repsHigh: 12,
            reason: .deloadWeek,
            basedOnWorkoutID: last.id,
            comparedSameDay: true
        ))
    }

    @Test func aLighterWeekNeverIncreasesWhateverTheLastSessionWas() {
        let histories: [[WorkoutRecord]] = [
            [K.simple(day: -7, weight: 40, reps: [12, 12, 12], rir: 4)],
            [K.simple(day: -7, weight: 40, reps: [8, 8, 8], rir: 0)],
            [K.simple(day: -7, weight: 40, reps: [12, 12], rir: nil)],
            [K.simple(day: -14, weight: 37.5, reps: [12, 12, 12]), K.simple(day: -7, weight: 40, reps: [9, 9, 9], rir: 1)],
        ]
        for history in histories {
            for notFeelingWell in [false, true] {
                let suggestion = K.suggest(history, notFeelingWell: notFeelingWell, isDeload: true)
                #expect(suggestion.kind == .hold)
                #expect(suggestion.weightKg == 35)
                #expect(suggestion.reason == .deloadWeek)
                #expect(suggestion.alternativeWeightKg == nil)
            }
        }
    }

    @Test(arguments: [
        (40.0, 2.5, 35.0),    // 10 % = 4 kg = 1.6 steps -> 2 steps
        (100.0, 2.5, 90.0),   // exactly 4 steps
        (60.0, 5.0, 50.0),    // 6 kg = 1.2 steps -> 2 steps
        (50.0, 5.0, 45.0),    // exactly 1 step
        (8.0, 2.0, 6.0),      // at least one step
        (4.0, 1.0, 3.0),
        (17.0, 5.0, 12.0),    // whole steps from the logged weight, not a zero-based grid
        (41.0, 2.5, 36.0),
        (10.0, 5.0, 5.0),
        (5.0, 5.0, 5.0),      // one step would reach 0: stays
        (2.0, 5.0, 2.0),
        (0.0, 2.5, 0.0),
        (300.0, 20.0, 260.0),
    ])
    func deloadWeightTable(weight: Double, step: Double, expected: Double) {
        #expect(ProgressionEngine.deloadWeight(from: weight, stepKg: step, loadType: .total) == expected)
    }

    @Test(arguments: [(40.0, 5.0, 45.0), (30.0, 2.5, 35.0), (0.0, 5.0, 5.0), (100.0, 5.0, 110.0)])
    func deloadWeightForAssistanceAddsAssistance(weight: Double, step: Double, expected: Double) {
        #expect(ProgressionEngine.deloadWeight(from: weight, stepKg: step, loadType: .assistance) == expected)
    }

    @Test(arguments: [0.0, -1.0, Double.nan, Double.infinity])
    func deloadWeightWithoutAUsableStepKeepsTheWeight(step: Double) {
        #expect(ProgressionEngine.deloadWeight(from: 40, stepKg: step, loadType: .total) == 40)
    }

    @Test func deloadWeightIsAlwaysLighterButPositive() {
        for step in [0.5, 1, 1.25, 2, 2.5, 4, 5, 10] {
            for weight in stride(from: 1.0, through: 200.0, by: 1.5) {
                let lighter = ProgressionEngine.deloadWeight(from: weight, stepKg: step, loadType: .total)
                #expect(lighter > 0)
                #expect(lighter <= weight)
                if weight > step + 0.001 { #expect(lighter < weight) }
                // Whole steps away from the logged weight.
                let steps = (weight - lighter) / step
                #expect(abs(steps - steps.rounded()) < 1e-6)
                // Rounded down: at least 10 % off whenever a step was taken.
                if lighter < weight, weight * 0.9 > step { #expect(lighter <= weight * 0.9 + 1e-6) }
            }
        }
    }

    @Test func aLighterWeekWithoutAKnownWeightLeavesItBlank() {
        let suggestion = K.suggest([K.simple(day: -7, weight: nil, reps: [12, 12, 12])], isDeload: true)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == nil)
        #expect(suggestion.reason == .deloadWeek)
    }

    @Test func afterALighterWeekProgressionBuildsOnTheWeekBeforeIt() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 11], rir: 2)
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12, 12, 12], rir: 4))])
        let suggestion = K.suggest([before, deload])
        #expect(suggestion.basedOnWorkoutID == before.id)
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
    }

    @Test func aLighterWeekIsNotThePreviousSessionOfRuleSix() {
        // 40 kg, then a lighter week at 35 kg, then 42.5 kg that was too hard: offer 40, not 35.
        let before = K.simple(day: -21, weight: 40, reps: [12, 12, 12])
        let deload = K.workout(day: -14, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12, 12, 12], rir: 4))])
        let last = K.simple(day: -7, weight: 42.5, reps: [9, 8, 8], rir: 1)
        let suggestion = K.suggest([before, deload, last])
        #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
        #expect(suggestion.alternativeWeightKg == 40)
    }

    @Test func aSecondLighterWeekInARowStartsFromTheNormalWeight() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let deload = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12, 12, 12]))])
        #expect(K.suggest([before, deload], isDeload: true).weightKg == 35)
    }
}

// MARK: - Targets and weights

@Suite("Progression: targets and stepping")
struct ProgressionTargetTests {
    @Test func targetFromAPlanItemUsesTheOverrides() {
        let exercise = K.exercise(K.dumbbellRow, loadType: .perHand, repMin: 10, repMax: 12, step: 2)
        let plain = PlanItemRecord(exerciseID: exercise.id, order: 0, plannedSets: 3, updatedAt: K.now)
        #expect(ProgressionTarget(exercise: exercise, planItem: plain)
            == ProgressionTarget(exerciseID: exercise.id, loadType: .perHand, plannedSets: 3, repMin: 10, repMax: 12, stepKg: 2))
        let overridden = PlanItemRecord(
            exerciseID: exercise.id, order: 0, plannedSets: 2, repMinOverride: 6, repMaxOverride: 8,
            stepKgOverride: 1, updatedAt: K.now
        )
        #expect(ProgressionTarget(exercise: exercise, planItem: overridden)
            == ProgressionTarget(exerciseID: exercise.id, loadType: .perHand, plannedSets: 2, repMin: 6, repMax: 8, stepKg: 1))
    }

    @Test func targetFromAnExerciseOutsideThePlan() {
        let exercise = K.exercise(K.assistedPullUp, loadType: .assistance, repMin: 6, repMax: 10, step: 5)
        #expect(ProgressionTarget(exercise: exercise, plannedSets: 4)
            == ProgressionTarget(exerciseID: exercise.id, loadType: .assistance, plannedSets: 4, repMin: 6, repMax: 10, stepKg: 5))
    }

    @Test func targetFromAWorkoutExercise() {
        let entry = K.entry(K.legPress, [], planned: 4, repMin: 12, repMax: 15, step: 5)
        #expect(ProgressionTarget(workoutExercise: entry, loadType: .platesOnly)
            == ProgressionTarget(exerciseID: K.legPress, loadType: .platesOnly, plannedSets: 4, repMin: 12, repMax: 15, stepKg: 5))
    }

    @Test func aRepRangeGivenTheWrongWayRoundIsRead() {
        let target = K.target(repMin: 12, repMax: 10)
        #expect(target.effectiveRepMin == 10)
        #expect(target.effectiveRepMax == 12)
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.repsLow == 10)
        #expect(K.suggest([], target: target).repsLow == 10)
        #expect(K.suggest([], target: target).repsHigh == 12)
    }

    @Test(arguments: [0, -2])
    func plannedSetsBelowOneAreReadAsOne(planned: Int) {
        let target = K.target(planned: planned)
        #expect(target.effectivePlannedSets == 1)
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12])], target: target)
        #expect(suggestion.kind == .increase)
        #expect(suggestion.reason == .allSetsAtTop(sets: 1, topReps: 12, lowestRIR: 2))
    }

    @Test(arguments: [0.0, -2.5, Double.nan, Double.infinity])
    func withoutAUsableStepAnEarnedIncreaseKeepsTheWeight(step: Double) {
        let suggestion = K.suggest([K.simple(day: -7, weight: 40, reps: [12, 12, 12])], target: K.target(step: step))
        #expect(suggestion.kind == .hold)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2))
        #expect(suggestion.repsLow == 10)
        #expect(suggestion.repsHigh == 12)
    }

    @Test func increasedWeightTable() {
        #expect(ProgressionEngine.increasedWeight(from: 40, stepKg: 2.5, loadType: .total) == 42.5)
        #expect(ProgressionEngine.increasedWeight(from: 20, stepKg: 2, loadType: .perHand) == 22)
        #expect(ProgressionEngine.increasedWeight(from: 100, stepKg: 5, loadType: .perLeg) == 105)
        #expect(ProgressionEngine.increasedWeight(from: 100, stepKg: 5, loadType: .platesOnly) == 105)
        #expect(ProgressionEngine.increasedWeight(from: 30, stepKg: 5, loadType: .assistance) == 25)
        #expect(ProgressionEngine.increasedWeight(from: 5, stepKg: 5, loadType: .assistance) == 0)
        #expect(ProgressionEngine.increasedWeight(from: 2, stepKg: 5, loadType: .assistance) == 0)
        #expect(ProgressionEngine.increasedWeight(from: 0, stepKg: 5, loadType: .assistance) == nil)
        #expect(ProgressionEngine.increasedWeight(from: 40, stepKg: 0, loadType: .total) == nil)
        #expect(ProgressionEngine.increasedWeight(from: 40, stepKg: -1, loadType: .total) == nil)
        #expect(ProgressionEngine.increasedWeight(from: .nan, stepKg: 2.5, loadType: .total) == nil)
        #expect(ProgressionEngine.increasedWeight(from: 0.1, stepKg: 0.2, loadType: .total) == 0.3)
    }

    @Test func isProgressComparesInTheDirectionOfTheLoadType() {
        #expect(ProgressionEngine.isProgress(42.5, over: 40, loadType: .total))
        #expect(!ProgressionEngine.isProgress(40, over: 42.5, loadType: .total))
        #expect(!ProgressionEngine.isProgress(40, over: 40, loadType: .total))
        #expect(!ProgressionEngine.isProgress(40.0000001, over: 40, loadType: .total))
        #expect(ProgressionEngine.isProgress(25, over: 30, loadType: .assistance))
        #expect(!ProgressionEngine.isProgress(30, over: 25, loadType: .assistance))
        #expect(!ProgressionEngine.isProgress(30, over: 30, loadType: .assistance))
    }

    @Test func theTwoEntryPointsAgree() {
        let before = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let last = K.simple(day: -7, weight: 42.5, reps: [10, 9, 8], rir: 1)
        let sessions = History.sessions(of: K.chestPress, in: [before, last])
        let direct = ProgressionEngine.suggest(
            for: K.target(), reference: sessions[1], previous: sessions[0], comparedSameDay: true
        )
        #expect(direct == K.suggest([before, last]))
        let noHistory = ProgressionEngine.suggest(for: K.target(), reference: nil, previous: nil, comparedSameDay: true)
        #expect(noHistory.kind == .firstTime)
        #expect(!noHistory.comparedSameDay)
    }

    @Test func typesAreSendableValueTypes() {
        requireSendable(ProgressionTarget.self)
        requireSendable(SessionAssessment.self)
        #expect(Set([K.target(), K.target(), K.target(step: 5)]).count == 2)
    }
}
