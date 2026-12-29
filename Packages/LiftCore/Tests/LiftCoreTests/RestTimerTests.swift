import Foundation
import Testing
@testable import LiftCore

@Suite("RestTimer: state")
struct RestTimerStateTests {
    typealias T = TimeFixtures

    /// 28 May 2026, 20:26:40 UTC.
    let start = Fixed.now

    private func timer(_ duration: TimeInterval = 120) -> RestTimerState {
        RestTimerState.start(
            duration: duration,
            now: start,
            exerciseName: "Bench Press",
            exerciseID: Fixed.uuid(1),
            workoutID: Fixed.uuid(2),
            workoutExerciseID: Fixed.uuid(3),
            setID: Fixed.uuid(4)
        )
    }

    /// The wall-clock hour, minute and second of `date` in Israel.
    private func clock(_ date: Date) -> [Int] {
        let parts = T.jerusalem.dateComponents([.hour, .minute, .second], from: date)
        return [parts.hour ?? -1, parts.minute ?? -1, parts.second ?? -1]
    }

    // MARK: Start and read

    @Test func startStoresTheEndDate() {
        let timer = timer(120)
        #expect(timer.startDate == start)
        #expect(timer.endDate == start.addingTimeInterval(120))
        #expect(timer.duration == 120)
        #expect(timer.exerciseName == "Bench Press")
        #expect(timer.exerciseID == Fixed.uuid(1))
        #expect(timer.workoutID == Fixed.uuid(2))
        #expect(timer.workoutExerciseID == Fixed.uuid(3))
        #expect(timer.setID == Fixed.uuid(4))
        #expect(!timer.wasSkipped)
    }

    @Test func theNameAndIdsAreOptional() {
        let timer = RestTimerState.start(duration: 90, now: start)
        #expect(timer.exerciseName == "")
        #expect(timer.exerciseID == nil)
        #expect(timer.workoutID == nil)
        #expect(timer.workoutExerciseID == nil)
        #expect(timer.setID == nil)
        #expect(timer.remaining(at: start) == 90)
    }

    @Test(arguments: [(0.0, 120.0), (1.0, 119.0), (45.5, 74.5), (119.0, 1.0), (120.0, 0.0), (121.0, 0.0), (86_400.0, 0.0)])
    func remainingCountsDownToZero(elapsed: Double, expected: Double) {
        #expect(timer(120).remaining(at: start.addingTimeInterval(elapsed)) == expected)
    }

    @Test func runningUntilTheEndDateThenFinished() {
        let timer = timer(120)
        #expect(timer.isRunning(at: start))
        #expect(!timer.isFinished(at: start))
        #expect(timer.isRunning(at: start.addingTimeInterval(119.999)))
        #expect(timer.isFinished(at: start.addingTimeInterval(120)))
        #expect(!timer.isRunning(at: start.addingTimeInterval(120)))
        #expect(timer.isFinished(at: start.addingTimeInterval(5_000)))
    }

    @Test(arguments: [(0.0, 0.0), (30.0, 0.25), (60.0, 0.5), (90.0, 0.75), (120.0, 1.0), (500.0, 1.0)])
    func progressRunsFromZeroToOne(elapsed: Double, expected: Double) {
        #expect(T.close(timer(120).progress(at: start.addingTimeInterval(elapsed)), expected))
    }

    @Test func wholeSecondsForDisplayAreRoundedUp() {
        let timer = timer(120)
        #expect(timer.secondsRemaining(at: start) == 120)
        #expect(timer.secondsRemaining(at: start.addingTimeInterval(0.2)) == 120)
        #expect(timer.secondsRemaining(at: start.addingTimeInterval(1)) == 119)
        #expect(timer.secondsRemaining(at: start.addingTimeInterval(119.1)) == 1) // never 0 while running
        #expect(timer.secondsRemaining(at: start.addingTimeInterval(120)) == 0)
        #expect(timer.secondsRemaining(at: start.addingTimeInterval(300)) == 0)
    }

