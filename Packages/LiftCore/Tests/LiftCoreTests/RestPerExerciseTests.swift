import Foundation
import Testing
@testable import LiftCore

/// Exercises 1, 2, 3 … of ``RestFixtures`` in one open workout, with a clock the test moves.
private struct Gym {
    typealias F = RestFixtures

    var logged: LoggedWorkout
    /// Seconds after the start of the workout.
    var time: TimeInterval = 0
    /// The rest that is shown, as the app keeps it.
    var shown: RestTimerState?

    init(_ exercises: [WorkoutExerciseRecord]) {
        logged = LoggedWorkout(workout: F.workout(exercises), log: WorkoutLog())
    }

    /// `count` exercises with three sets and two minutes of rest.
    init(_ count: Int = 3, rest: Int = 120, group: Int? = nil) {
        self.init((1...count).map { F.exercise($0, rest: rest, group: group) })
    }

    var now: Date { Fixed.time(time) }

    /// Logs a set at `seconds`, as the app does, and shows the rest of the exercise that is next.
    @discardableResult
    mutating func log(_ exercise: Int, _ set: Int, at seconds: TimeInterval) -> RestDecision {
        time = seconds
        let result = WorkoutEditor.logSet(F.setID(exercise, set), in: logged, rest: shown, now: now)
        logged = result.logged
        let next = logged.upcomingSet?.workoutExerciseID ?? F.exerciseID(exercise)
        shown = logged.restToShow(on: next, afterLogging: F.setID(exercise, set), instead: shown, now: now)
        return result.restDecision
    }

    mutating func undo() throws -> WorkoutUndone {
        let result = try #require(WorkoutEditor.undoLastStep(in: logged, now: now))
        logged = result.logged
        return result.undone
    }

    mutating func edit(_ change: (LoggedWorkout, Date) -> LoggedWorkout) { logged = change(logged, now) }

    /// The app is closed and opened again.
    mutating func relaunch() throws {
        logged.log = try JSONDecoder().decode(WorkoutLog.self, from: JSONEncoder().encode(logged.log))
        logged.workout = try JSONDecoder().decode(WorkoutRecord.self, from: JSONEncoder().encode(logged.workout))
    }

    func rest(_ exercise: Int) -> RestTimerState? { logged.rest(of: F.exerciseID(exercise), now: now) }
    /// Seconds left of the rest of an exercise; `nil`: it has none.
    func left(_ exercise: Int) -> TimeInterval? { rest(exercise)?.remaining(at: now) }
    func set(_ exercise: Int, _ set: Int) -> SetRecord {
        logged.workout.exercises.flatMap(\.sets).first { $0.id == F.setID(exercise, set) }!
    }
    /// Minute and second the set was completed, as seconds after the start.
    func done(_ exercise: Int, _ set: Int) -> TimeInterval? { self.set(exercise, set).completedAt?.timeIntervalSince(Fixed.now) }
    var next: [Int]? {
        logged.upcomingSet.map { next in [(1...9).first { F.exerciseID($0) == next.workoutExerciseID } ?? 0, next.number ?? 0] }
    }
    var late: LateLog? { logged.lateLog(now: now) }
}

@Suite("Rest per exercise: each one keeps its own")
struct RestPerExerciseTests {
    private typealias F = RestFixtures

    @Test func loggingOneExerciseLeavesTheRestOfTheOther() throws {
        var gym = Gym()
        #expect(gym.rest(1) == nil)
        gym.log(1, 1, at: 100)
        #expect(gym.left(1) == 120 && gym.rest(2) == nil)
        let first = try #require(gym.rest(1))
        #expect(first.setID == F.setID(1, 1) && first.exerciseID == Fixed.uuid(8901) && first.workoutExerciseID == F.exerciseID(1))
        gym.log(2, 1, at: 150)
        #expect(gym.rest(1) == first)
        #expect(gym.left(1) == 70 && gym.left(2) == 120)
        // On screen and next is exercise 2: its rest is the one that sounds.
        #expect(gym.shown == gym.rest(2) && gym.next == [2, 2])
        // Back to exercise 1: its true time, and that one sounds now.
        gym.time = 180
        #expect(gym.logged.restToShow(on: F.exerciseID(1), instead: gym.shown, now: gym.now) == first)
        // An exercise nobody started is free; what was running goes on.
        #expect(gym.logged.restToShow(on: F.exerciseID(3), instead: first, now: gym.now) == first)
    }

    @Test func everythingIsThereAfterARestart() throws {
        var gym = Gym()
        gym.log(1, 1, at: 100)
        gym.log(2, 1, at: 130)
        gym.edit { WorkoutEditor.setRest(200, afterSet: F.setID(1, 1), in: $0, now: $1) }
        gym.log(1, 2, at: 400)
        let before = (1...3).map { gym.rest($0) }, late = gym.late, turns = gym.logged.turns
        try gym.relaunch()
        #expect((1...3).map { gym.rest($0) } == before)
        #expect(gym.late == late && gym.logged.turns == turns && turns != nil)
        // An hour later everything is over.
        gym.time = 4000
        #expect(gym.left(1) == 0 && gym.left(2) == 0)
        #expect(gym.logged.restToShow(on: F.exerciseID(1), instead: gym.shown, now: gym.now) == nil)
    }