    @Test func nothingIsCountedWhileTheAppIsSuspended() {
        // The same stored value read much later gives the right answer without any ticking in between.
        let stored = timer(180)
        let later = start.addingTimeInterval(170)
        #expect(stored.remaining(at: later) == 10)
        #expect(stored.isRunning(at: later))
        #expect(stored.remaining(at: start.addingTimeInterval(3_600)) == 0)
        #expect(stored.isFinished(at: start.addingTimeInterval(3_600)))
        #expect(stored == timer(180)) // reading never changes the state
    }

    @Test func aClockSetBackCannotMakeTheRestLonger() {
        let timer = timer(120)
        let earlier = start.addingTimeInterval(-600)
        #expect(timer.remaining(at: earlier) == 120)
        #expect(timer.progress(at: earlier) == 0)
        #expect(timer.isRunning(at: earlier))
        #expect(timer.secondsRemaining(at: earlier) == 120)
    }

    @Test(arguments: [0.0, -30.0, Double.nan, Double.infinity, -Double.infinity])
    func aDurationThatIsNotPositiveGivesAFinishedTimer(duration: Double) {
        let timer = timer(duration)
        #expect(timer.endDate == start)
        #expect(timer.duration == 0)
        #expect(timer.remaining(at: start) == 0)
        #expect(timer.isFinished(at: start))
        #expect(!timer.isRunning(at: start))
        #expect(timer.progress(at: start) == 1)
        #expect(!timer.wasSkipped)
    }

    @Test func anEndBeforeTheStartIsATimerOfZeroLength() {
        let timer = RestTimerState(startDate: start, endDate: start.addingTimeInterval(-10))
        #expect(timer.startDate == timer.endDate)
        #expect(timer.duration == 0)
        #expect(timer.isFinished(at: start))
        #expect(timer.progress(at: start.addingTimeInterval(-60)) == 1)
    }

    // MARK: Extend

    @Test func extendAddsThirtySecondsByDefault() {
        var timer = timer(120)
        timer.extend(now: start.addingTimeInterval(100))
        #expect(RestTimerState.defaultExtension == 30)
        #expect(timer.endDate == start.addingTimeInterval(150))
        #expect(timer.startDate == start)
        #expect(timer.duration == 150)
        #expect(timer.remaining(at: start.addingTimeInterval(100)) == 50)
        #expect(T.close(timer.progress(at: start.addingTimeInterval(100)), 100.0 / 150.0))
        #expect(!timer.wasSkipped)
    }

    @Test func extendCanBeRepeatedAndTakesAnyAmount() {
        var timer = timer(60)
        timer.extend(now: start.addingTimeInterval(10))
        timer.extend(now: start.addingTimeInterval(20))
        timer.extend(by: 15, now: start.addingTimeInterval(30))
        #expect(timer.endDate == start.addingTimeInterval(135))
        #expect(timer.remaining(at: start.addingTimeInterval(30)) == 105)
        #expect(timer.extended(by: 60, now: start.addingTimeInterval(30)).endDate == start.addingTimeInterval(195))
        #expect(timer.endDate == start.addingTimeInterval(135)) // `extended` returns a copy
    }

    @Test func extendingAFinishedTimerStartsAFreshRestFromNow() {
        var timer = timer(60)
        let later = start.addingTimeInterval(300)
        timer.extend(now: later)
        #expect(timer.startDate == later)
        #expect(timer.endDate == later.addingTimeInterval(30))
        #expect(timer.duration == 30)
        #expect(timer.remaining(at: later) == 30)
        #expect(timer.isRunning(at: later))
        #expect(timer.progress(at: later) == 0)
        #expect(timer.exerciseName == "Bench Press")
        #expect(timer.setID == Fixed.uuid(4))
    }

    @Test func extendingExactlyAtTheEndCountsAsFinished() {
        var timer = timer(60)
        let end = start.addingTimeInterval(60)
        timer.extend(now: end)
        #expect(timer.startDate == end)
        #expect(timer.endDate == end.addingTimeInterval(30))
    }

    @Test func aNegativeExtensionShortensButNotPastNow() {
        var timer = timer(120)
        timer.extend(by: -30, now: start.addingTimeInterval(10))
        #expect(timer.endDate == start.addingTimeInterval(90))
        #expect(timer.remaining(at: start.addingTimeInterval(10)) == 80)
        let now = start.addingTimeInterval(50)
        timer.extend(by: -500, now: now)
        #expect(timer.endDate == now)
        #expect(timer.isFinished(at: now))
        #expect(timer.remaining(at: now) == 0)
        #expect(!timer.wasSkipped)
        // Before the start, a large negative value cannot put the end before the start.
        var early = self.timer(120)
        early.extend(by: -1_000, now: start.addingTimeInterval(-20))
        #expect(early.endDate == start.addingTimeInterval(-20))
        #expect(early.startDate == early.endDate)
        #expect(early.duration == 0)
    }

    @Test(arguments: [0.0, -30.0, Double.nan, Double.infinity])
    func aFinishedTimerIgnoresExtensionsThatAreNotPositive(seconds: Double) {
        let finished = timer(60)
        let later = start.addingTimeInterval(300)
        // Infinity is not a finite number and is ignored as well.
        #expect(finished.extended(by: seconds, now: later) == finished)
    }

    @Test func aRunningTimerIgnoresExtensionsThatAreNotNumbers() {
        let running = timer(60)
        #expect(running.extended(by: .nan, now: start.addingTimeInterval(10)) == running)
        #expect(running.extended(by: .infinity, now: start.addingTimeInterval(10)) == running)
        #expect(running.extended(by: 0, now: start.addingTimeInterval(10)) == running)
    }

    // MARK: Skip

    @Test func skipEndsTheRestNow() {
        var timer = timer(120)
        let now = start.addingTimeInterval(40)
        timer.skip(now: now)
        #expect(timer.endDate == now)
        #expect(timer.startDate == start)
        #expect(timer.wasSkipped)
        #expect(timer.isFinished(at: now))
        #expect(!timer.isRunning(at: now))
        #expect(timer.remaining(at: now) == 0)
        #expect(timer.progress(at: now) == 1)
        #expect(timer.duration == 40)
    }

    @Test func skippingAFinishedTimerChangesNothing() {
        let finished = timer(60)
        let later = start.addingTimeInterval(200)
        #expect(finished.skipped(now: later) == finished)
        #expect(!finished.skipped(now: later).wasSkipped) // it ran out by itself
        let skippedOnce = timer(60).skipped(now: start.addingTimeInterval(10))
        #expect(skippedOnce.skipped(now: start.addingTimeInterval(20)) == skippedOnce)
    }

    @Test func extendingAfterASkipStartsAFreshRest() {
        var timer = timer(120)
        timer.skip(now: start.addingTimeInterval(40))
        let later = start.addingTimeInterval(45)
        timer.extend(now: later)
        #expect(!timer.wasSkipped)
        #expect(timer.startDate == later)
        #expect(timer.remaining(at: later) == 30)
        #expect(timer.isRunning(at: later))
    }

    @Test func skipBeforeTheStartKeepsTheTimerConsistent() {
        var timer = timer(120)
        let earlier = start.addingTimeInterval(-5)
        timer.skip(now: earlier)
        #expect(timer.endDate == earlier)
        #expect(timer.startDate == earlier)
        #expect(timer.duration == 0)
        #expect(timer.wasSkipped)
    }

    // MARK: Codable

    @Test func roundTripsThroughJSON() throws {
        var timer = timer(150)
        timer.extend(now: start.addingTimeInterval(20))
        #expect(try TestJSON.roundTrip(timer) == timer)
        #expect(try TestJSON.roundTripDefaultCoders(timer) == timer)
        let skipped = timer.skipped(now: start.addingTimeInterval(30))
        #expect(try TestJSON.roundTrip(skipped) == skipped)
        let bare = RestTimerState.start(duration: 90, now: start)
        #expect(try TestJSON.roundTrip(bare) == bare)
    }