    @Test func aWorkoutOfAnOlderVersionHasItsRests() throws {
        var gym = Gym()
        gym.log(1, 1, at: 100)
        gym.log(1, 2, at: 230)
        gym.log(2, 1, at: 260)
        let rests = (1...3).map { gym.rest($0) }
        // The saved log of the older version knows the question and the steps only.
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(gym.logged.log)) as? [String: Any])
        json["rests"] = nil
        json["startOrder"] = nil
        json["steps"] = (json["steps"] as? [[String: Any]])?.map { $0.filter { $0.key != "turns" } }
        let old = try JSONDecoder().decode(WorkoutLog.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.steps.count == 3 && old.questionSetID == F.setID(2, 1))
        gym.logged.log = old
        #expect((1...3).map { gym.rest($0) } == rests)
        #expect(gym.next == [2, 2])
        // And without any log at all.
        gym.logged.log = WorkoutLog()
        #expect((1...3).map { gym.rest($0) } == rests)
        gym.log(1, 3, at: 300)
        #expect(gym.left(1) == 120 && gym.left(2) == 80)
    }

    @Test func aBrokenRestPartNeverTakesTheQuestionOrTheStepsAway() throws {
        var gym = Gym()
        gym.log(1, 1, at: 100)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(gym.logged.log)) as? [String: Any])
        json["rests"] = ["order": "nonsense", "turns": 4, "newest": ["setID": F.setID(1, 1).uuidString], "ignoredReasons": ["restLongOver", "new"]]
        let read = try JSONDecoder().decode(WorkoutLog.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(read.steps.count == 1 && read.questionSetID == F.setID(1, 1))
        #expect(read.rests == WorkoutRests())
        json["rests"] = 7
        #expect(try JSONDecoder().decode(WorkoutLog.self, from: JSONSerialization.data(withJSONObject: json)).steps.count == 1)
    }

    @Test func theRestStartsWhenTheSetWasCompleted() {
        var gym = Gym()
        gym.log(1, 1, at: 100)
        // The stored time is another one than the moment of the tap.
        gym.logged.workout = WorkoutEditor.updateSet(F.setID(1, 1), in: gym.logged.workout, now: gym.now) { $0.completedAt = Fixed.time(60) }
        #expect(gym.left(1) == 80 && gym.rest(1)?.startDate == Fixed.time(60))
    }

    @Test func twoSetsWithinSecondsAreOneRestFromTheLast() throws {
        var gym = Gym()
        gym.log(1, 1, at: 100)
        gym.log(1, 2, at: 108)
        #expect(gym.left(1) == 120 && gym.rest(1)?.setID == F.setID(1, 2))
        #expect(gym.late == nil)
        #expect(gym.shown == gym.rest(1))
        // Undo of the second one: the first one's rest goes on.
        gym.time = 110
        let undone = try gym.undo()
        #expect(undone.rest == gym.rest(1) && gym.left(1) == 110)
    }

    @Test func afterTheLastSetItsRestRunsBeforeTheNextExercise() {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        gym.log(1, 2, at: 150)
        gym.log(1, 3, at: 300)
        #expect(gym.next == [2, 1])
        #expect(gym.shown == gym.rest(1) && gym.left(1) == 120)
        #expect(gym.logged.upcomingSet(after: gym.shown!)?.workoutExerciseID == F.exerciseID(2))
        // Exercise 3 is logged before 2 is started, and 2 set after set: nothing is left at the end.
        for set in 1...3 { gym.log(2, set, at: 300 + Double(set) * 150) }
        gym.log(3, 1, at: 900)
        gym.log(3, 2, at: 1050)
        gym.log(3, 3, at: 1200)
        #expect(gym.shown == nil && gym.next == nil)
    }

    @Test func anExerciseWithoutRestKeepsWhatRuns() {
        var gym = Gym([F.exercise(1, rest: 120), F.exercise(2, rest: 0)])
        gym.log(1, 1, at: 0)
        #expect(gym.log(2, 1, at: 40) == .noRest)
        #expect(gym.rest(2) == nil && gym.shown == gym.rest(1))
    }

    // MARK: Supersets of the plan

    @Test func aSupersetSharesOneRestAndNamesTheRightSet() throws {
        var gym = Gym(2, rest: 90, group: 1)
        #expect(gym.log(1, 1, at: 0) == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(2)))
        #expect(gym.shown == nil && gym.next == [2, 1])
        #expect(gym.log(2, 1, at: 40) == .start(seconds: 90))
        #expect(gym.next == [1, 2])
        #expect(gym.left(1) == 90 && gym.rest(1) == gym.rest(2) && gym.shown == gym.rest(2))
        // The Lock Screen named set 2 of the second exercise before.
        let next = try #require(gym.logged.upcomingSet(after: gym.shown!))
        #expect(next.workoutExerciseID == F.exerciseID(1) && next.number == 2 && next.setID == F.setID(1, 2))
        // The first of the next round, early: the round goes on, there is nothing to wait for.
        gym.log(1, 2, at: 100)
        #expect(gym.shown == nil && gym.rest(2) == nil && gym.next == [2, 2])
        gym.log(2, 2, at: 130)
        #expect(gym.shown?.setID == F.setID(2, 2) && gym.logged.turns == nil && gym.late == nil)
    }

    @Test func theRestOfAnotherExerciseSurvivesASuperset() {
        var gym = Gym([F.exercise(1, rest: 120), F.exercise(2, rest: 90, group: 1), F.exercise(3, rest: 90, group: 1)])
        gym.log(1, 1, at: 0)
        gym.log(2, 1, at: 20)
        #expect(gym.shown == gym.rest(1) && gym.left(1) == 100)
        gym.log(3, 1, at: 50)
        #expect(gym.shown == gym.rest(3) && gym.left(1) == 70)
    }

    // MARK: The clock is changed

    @Test func aClockThatWasSetBackCannotFreezeARest() {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        gym.time = 400
        #expect(gym.rest(1) == nil && gym.logged.waitingSet(now: gym.now) == nil)
        #expect(gym.logged.restToShow(on: F.exerciseID(1), instead: gym.shown, now: gym.now) == nil)
        // The next set counts from the new time, although the one before has a later one.
        gym.log(1, 2, at: 410)
        #expect(gym.left(1) == 120 && gym.rest(1)?.setID == F.setID(1, 2) && gym.shown == gym.rest(1))
        #expect(gym.late == nil && gym.logged.minutesSinceSet(now: gym.now) == [0])
        #expect(gym.next == [1, 3])
        let before = gym.logged
        gym.edit { WorkoutEditor.setEnded(minutesAgo: 2, in: $0, now: $1) }
        #expect(gym.logged == before)
        // A few seconds back are no change of the clock.
        gym.time = 407
        #expect(gym.left(1) == 120)
    }

    @Test func aClockThatWasSetForwardEndsTheRestAndAsksNothing() {
        var gym = Gym()
        gym.log(1, 1, at: 100)
        gym.log(2, 1, at: 130)
        gym.time = 130 + 3600
        #expect(gym.left(1) == 0 && gym.left(2) == 0)
        gym.log(2, 2, at: 130 + 3660)
        #expect(gym.late == nil && gym.left(2) == 120)
    }

    // MARK: Undo, "not done", delete

    @Test func undoBringsTheRestBefore() throws {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        gym.edit { WorkoutEditor.setRest(300, afterSet: F.setID(1, 1), in: $0, now: $1) }
        let first = gym.rest(1)
        gym.log(1, 2, at: 100)
        gym.edit { WorkoutEditor.setRest(30, afterSet: F.setID(1, 2), in: $0, now: $1) }
        _ = try gym.undo()
        #expect(gym.rest(1) == first && gym.left(1) == 200)
        // Logged again it has the normal rest, not the changed one.
        gym.log(1, 2, at: 110)
        #expect(gym.left(1) == 120)
    }

    @Test func aSetThatIsNotDoneAnyMoreHasNoRest() {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        gym.log(1, 2, at: 90)
        gym.time = 95
        gym.edit { WorkoutEditor.reopenSet(F.setID(1, 2), in: $0, rest: nil, now: $1) }
        #expect(gym.rest(1)?.setID == F.setID(1, 1) && gym.left(1) == 25 && gym.next == [1, 2])
        gym.edit { WorkoutEditor.deleteSet(F.setID(1, 1), in: $0, rest: nil, now: $1) }
        #expect(gym.rest(1) == nil)
        #expect(gym.logged.restToShow(on: F.exerciseID(1), instead: gym.shown, now: gym.now) == nil)
    }

    // MARK: Buttons of the rest

    @Test func moreTimeAndSkipAreKept() throws {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        var rest = try #require(gym.rest(1))
        gym.time = 20
        rest.extend(by: 30, now: gym.now)
        gym.edit { log, _ in WorkoutEditor.keepRest(rest, in: log) }
        #expect(gym.rest(1) == rest && gym.left(1) == 130)
        gym.time = 60
        rest.skip(now: gym.now)
        gym.edit { log, _ in WorkoutEditor.keepRest(rest, in: log) }
        #expect(gym.rest(1) == rest && gym.rest(1)?.wasSkipped == true && gym.left(1) == 0)
        try gym.relaunch()
        #expect(gym.rest(1) == rest)
        // "+30 s" after the end: half a minute from now.
        gym.time = 200
        rest.extend(by: 30, now: gym.now)
        gym.edit { log, _ in WorkoutEditor.keepRest(rest, in: log) }
        #expect(gym.rest(1) == rest && gym.left(1) == 30 && gym.rest(1)?.duration == 30)
        // Of another workout, or of a set that is not done: nothing.
        let before = gym.logged
        rest.workoutID = Fixed.uuid(1)
        #expect(WorkoutEditor.keepRest(rest, in: before) == before)
        rest.workoutID = before.workout.id
        rest.setID = F.setID(1, 2)
        #expect(WorkoutEditor.keepRest(rest, in: before) == before)
    }

    @Test func aRestThatOnlyRunsIsNotSaved() throws {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        #expect(WorkoutEditor.keepRest(try #require(gym.rest(1)), in: gym.logged) == gym.logged)
    }

    // MARK: The length

    @Test func theLengthChangesTheRunningRestAtOnce() {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        gym.time = 50
        gym.edit { WorkoutEditor.setRest(180, afterSet: F.setID(1, 1), in: $0, now: $1) }
        #expect(gym.left(1) == 130 && gym.rest(1)?.startDate == Fixed.time(0))
        // Shorter than what has passed: over, ended by hand, so nothing sounds.
        gym.edit { WorkoutEditor.setRest(45, afterSet: F.setID(1, 1), in: $0, now: $1) }
        #expect(gym.left(1) == 0 && gym.rest(1)?.wasSkipped == true)
        // One more tap on plus: it runs again.
        #expect(WorkoutEditor.restLength(afterSet: F.setID(1, 1), changedBy: 15, in: gym.logged) == 60)
        gym.edit { WorkoutEditor.setRest(60, afterSet: F.setID(1, 1), in: $0, now: $1) }
        #expect(gym.left(1) == 10 && gym.rest(1)?.wasSkipped == false)
        // Only this once: the next rest is the normal one.
        gym.log(1, 2, at: 70)
        #expect(gym.left(1) == 120)
        #expect(gym.logged.workout.exercises.allSatisfy { $0.restSeconds == 120 })
    }

    @Test func theLengthStaysWithinItsLimits() {
        var gym = Gym(rest: 900)
        gym.log(1, 1, at: 0)
        let set = F.setID(1, 1)
        #expect(WorkoutEditor.restLength(afterSet: set, changedBy: 15, in: gym.logged) == 900)
        #expect(WorkoutEditor.restLength(afterSet: set, changedBy: -15, in: gym.logged) == 600)
        gym.edit { WorkoutEditor.setRest(5000, afterSet: set, in: $0, now: $1) }
        #expect(gym.left(1) == 600)
        gym.edit { WorkoutEditor.setRest(-3, afterSet: set, in: $0, now: $1) }
        #expect(gym.left(1) == 15)
        #expect(WorkoutEditor.restLength(afterSet: set, changedBy: -15, in: gym.logged) == 15)
        gym.edit { WorkoutEditor.setRest(100, afterSet: set, in: $0, now: $1) }
        #expect(WorkoutEditor.restLength(afterSet: set, changedBy: 7, in: gym.logged) == 107)
        #expect(WorkoutEditor.restLength(afterSet: Fixed.uuid(1), changedBy: 15, in: gym.logged) == nil)
    }

    @Test func aRestCanBeChosenBeforeTheSet() throws {
        var gym = Gym([F.exercise(1, rest: 120), F.exercise(2, rest: 0)])
        gym.edit { WorkoutEditor.setRest(240, afterSet: F.setID(1, 1), in: $0, now: $1) }
        #expect(gym.rest(1) == nil && gym.logged.restLength(afterSet: F.setID(1, 1)) == 240)
        #expect(gym.log(1, 1, at: 500) == .start(seconds: 240))
        #expect(gym.left(1) == 240)
        // Undo leaves the choice.
        _ = try gym.undo()
        #expect(gym.logged.restLength(afterSet: F.setID(1, 1)) == 240)
        gym.edit { WorkoutEditor.setRest(60, afterSet: F.setID(2, 1), in: $0, now: $1) }
        #expect(gym.log(2, 1, at: 600) == .start(seconds: 60))
        #expect(gym.left(2) == 60)
    }

    @Test func alwaysChangesAllOfToday() {
        var double = F.exercise(3, rest: 150)
        double.exerciseID = Fixed.uuid(8901)
        var gym = Gym([F.exercise(1, rest: 120), F.exercise(2, rest: 120), double])
        gym.log(1, 1, at: 0)
        gym.time = 30
        gym.edit { WorkoutEditor.setRest(300, afterSet: F.setID(1, 2), in: $0, now: $1) }
        let result = WorkoutEditor.setRestForGood(90, afterSet: F.setID(1, 1), in: gym.logged, now: gym.now)
        gym.logged = result.logged
        #expect(result.exerciseIDs == [Fixed.uuid(8901)])
        #expect(gym.logged.workout.orderedExercises.map(\.restSeconds) == [90, 120, 90])
        #expect(gym.left(1) == 60)
        #expect(gym.logged.restLength(afterSet: F.setID(1, 2)) == 90, "What was chosen for a later set gives way")
    }

    @Test func alwaysInASupersetAlsoShortensTheOnesThatRestLonger() {
        var gym = Gym([F.exercise(1, rest: 150, group: 1), F.exercise(2, rest: 60, group: 1), F.exercise(3, rest: 180)])
        gym.log(1, 1, at: 0)
        gym.log(2, 1, at: 30)
        #expect(gym.left(2) == 150)
        let result = WorkoutEditor.setRestForGood(75, afterSet: F.setID(2, 1), in: gym.logged, now: gym.now)
        #expect(result.exerciseIDs == [Fixed.uuid(8901), Fixed.uuid(8902)])
        gym.logged = result.logged
        #expect(gym.logged.workout.orderedExercises.map(\.restSeconds) == [75, 75, 180] && gym.left(1) == 75)
        let longer = WorkoutEditor.setRestForGood(200, afterSet: F.setID(2, 1), in: gym.logged, now: gym.now)
        #expect(longer.exerciseIDs == [Fixed.uuid(8902)])
    }

    @Test func undoOfAlwaysPutsOnlyTheRestTimesBack() {
        var gym = Gym([F.exercise(1, rest: 120), F.exercise(2, rest: 90)])
        gym.log(1, 1, at: 0)
        gym.time = 30
        gym.edit { WorkoutEditor.setRest(300, afterSet: F.setID(1, 3), in: $0, now: $1) }
        let old = gym.logged
        let result = WorkoutEditor.setRestForGood(240, afterSet: F.setID(1, 1), in: old, now: gym.now)
        gym.logged = result.logged
        #expect(gym.left(1) == 210)
        // Logged before the message with Undo went away.
        gym.log(1, 2, at: 240)
        gym.time = 243
        gym.edit { WorkoutEditor.undoRestForGood(of: result.exerciseIDs, from: old, in: $0, now: $1) }
        #expect(gym.logged.workout.orderedExercises.map(\.restSeconds) == [120, 90])
        #expect(gym.set(1, 2).isDone && gym.left(1) == 117)
        #expect(gym.logged.restLength(afterSet: F.setID(1, 3)) == 300)
    }

    // MARK: The set that waits

    @Test func aSetWaitsAMinuteAfterItsRest() throws {
        var gym = Gym()
        gym.time = 500
        #expect(gym.logged.waitingSet(now: gym.now) == nil, "Nothing was logged yet")
        gym.log(1, 1, at: 1000)
        gym.time = 1179
        #expect(gym.logged.waitingSet(now: gym.now) == nil)
        gym.time = 1180
        let waiting = try #require(gym.logged.waitingSet(now: gym.now))
        #expect(waiting.since == Fixed.time(1120))
        #expect(waiting.next.setID == F.setID(1, 2) && waiting.next.number == 2 && waiting.next.exerciseID == Fixed.uuid(8901))
        // The last set of an exercise: the first one of the next waits.
        gym.log(1, 2, at: 1200)
        gym.log(1, 3, at: 1400)
        gym.time = 1600
        #expect(gym.logged.waitingSet(now: gym.now)?.next.setID == F.setID(2, 1))
        #expect(gym.logged.waitingSet(now: gym.now)?.since == Fixed.time(1520))
        // Without a rest it waits since the set before.
        var none = Gym(1, rest: 0)
        none.log(1, 1, at: 100)
        none.time = 161
        #expect(none.logged.waitingSet(now: none.now)?.since == Fixed.time(100))
        none.log(1, 2, at: 200)
        none.log(1, 3, at: 300)
        none.time = 900
        #expect(none.logged.waitingSet(now: none.now) == nil, "Everything is done")
    }
}