    @Test func theJSONHoldsTheEndDateAndNoCountdown() throws {
        let object = try TestJSON.object(timer(150))
        #expect(Set(object.keys) == ["startDate", "endDate", "exerciseName", "exerciseID", "workoutID", "workoutExerciseID", "setID", "wasSkipped"])
        #expect(object["endDate"] as? String == "2026-05-28T20:29:10Z")
        #expect(object["startDate"] as? String == Fixed.nowISO)
        #expect(object["wasSkipped"] as? Bool == false)
        // A timer without ids leaves those keys out.
        #expect(try TestJSON.keys(RestTimerState.start(duration: 90, now: start)) == ["endDate", "exerciseName", "startDate", "wasSkipped"])
    }

    @Test func decodingNeedsOnlyTheEndDate() throws {
        let decoded = try TestJSON.decode(RestTimerState.self, from: #"{"endDate":"2026-05-28T20:29:10Z"}"#)
        #expect(decoded.endDate == start.addingTimeInterval(150))
        #expect(decoded.startDate == decoded.endDate)
        #expect(decoded.exerciseName == "")
        #expect(decoded.exerciseID == nil)
        #expect(decoded.setID == nil)
        #expect(!decoded.wasSkipped)
        #expect(decoded.isRunning(at: start))
        #expect(decoded.isFinished(at: start.addingTimeInterval(150)))
        #expect(throws: DecodingError.self) {
            _ = try TestJSON.decode(RestTimerState.self, from: #"{"startDate":"2026-05-28T20:29:10Z","exerciseName":"Bench Press"}"#)
        }
    }

    @Test func decodingIgnoresUnknownKeys() throws {
        let json = #"{"endDate":"2026-05-28T20:29:10Z","startDate":"2026-05-28T20:26:40Z","exerciseName":"Squat","secondsLeft":999,"future":{"a":1}}"#
        let decoded = try TestJSON.decode(RestTimerState.self, from: json)
        #expect(decoded.duration == 150)
        #expect(decoded.exerciseName == "Squat")
        #expect(decoded.remaining(at: start.addingTimeInterval(100)) == 50)
    }

    @Test func aTimerIsSendableAndHashable() {
        requireSendable(RestTimerState.self)
        requireSendable(RestDecision.self)
        #expect(Set([timer(60), timer(60), timer(90)]).count == 2)
    }

    // MARK: Clock changes in Israel

    @Test func aTimerAcrossSpringForwardLastsItsRealLength() {
        // Started at 01:58:30 winter time on Friday 27 March 2026; 02:00 becomes 03:00.
        let calendar = T.jerusalem
        let begin = T.utc(2026, 3, 26, 23, 58, 30)
        let timer = RestTimerState.start(duration: 180, now: begin, exerciseName: "Squat")
        #expect(timer.endDate == T.utc(2026, 3, 27, 0, 1, 30))
        // On the wall clock the rest ends at 03:01:30, "an hour and three minutes" later.
        #expect(clock(begin) == [1, 58, 30])
        #expect(clock(timer.endDate) == [3, 1, 30])
        // In real time it is exactly 180 seconds.
        #expect(timer.duration == 180)
        #expect(timer.remaining(at: T.utc(2026, 3, 26, 23, 59, 59)) == 91) // 01:59:59
        #expect(timer.remaining(at: T.utc(2026, 3, 27, 0, 0, 0)) == 90) // 03:00:00, right after the jump
        #expect(timer.isRunning(at: T.utc(2026, 3, 27, 0, 1, 29)))
        #expect(timer.isFinished(at: T.utc(2026, 3, 27, 0, 1, 30)))
        #expect(T.close(timer.progress(at: T.utc(2026, 3, 27, 0, 0, 0)), 0.5))
        // +30 after the jump still adds 30 real seconds.
        let extended = timer.extended(now: T.utc(2026, 3, 27, 0, 0, 30))
        #expect(extended.remaining(at: T.utc(2026, 3, 27, 0, 0, 30)) == 90)
        #expect(DayKey(timer.startDate, calendar: calendar) == DayKey(timer.endDate, calendar: calendar))
    }

    @Test func aTimerAcrossFallBackLastsItsRealLength() {
        // Started at 01:58:30 summer time on Sunday 25 October 2026; 02:00 becomes 01:00.
        let begin = T.utc(2026, 10, 24, 22, 58, 30)
        let timer = RestTimerState.start(duration: 180, now: begin, exerciseName: "Squat")
        #expect(timer.endDate == T.utc(2026, 10, 24, 23, 1, 30))
        // On the wall clock the rest ends at 01:01:30, "57 minutes earlier" than it started.
        #expect(clock(begin) == [1, 58, 30])
        #expect(clock(timer.endDate) == [1, 1, 30])
        // In real time it is exactly 180 seconds and never jumps.
        #expect(timer.duration == 180)
        #expect(timer.remaining(at: T.utc(2026, 10, 24, 22, 59, 59)) == 91) // 01:59:59 summer time
        #expect(timer.remaining(at: T.utc(2026, 10, 24, 23, 0, 0)) == 90) // 01:00:00 winter time
        #expect(timer.isRunning(at: T.utc(2026, 10, 24, 23, 1, 29)))
        #expect(timer.isFinished(at: T.utc(2026, 10, 24, 23, 1, 30)))
        // The wall clock read 01:01:30 an hour earlier too; the timer had not started then.
        let sameWallClockEarlier = T.utc(2026, 10, 24, 22, 1, 30)
        #expect(clock(sameWallClockEarlier) == [1, 1, 30])
        #expect(timer.isRunning(at: sameWallClockEarlier))
        #expect(timer.remaining(at: sameWallClockEarlier) == 180)
        let skipped = timer.skipped(now: T.utc(2026, 10, 24, 23, 0, 0))
        #expect(skipped.duration == 90)
        #expect(skipped.wasSkipped)
    }
}

/// Workouts for the rest-timer rules.
private enum RestFixtures {
    /// Set ids are `8000 + exercise × 100 + position`.
    static func setID(_ exercise: Int, _ position: Int) -> UUID { Fixed.uuid(8000 + exercise * 100 + position) }
    static func exerciseID(_ exercise: Int) -> UUID { Fixed.uuid(8000 + exercise * 100) }

    static func exercise(
        _ number: Int,
        rest: Int,
        group: Int? = nil,
        order: Int? = nil,
        types: [SetType] = [.working, .working, .working]
    ) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: exerciseID(number),
            exerciseID: Fixed.uuid(8900 + number),
            order: order ?? number,
            plannedSets: types.count,
            repMin: 8,
            repMax: 12,
            restSeconds: rest,
            stepKg: 2.5,
            supersetGroup: group,
            isFromPlan: true,
            sets: types.enumerated().map { SetRecord(id: setID(number, $0.offset + 1), order: $0.offset, type: $0.element, updatedAt: Fixed.now) },
            updatedAt: Fixed.now
        )
    }

    static func workout(_ exercises: [WorkoutExerciseRecord]) -> WorkoutRecord {
        WorkoutRecord(id: Fixed.uuid(8999), name: "Upper A", colorHex: "#C8202F", startedAt: Fixed.now, exercises: exercises, updatedAt: Fixed.now)
    }
}

@Suite("RestTimer: when a set starts the rest")
struct RestTimerRulesTests {
    private typealias F = RestFixtures

    private func decision(_ exercise: Int, _ set: Int, in workout: WorkoutRecord) -> RestDecision {
        RestTimerRules.decision(afterCompletingSet: F.setID(exercise, set), in: workout)
    }

    // MARK: Plain exercises