@Suite("Rest per exercise: logged later than done")
struct LateLogTests {
    private typealias F = RestFixtures

    /// Two sets of exercise 1, rest 120 s, the second one `seconds` after the first. Repetitions unknown: a set takes 40 s.
    private func second(after seconds: TimeInterval, rest: Int = 120) -> Gym {
        var gym = Gym(rest: rest)
        gym.log(1, 1, at: 1000)
        gym.log(1, 2, at: 1000 + seconds)
        return gym
    }

    @Test(arguments: [(9, false), (10, false), (11, true), (69, true), (70, false), (90, false), (119, false), (125, false), (240, false), (241, true), (1320, true), (1321, false)])
    func whenItIsShown(seconds: Int, isShown: Bool) {
        let gym = second(after: TimeInterval(seconds))
        #expect((gym.late != nil) == isShown, "after \(seconds) s")
        #expect(gym.left(1) == 120, "Doing nothing is a normal new rest")
    }

    @Test func theFirstSetAndWarmUpsAndDropSetsNeverAsk() {
        var gym = Gym([F.exercise(1, rest: 120, types: [.warmup, .working, .drop, .working]), F.exercise(2, rest: 120)])
        gym.log(1, 1, at: 1000)
        #expect(gym.late == nil)
        gym.log(1, 2, at: 1030)
        #expect(gym.late == nil, "The set before is a warm-up")
        gym.log(1, 3, at: 1050)
        #expect(gym.late == nil, "A drop set follows at once")
        gym.log(2, 1, at: 1500)
        #expect(gym.late == nil, "The first set of an exercise")
    }