    @Test func everySetOfAPlainExerciseStartsItsRest() {
        let workout = F.workout([F.exercise(1, rest: 150), F.exercise(2, rest: 90)])
        for set in 1...3 {
            #expect(decision(1, set, in: workout) == .start(seconds: 150))
            #expect(decision(2, set, in: workout) == .start(seconds: 90))
        }
        #expect(decision(1, 1, in: workout).seconds == 150)
        #expect(decision(1, 1, in: workout).startsTimer)
    }

    @Test func everySetTypeStartsTheRestOfAPlainExercise() {
        let workout = F.workout([F.exercise(1, rest: 120, types: [.warmup, .working, .drop, .failure])])
        for set in 1...4 {
            #expect(decision(1, set, in: workout) == .start(seconds: 120))
        }
    }

    @Test(arguments: [0, -30])
    func aRestTimeOfZeroOrLessStartsNoTimer(rest: Int) {
        let workout = F.workout([F.exercise(1, rest: rest)])
        #expect(decision(1, 1, in: workout) == .noRest)
        #expect(decision(1, 1, in: workout).seconds == nil)
        #expect(!decision(1, 1, in: workout).startsTimer)
    }

    @Test func aSetThatIsNotInTheWorkoutStartsNoTimer() {
        let workout = F.workout([F.exercise(1, rest: 120)])
        #expect(RestTimerRules.decision(afterCompletingSet: Fixed.uuid(1), in: workout) == .noRest)
        #expect(RestTimerRules.decision(afterCompletingSet: F.setID(1, 1), in: F.workout([])) == .noRest)
    }

    // MARK: Supersets

    @Test func inASupersetTheRestStartsOnlyAfterTheLastExerciseOfTheRound() {
        let workout = F.workout([F.exercise(1, rest: 90, group: 1), F.exercise(2, rest: 90, group: 1)])
        for round in 1...3 {
            #expect(decision(1, round, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
            #expect(decision(2, round, in: workout) == .start(seconds: 90))
        }
        #expect(!decision(1, 1, in: workout).startsTimer)
        #expect(decision(1, 1, in: workout).seconds == nil)
    }

    @Test func theSharedRestIsTheLongestOfTheGroup() {
        let longFirst = F.workout([F.exercise(1, rest: 150, group: 1), F.exercise(2, rest: 60, group: 1)])
        #expect(decision(2, 1, in: longFirst) == .start(seconds: 150))
        let longLast = F.workout([F.exercise(1, rest: 60, group: 1), F.exercise(2, rest: 120, group: 1)])
        #expect(decision(2, 1, in: longLast) == .start(seconds: 120))
        let zeroAndSome = F.workout([F.exercise(1, rest: 75, group: 1), F.exercise(2, rest: 0, group: 1)])
        #expect(decision(2, 1, in: zeroAndSome) == .start(seconds: 75))
        let noRestAtAll = F.workout([F.exercise(1, rest: 0, group: 1), F.exercise(2, rest: 0, group: 1)])
        #expect(decision(2, 1, in: noRestAtAll) == .noRest)
    }

    @Test func aGroupOfThreeRestsAfterTheThird() {
        let workout = F.workout([
            F.exercise(1, rest: 60, group: 7), F.exercise(2, rest: 120, group: 7), F.exercise(3, rest: 90, group: 7),
        ])
        for round in 1...3 {
            #expect(decision(1, round, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
            #expect(decision(2, round, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(3)))
            #expect(decision(3, round, in: workout) == .start(seconds: 120))
        }
    }

    @Test func whenOneExerciseHasMoreSetsItsExtraSetsStartTheRest() {
        // A has three sets, B has two: round 3 has only A.
        let workout = F.workout([
            F.exercise(1, rest: 60, group: 1, types: [.working, .working, .working]),
            F.exercise(2, rest: 90, group: 1, types: [.working, .working]),
        ])
        #expect(decision(1, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        #expect(decision(1, 2, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        #expect(decision(1, 3, in: workout) == .start(seconds: 90)) // still the longest rest of the group
        #expect(decision(2, 2, in: workout) == .start(seconds: 90))
    }