    @Test func theTimeOfASetFollowsItsRepetitions() {
        #expect(LateLog.setTime(reps: nil) == 40 && LateLog.setTime(reps: 10) == 40)
        #expect(LateLog.setTime(reps: 1) == 20 && LateLog.setTime(reps: 6) == 28 && LateLog.setTime(reps: 30) == 60)
    }

    @Test func itIsShownForTenSeconds() throws {
        var gym = second(after: 40)
        gym.time += 9
        #expect(gym.late != nil)
        gym.time += 1
        #expect(gym.late == nil)
    }

    @Test func theRunningRestCanBeKept() throws {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        let before = try #require(gym.rest(1))
        gym.log(1, 2, at: 1040)
        let late = try #require(gym.late)
        #expect(late.reason == .restStillRuns && late.setID == F.setID(1, 2))
        #expect(late.guess.choice == .keepRest && late.guess.remaining(at: gym.now) == 80)
        #expect(late.options.map(\.choice) == [.keepRest], "One minute ago is before the set before")
        gym.time = 1045
        gym.edit { WorkoutEditor.setEnded(.keepRest, in: $0, now: $1) }
        #expect(gym.left(1) == 75 && gym.rest(1)?.endDate == before.endDate && gym.rest(1)?.setID == F.setID(1, 2))
        #expect(gym.done(1, 2) == 1000 && gym.done(1, 1) == 1000)
        #expect(gym.late == nil && gym.set(1, 2).isDone)
        // A mistake: back to the moment of logging, in the window of the rest.
        gym.edit { WorkoutEditor.setEnded(minutesAgo: 0, in: $0, now: $1) }
        #expect(gym.done(1, 2) == 1040 && gym.left(1) == 115)
        // Undo takes each choice back, then the set; the first rest is untouched.
        #expect(try gym.undo().step.kind == .timed)
        #expect(gym.done(1, 2) == 1000 && gym.left(1) == 75 && gym.rest(1)?.endDate == before.endDate)
        #expect(try gym.undo().step.kind == .timed)
        #expect(gym.done(1, 2) == 1040 && gym.left(1) == 115 && gym.late == late, "As before the choice, the offer too")
        _ = try gym.undo()
        #expect(!gym.set(1, 2).isDone && gym.rest(1) == before)
    }

    @Test func aRestThatWasEndedJustBeforeCanBeKept() throws {
        for (seconds, isShown) in [(0.0, true), (15, true), (16, false)] {
            var gym = Gym()
            gym.log(1, 1, at: 1000)
            gym.time = 1080
            var rest = try #require(gym.rest(1))
            rest.skip(now: gym.now)
            gym.edit { log, _ in WorkoutEditor.keepRest(rest, in: log) }
            gym.log(1, 2, at: 1080 + seconds)
            #expect((gym.late != nil) == isShown)
            guard isShown else { continue }
            #expect(gym.late?.guess.remaining(at: gym.now) == 40 - seconds)
            gym.edit { WorkoutEditor.setEnded(.keepRest, in: $0, now: $1) }
            #expect(gym.left(1) == 40 - seconds && gym.rest(1)?.wasSkipped == false)
        }
    }

    @Test func aChangedRestIsKeptAsItWas() {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        gym.edit { WorkoutEditor.setRest(200, afterSet: F.setID(1, 1), in: $0, now: $1) }
        gym.log(1, 2, at: 1050)
        gym.edit { WorkoutEditor.setEnded(.keepRest, in: $0, now: $1) }
        #expect(gym.left(1) == 150)
    }

    @Test func afterALongTimeTheMinutesAreOffered() throws {
        // The rest was over at 1120. Done right after it: about 1160, three minutes before.
        var gym = second(after: 340)
        let late = try #require(gym.late)
        #expect(late.reason == .restLongOver && late.guess.choice == .minutesAgo(3))
        #expect(late.options.map(\.choice) == [.minutesAgo(1), .minutesAgo(2), .minutesAgo(3)])
        #expect(late.guess.remaining(at: gym.now) == 0 && late.options[0].remaining(at: gym.now) == 60)
        gym.time += 5
        gym.edit { WorkoutEditor.setEnded(.minutesAgo(1), in: $0, now: $1) }
        #expect(gym.done(1, 2) == 1280 && gym.left(1) == 55)
        #expect(second(after: 260).late?.guess.choice == .minutesAgo(2), "Over for 140 s, 40 of them for the set")
        #expect(second(after: 241, rest: 60).late?.guess.choice == .minutesAgo(2))
        #expect(second(after: 1300).late?.guess.choice == .minutesAgo(3), "Never more than can be chosen")
    }