    @Test func aMemberWithoutASetInTheRoundIsSkippedOver() {
        // A and C have three sets, B has one: in rounds 2 and 3 A hands over to C.
        let workout = F.workout([
            F.exercise(1, rest: 60, group: 1),
            F.exercise(2, rest: 60, group: 1, types: [.working]),
            F.exercise(3, rest: 60, group: 1),
        ])
        #expect(decision(1, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        #expect(decision(2, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(3)))
        #expect(decision(1, 2, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(3)))
        #expect(decision(3, 3, in: workout) == .start(seconds: 60))
    }

    @Test func warmUpSetsAreNotPartOfRounds() {
        // A: warm-up, working, working. B: working, working.
        let workout = F.workout([
            F.exercise(1, rest: 100, group: 1, types: [.warmup, .working, .working]),
            F.exercise(2, rest: 60, group: 1, types: [.working, .working]),
        ])
        #expect(decision(1, 1, in: workout) == .start(seconds: 100)) // the warm-up rests like a plain set, with A's own rest
        #expect(decision(1, 2, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2))) // round 1
        #expect(decision(2, 1, in: workout) == .start(seconds: 100))
        #expect(decision(1, 3, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2))) // round 2
        #expect(decision(2, 2, in: workout) == .start(seconds: 100))
        // A warm-up of the last member uses that member's own rest.
        let warmupLast = F.workout([
            F.exercise(1, rest: 100, group: 1),
            F.exercise(2, rest: 60, group: 1, types: [.warmup, .working]),
        ])
        #expect(decision(2, 1, in: warmupLast) == .start(seconds: 60))
        #expect(decision(2, 2, in: warmupLast) == .start(seconds: 100))
    }

    @Test func dropAndFailureSetsArePartOfRounds() {
        let workout = F.workout([
            F.exercise(1, rest: 60, group: 1, types: [.working, .drop]),
            F.exercise(2, rest: 60, group: 1, types: [.working, .failure]),
        ])
        #expect(decision(1, 2, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        #expect(decision(2, 2, in: workout) == .start(seconds: 60))
    }

    @Test func aGroupWithOneMemberIsAPlainExercise() {
        let workout = F.workout([F.exercise(1, rest: 120, group: 1), F.exercise(2, rest: 90)])
        for set in 1...3 {
            #expect(decision(1, set, in: workout) == .start(seconds: 120))
            #expect(decision(2, set, in: workout) == .start(seconds: 90))
        }
    }

    @Test func groupsAreIndependentOfEachOtherAndOfPlainExercises() {
        let workout = F.workout([
            F.exercise(1, rest: 60, group: 1), F.exercise(2, rest: 75, group: 1),
            F.exercise(3, rest: 180),
            F.exercise(4, rest: 45, group: 2), F.exercise(5, rest: 30, group: 2),
        ])
        #expect(decision(1, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        #expect(decision(2, 1, in: workout) == .start(seconds: 75))
        #expect(decision(3, 1, in: workout) == .start(seconds: 180))
        #expect(decision(4, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(5)))
        #expect(decision(5, 1, in: workout) == .start(seconds: 45))
    }

    @Test func membersDoNotHaveToBeNextToEachOther() {
        let workout = F.workout([F.exercise(1, rest: 60, group: 1), F.exercise(2, rest: 200), F.exercise(3, rest: 90, group: 1)])
        #expect(decision(1, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(3)))
        #expect(decision(3, 1, in: workout) == .start(seconds: 90))
        #expect(decision(2, 1, in: workout) == .start(seconds: 200))
    }

    @Test func theLastMemberIsDecidedByOrderNotByArrayPosition() {
        // Exercise 2 comes first by `order`, although it is second in the array.
        let workout = F.workout([F.exercise(1, rest: 60, group: 1, order: 5), F.exercise(2, rest: 90, group: 1, order: 2)])
        #expect(decision(2, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(1)))
        #expect(decision(1, 1, in: workout) == .start(seconds: 90))
        #expect(RestTimerRules.supersetMembers(of: F.exerciseID(1), in: workout).map(\.id) == [F.exerciseID(2), F.exerciseID(1)])
    }