    @Test func neverBeforeTheSetBeforeAndNeverInTheFuture() {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        gym.log(1, 2, at: 1100)
        #expect(gym.logged.minutesSinceSet(now: gym.now) == [0, 1])
        gym.edit { WorkoutEditor.setEnded(minutesAgo: 3, in: $0, now: $1) }
        #expect(gym.done(1, 2) == 1000)
        gym.edit { WorkoutEditor.setEnded(minutesAgo: 1, in: $0, now: $1) }
        #expect(gym.done(1, 2) == 1040 && gym.left(1) == 60)
        // The clock was set back meanwhile: not later than the moment it was logged.
        gym.time = 900
        gym.edit { WorkoutEditor.setEnded(minutesAgo: -5, in: $0, now: $1) }
        #expect(gym.done(1, 2) == 1100)
        // The first set of the workout: not before the workout.
        var first = Gym()
        first.log(1, 1, at: 90)
        #expect(first.logged.minutesSinceSet(now: first.now) == [0, 1])
        first.edit { WorkoutEditor.setEnded(minutesAgo: 3, in: $0, now: $1) }
        #expect(first.done(1, 1) == 0)
    }

    @Test func theSameExerciseTwiceInTheWorkoutCountsAsOne() {
        var double = F.exercise(2, rest: 120)
        double.exerciseID = Fixed.uuid(8901)
        var gym = Gym([F.exercise(1, rest: 120), double])
        gym.log(1, 1, at: 1000)
        gym.log(2, 1, at: 1100)
        gym.edit { WorkoutEditor.setEnded(minutesAgo: 3, in: $0, now: $1) }
        #expect(gym.done(2, 1) == 1000)
    }

    @Test func whoWasBusyWithAnotherExerciseIsNotAsked() {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        gym.log(2, 1, at: 1200)
        gym.log(1, 2, at: 1400)
        #expect(gym.late == nil, "The rest of exercise 1 was over for 280 s, that of 2 only for 80 s")
        // In turns the own rest may still run: no reason to ask either.
        gym.log(2, 2, at: 1440)
        gym.log(1, 3, at: 1455)
        #expect(gym.late == nil)
    }

    @Test func whoDoesNotUseItIsNotAskedAgain() {
        var gym = Gym([F.exercise(1, rest: 120, types: Array(repeating: .working, count: 8))])
        gym.log(1, 1, at: 1000)
        gym.log(1, 2, at: 1050)
        #expect(gym.late?.reason == .restStillRuns)
        gym.log(1, 3, at: 1100)
        #expect(gym.late == nil)
        // The other reason is still there, once.
        gym.log(1, 4, at: 1400)
        #expect(gym.late?.reason == .restLongOver)
        gym.log(1, 5, at: 1700)
        #expect(gym.late == nil)
        // Who used it is asked again.
        var used = Gym([F.exercise(1, rest: 120, types: Array(repeating: .working, count: 8))])
        used.log(1, 1, at: 1000)
        used.log(1, 2, at: 1050)
        used.edit { WorkoutEditor.setEnded(.keepRest, in: $0, now: $1) }
        used.log(1, 3, at: 1060)
        #expect(used.late?.reason == .restStillRuns)
    }

    @Test func aCorrectedTimeIsAStepOfItsOwn() throws {
        var gym = second(after: 340)
        gym.edit { WorkoutEditor.changeLoggedSet(F.setID(1, 2), in: $0, rest: nil, now: $1) { $0.reps = 7 } }
        gym.edit { WorkoutEditor.setEnded(.minutesAgo(2), in: $0, now: $1) }
        #expect(gym.done(1, 2) == 1220)
        try gym.relaunch()
        // A change after it keeps the corrected time.
        gym.edit { WorkoutEditor.changeLoggedSet(F.setID(1, 2), in: $0, rest: nil, now: $1) { $0.reps = 8 } }
        #expect(try gym.undo().step.kind == .changed)
        #expect(gym.set(1, 2).reps == 7 && gym.done(1, 2) == 1220)
        let undone = try gym.undo()
        #expect(undone.step.kind == .timed && undone.changesRest)
        #expect(gym.set(1, 2).reps == 7 && gym.done(1, 2) == 1340 && gym.left(1) == 120)
        _ = try gym.undo()
        #expect(gym.set(1, 2).reps == nil && gym.done(1, 2) == 1340, "The change before it does not bring the corrected time back")
        _ = try gym.undo()
        #expect(gym.done(1, 2) == nil)
    }

    @Test func justNowIsNoStep() {
        var gym = second(after: 340)
        let steps = gym.logged.log.steps
        gym.edit { WorkoutEditor.setEnded(minutesAgo: 0, in: $0, now: $1) }
        #expect(gym.late == nil && gym.logged.log.steps == steps)
    }

    @Test func aCorrectionOutlivesUndoOfAChange() throws {
        var gym = second(after: 340)
        gym.edit { WorkoutEditor.setEnded(.minutesAgo(2), in: $0, now: $1) }
        gym.edit { WorkoutEditor.changeLoggedSet(F.setID(1, 2), in: $0, rest: nil, now: $1) { $0.reps = 7 } }
        _ = try gym.undo()
        #expect(gym.set(1, 2).reps == nil && gym.done(1, 2) == 1220)
        _ = try gym.undo()
        #expect(gym.done(1, 2) == 1340)
        _ = try gym.undo()
        #expect(gym.done(1, 2) == nil && gym.logged.minutesSinceSet(now: gym.now) == [])
    }

    @Test func aChoiceThatIsNotOfferedChangesNothing() {
        let gym = second(after: 40)
        #expect(WorkoutEditor.setEnded(.minutesAgo(2), in: gym.logged, now: gym.now) == gym.logged)
        let none = second(after: 130)
        #expect(WorkoutEditor.setEnded(.keepRest, in: none.logged, now: none.now) == none.logged)
    }
}

@Suite("Rest per exercise: Start now")
struct StartNowTests {
    private typealias F = RestFixtures

    /// One set done at 1000, its rest of two minutes ended after 30 seconds.
    private func started() -> (gym: Gym, before: LoggedWorkout) {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        gym.time = 1030
        let before = gym.logged
        gym.edit { WorkoutEditor.endRest(afterSet: F.setID(1, 1), in: $0, now: $1) }
        return (gym, before)
    }