    @Test func roundsFollowSetOrderNotArrayPosition() {
        var first = F.exercise(1, rest: 60, group: 1, types: [.working, .working, .working])
        first.sets.reverse() // stored back to front; `order` still says 0, 1, 2
        let workout = F.workout([first, F.exercise(2, rest: 60, group: 1, types: [.working])])
        #expect(decision(1, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2))) // round 1
        #expect(decision(1, 2, in: workout) == .start(seconds: 60)) // round 2: alone
        #expect(decision(1, 3, in: workout) == .start(seconds: 60))
    }

    @Test func theRuleLooksOnlyAtTheCompletedSet() {
        // Nothing is marked done, and B is done before A: B's set still starts the rest and A's does not.
        var a = F.exercise(1, rest: 60, group: 1)
        var b = F.exercise(2, rest: 60, group: 1)
        let workout = F.workout([a, b])
        #expect(decision(2, 1, in: workout) == .start(seconds: 60))
        #expect(decision(1, 1, in: workout) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        // Marking sets done does not change the decision.
        a.sets[0].completedAt = Fixed.now
        b.sets[0].completedAt = Fixed.now
        let done = F.workout([a, b])
        #expect(decision(2, 1, in: done) == .start(seconds: 60))
        #expect(decision(1, 1, in: done) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
    }

    @Test func supersetMembersOfAnExercise() {
        let workout = F.workout([
            F.exercise(1, rest: 60, group: 1), F.exercise(2, rest: 60), F.exercise(3, rest: 60, group: 1), F.exercise(4, rest: 60, group: 2),
        ])
        #expect(RestTimerRules.supersetMembers(of: F.exerciseID(1), in: workout).map(\.id) == [F.exerciseID(1), F.exerciseID(3)])
        #expect(RestTimerRules.supersetMembers(of: F.exerciseID(3), in: workout).map(\.id) == [F.exerciseID(1), F.exerciseID(3)])
        #expect(RestTimerRules.supersetMembers(of: F.exerciseID(2), in: workout).map(\.id) == [F.exerciseID(2)])
        #expect(RestTimerRules.supersetMembers(of: F.exerciseID(4), in: workout).map(\.id) == [F.exerciseID(4)])
        #expect(RestTimerRules.supersetMembers(of: Fixed.uuid(1), in: workout).isEmpty)
    }

    // MARK: The timer itself

    @Test func theTimerIsBuiltFromTheDecision() {
        let workout = F.workout([F.exercise(1, rest: 60, group: 1), F.exercise(2, rest: 150, group: 1), F.exercise(3, rest: 0)])
        let now = Fixed.now
        // First member of the round: no timer.
        #expect(RestTimerRules.timer(afterCompletingSet: F.setID(1, 1), in: workout, exerciseName: "Row", now: now) == nil)
        // Last member: the shared rest, labelled with the set's own exercise.
        let timer = RestTimerRules.timer(afterCompletingSet: F.setID(2, 1), in: workout, exerciseName: "Bench Press", now: now)
        #expect(timer?.startDate == now)
        #expect(timer?.endDate == now.addingTimeInterval(150))
        #expect(timer?.exerciseName == "Bench Press")
        #expect(timer?.exerciseID == Fixed.uuid(8902))
        #expect(timer?.workoutExerciseID == F.exerciseID(2))
        #expect(timer?.workoutID == Fixed.uuid(8999))
        #expect(timer?.setID == F.setID(2, 1))
        #expect(timer?.wasSkipped == false)
        #expect(timer?.remaining(at: now.addingTimeInterval(100)) == 50)
        // Zero rest and unknown sets: no timer.
        #expect(RestTimerRules.timer(afterCompletingSet: F.setID(3, 1), in: workout, exerciseName: "Plank", now: now) == nil)
        #expect(RestTimerRules.timer(afterCompletingSet: Fixed.uuid(1), in: workout, exerciseName: "?", now: now) == nil)
    }
}