    @Test func itEndsTheRestAndTakesNothingAway() {
        let (gym, before) = started()
        #expect(gym.rest(1)?.wasSkipped == true && gym.rest(1)?.endDate == gym.now && gym.left(1) == 0)
        #expect(gym.logged.workout == before.workout, "The set stays as it is")
        #expect(gym.logged.log.questionSetID == F.setID(1, 1), "It can still be answered")
        #expect(gym.logged.log.steps.map(\.kind) == [.logged, .restEnded])
        // Twice, or for another set: nothing.
        #expect(WorkoutEditor.endRest(afterSet: F.setID(1, 1), in: gym.logged, now: gym.now) == gym.logged)
        #expect(WorkoutEditor.endRest(afterSet: F.setID(1, 2), in: gym.logged, now: gym.now) == gym.logged)
    }

    @Test func undoBringsTheRestBackWhereItWouldBeNow() throws {
        var (gym, before) = started()
        try gym.relaunch()
        gym.time = 1050
        #expect(gym.logged.log.lastStep(in: gym.logged.workout, now: gym.now)?.kind == .restEnded)
        let undone = try gym.undo()
        #expect(undone.step.kind == .restEnded && undone.changesRest)
        #expect(gym.left(1) == 70 && gym.rest(1)?.wasSkipped == false)
        #expect(gym.logged == before)
        _ = try gym.undo()
        #expect(!gym.set(1, 1).isDone)
    }

    @Test func aRestThatWouldBeOverIsNotBroughtBack() throws {
        var (gym, _) = started()
        gym.time = 1121
        #expect(gym.logged.log.lastStep(in: gym.logged.workout, now: gym.now)?.kind == .logged)
        #expect(try gym.undo().step.kind == .logged, "Undo does something that can be seen: it takes the set")
        #expect(!gym.set(1, 1).isDone)
    }

    @Test func aChosenLengthIsStillThere() throws {
        var gym = Gym()
        gym.log(1, 1, at: 1000)
        gym.edit { WorkoutEditor.setRest(240, afterSet: F.setID(1, 1), in: $0, now: $1) }
        gym.time = 1030
        gym.edit { WorkoutEditor.endRest(afterSet: F.setID(1, 1), in: $0, now: $1) }
        #expect(gym.left(1) == 0)
        gym.time = 1040
        _ = try gym.undo()
        #expect(gym.left(1) == 200)
    }
}

@Suite("Rest per exercise: taking turns")
struct TurnTakingTests {
    private typealias F = RestFixtures

    /// A, B, A at 0, 60 and 150 s.
    private func turns(_ exercises: [WorkoutExerciseRecord]? = nil) -> Gym {
        var gym = exercises.map { Gym($0) } ?? Gym()
        gym.log(1, 1, at: 0)
        gym.log(2, 1, at: 60)
        gym.log(1, 2, at: 150)
        return gym
    }

    @Test func afterABAItGoesOnByItself() throws {
        var gym = Gym()
        gym.log(1, 1, at: 0)
        gym.log(2, 1, at: 60)
        #expect(gym.logged.turns == nil && gym.next == [2, 2])
        gym.log(1, 2, at: 150)
        #expect(gym.logged.turns == TurnTaking(firstID: F.exerciseID(1), secondID: F.exerciseID(2), causedBy: F.setID(1, 2)))
        // B is next, with what is left of its own rest.
        #expect(gym.next == [2, 2])
        #expect(gym.shown == gym.rest(2) && gym.left(2) == 30 && gym.left(1) == 120)
        gym.log(2, 2, at: 200)
        #expect(gym.next == [1, 3] && gym.shown == gym.rest(1) && gym.left(1) == 70)
        // Its rest is over when the other one took long: it is free at once.
        gym.log(1, 3, at: 400)
        #expect(gym.logged.turns == nil, "Exercise 1 is finished")
        #expect(gym.next == [2, 3] && gym.shown == nil && gym.left(2) == 0)
        gym.log(2, 3, at: 450)
        #expect(gym.next == [3, 1] && gym.shown == gym.rest(2))
        #expect(gym.logged.workout.exercises.allSatisfy { $0.supersetGroup == nil })
    }

    @Test func undoOfThatSetTakesItBack() throws {
        var gym = turns()
        gym.log(2, 2, at: 200)
        _ = try gym.undo()
        #expect(gym.logged.turns != nil, "It was not this set")
        _ = try gym.undo()
        #expect(gym.logged.turns == nil && gym.next == [2, 2])
        gym.log(1, 2, at: 300)
        #expect(gym.logged.turns != nil)
    }

    @Test func stopStaysForThisWorkout() throws {
        var gym = turns()
        gym.edit { log, _ in WorkoutEditor.stopTakingTurns(in: log) }
        #expect(gym.logged.turns == nil && gym.next == [1, 3])
        gym.log(2, 2, at: 260)
        gym.log(1, 3, at: 400)
        #expect(gym.logged.turns == nil)
        var undone = turns()
        undone.log(2, 2, at: 200)
        undone.edit { log, _ in WorkoutEditor.stopTakingTurns(in: log) }
        _ = try undone.undo()
        #expect(undone.logged.turns == nil, "Undo of a set does not start it again")
    }

    @Test func aThirdExerciseOrTwoInARowEndIt() {
        var third = turns()
        third.log(3, 1, at: 220)
        #expect(third.logged.turns == nil && third.next == [3, 2])
        var same = turns([F.exercise(1, rest: 120, types: Array(repeating: .working, count: 5)), F.exercise(2, rest: 120)])
        same.log(1, 3, at: 300)
        #expect(same.logged.turns == nil && same.next == [1, 4])
        // Again there and back: again turns.
        same.log(2, 2, at: 340)
        same.log(1, 4, at: 430)
        #expect(same.logged.turns != nil && same.next == [2, 3])
    }

    @Test func aWarmUpDoesNotCount() {
        let exercises = [F.exercise(1, rest: 90, types: [.warmup, .working, .working, .working]), F.exercise(2, rest: 90)]
        var gym = Gym(exercises)
        gym.log(1, 1, at: 0)
        gym.log(2, 1, at: 60)
        gym.log(1, 2, at: 150)
        #expect(gym.logged.turns == nil)
        gym.log(2, 2, at: 200)
        #expect(gym.logged.turns != nil && gym.next == [1, 2])
        // A warm-up in the middle stays at its exercise.
        #expect(WorkoutNext.exercise(afterLoggingIn: F.exerciseID(1), wasWarmup: true, decision: .noRest, workout: gym.logged.workout, turns: gym.logged.turns) == nil)
    }

    @Test func aSupersetOfThePlanStaysAsItIs() {
        var gym = Gym([F.exercise(1, rest: 90, group: 1), F.exercise(2, rest: 90, group: 1), F.exercise(3, rest: 90)])
        gym.log(1, 1, at: 0)
        gym.log(2, 1, at: 30)
        gym.log(1, 2, at: 150)
        #expect(gym.logged.turns == nil && gym.next == [2, 2])
        // With an exercise outside: neither.
        gym.log(3, 1, at: 200)
        gym.log(1, 3, at: 300)
        #expect(gym.logged.turns == nil)
    }

    @Test func nothingIsLeftToTakeTurnsWith() {
        let gym = turns([F.exercise(1, rest: 90), F.exercise(2, rest: 90, types: [.working])])
        #expect(gym.logged.turns == nil && gym.next == [1, 3])
    }

    @Test func theOrderOfLoggingCountsNotTheClock() {
        // All three at the same moment, or the clock set back in between.
        var same = Gym()
        same.log(1, 1, at: 100)
        same.log(2, 1, at: 100)
        same.log(1, 2, at: 100)
        #expect(same.logged.turns != nil && same.next == [2, 2])
        var back = Gym()
        back.log(1, 1, at: 1000)
        back.log(2, 1, at: 500)
        back.log(1, 2, at: 560)
        #expect(back.logged.turns != nil && back.next == [2, 2] && back.left(2) == 60)
    }

    @Test func theSetThatWaitsIsTheOneOfThePartner() throws {
        var gym = turns()
        gym.time = 239
        #expect(gym.logged.waitingSet(now: gym.now) == nil)
        gym.time = 240
        let waiting = try #require(gym.logged.waitingSet(now: gym.now))
        #expect(waiting.next.setID == F.setID(2, 2) && waiting.since == Fixed.time(180))
    }
}

@Suite("The same exercise twice in one workout")
struct TwiceInOneWorkoutTests {
    private typealias Kit = SessionKit

    /// Chest press twice, with the lat pulldown between; 40 kg in the first block and 30 kg in the second the last time.
    private func start() -> (workout: WorkoutRecord, history: [WorkoutRecord]) {
        let day = Kit.planDay([
            Kit.item(Kit.chestPress, order: 0, sets: 2), Kit.item(Kit.latPulldown, order: 1, sets: 2), Kit.item(Kit.chestPress, order: 2, sets: 2),
        ])
        let history = [ProgressionKit.workout(day: -7, planDay: Kit.upperA, id: Fixed.uuid(8302), [
            ProgressionKit.entry(Kit.chestPress, ProgressionKit.sets(40, [12, 12])),
            ProgressionKit.entry(Kit.latPulldown, ProgressionKit.sets(50, [10, 10])),
            ProgressionKit.entry(Kit.chestPress, ProgressionKit.sets(30, [12, 11])),
        ])]
        let ids = Kit.IDs()
        let workout = WorkoutBuilder.start(planDay: day, exercises: Kit.library, history: history, now: Kit.now, idGenerator: ids.next)
        return (workout, history)
    }

    @Test func goingBackGivesTheNumbersOfTheRightBlock() throws {
        let (workout, history) = start()
        let entries = workout.orderedExercises
        #expect(entries.map(\.exerciseID) == [Kit.chestPress, Kit.latPulldown, Kit.chestPress])
        let first = entries[0].id
        // The second block goes to the top; then the offer of the first one is taken and given back.
        var log = WorkoutLog()
        let moved = WorkoutEditor.reorderExercises(in: workout, order: [entries[2].id, first, entries[1].id], now: Kit.later)
        log.noteOrder(from: workout, to: moved)
        #expect(log.startOrder == entries.map(\.id))
        let taken = WorkoutEditor.applySuggestion(toExercise: first, in: moved, now: Kit.later)
        let back = WorkoutEditor.withdrawOffer(forExercise: first, in: taken, history: history, startOrder: log.startOrder, now: Kit.evenLater)
        let sets = try #require(back.exercises.first { $0.id == first }).orderedSets
        #expect(sets.map(\.weightKg) == [40, 40] && sets.map(\.reps) == [12, 12])
        // The first order is kept, also when the order changes again.
        log.noteOrder(from: moved, to: workout)
        #expect(log.startOrder == entries.map(\.id))
    }

    @Test func loggingEarlyNotesTheOrder() {
        let (workout, _) = start()
        let entries = workout.orderedExercises
        let logged = WorkoutEditor.logSet(
            entries[2].orderedSets[0].id, in: LoggedWorkout(workout: workout, log: WorkoutLog()), rest: nil, now: Kit.later
        ).logged
        #expect(logged.workout.orderedExercises.map(\.id) == [entries[2].id, entries[0].id, entries[1].id])
        #expect(logged.log.startOrder == entries.map(\.id))
    }

    @Test func addingOrRemovingIsNoNewOrder() {
        let (workout, _) = start()
        var log = WorkoutLog()
        let removed = WorkoutEditor.removeExercise(workout.orderedExercises[0].id, from: workout, now: Kit.later)
        log.noteOrder(from: workout, to: removed)
        log.noteOrder(from: removed, to: workout)
        #expect(log.startOrder.isEmpty)
    }
}
