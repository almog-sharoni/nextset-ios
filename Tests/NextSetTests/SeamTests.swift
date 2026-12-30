import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// A clock a test moves by hand.
final class TestClock: @unchecked Sendable {
    var date: Date

    init(_ date: Date = Sample.base) {
        self.date = date
    }

    /// The app clock that shows this clock's date.
    var clock: AppClock {
        AppClock { [self] in date }
    }

    func advance(by seconds: TimeInterval) {
        date = date.addingTimeInterval(seconds)
    }
}

/// The shared services and screens several features build on (docs/CONTRIBUTING.md section 13): the
/// clock, the rest timer and the logic of the shared sheets and detail screens.
@MainActor
@Suite("Seams")
struct SeamTests {
    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    // MARK: Clock

    @Test("AppServices.now() follows the clock it was given; the system clock is the default")
    func servicesClock() throws {
        let store = try TestStore()
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        let time = TestClock()

        let services = AppServices(container: store.container, settings: settings, clock: time.clock)
        #expect(services.now() == Sample.base)
        time.advance(by: 60)
        #expect(services.now() == Sample.base.addingTimeInterval(60))
        #expect(AppClock.fixed(Sample.base).now() == Sample.base)

        let before = Date()
        let system = AppServices(container: store.container, settings: settings).now()
        #expect(system >= before && system <= Date())

        // The rest timer of the services uses the same clock and the same settings.
        services.restTimer.start(seconds: 60, exerciseName: "Squat")
        #expect(services.restTimer.state?.startDate == time.date)
        #expect(settings.restTimerState == services.restTimer.state)
    }

    // MARK: Rest timer

    @Test("The rest timer starts from a rest decision, extends, skips and persists every change")
    func restTimer() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        let time = TestClock()
        let timer = RestTimerController(settings: settings, clock: time.clock)

        #expect(timer.state == nil)
        #expect(timer.remaining(at: time.date) == 0)
        #expect(timer.secondsRemaining(at: time.date) == 0)
        #expect(!timer.isRunning(at: time.date))
        #expect(!timer.isOver(at: time.date))
        #expect(timer.progress(at: time.date) == 1)

        // Decisions that start nothing.
        #expect(!timer.start(.noRest, exerciseName: "Squat"))
        #expect(!timer.start(.continueSuperset(nextWorkoutExerciseID: Sample.id(1)), exerciseName: "Squat"))
        #expect(!timer.start(seconds: 0, exerciseName: "Squat"))
        timer.extend()
        timer.skip()
        #expect(timer.state == nil)
        #expect(settings.restTimerState == nil)

        let workoutID = Sample.id(2)
        #expect(timer.start(
            .start(seconds: 90),
            exerciseName: "Squat",
            exerciseID: Sample.id(3),
            workoutID: workoutID,
            workoutExerciseID: Sample.id(4),
            setID: Sample.id(5)
        ))
        let started = try #require(timer.state)
        #expect(started.exerciseName == "Squat")
        #expect(started.exerciseID == Sample.id(3))
        #expect(started.workoutID == workoutID)
        #expect(started.workoutExerciseID == Sample.id(4))
        #expect(started.setID == Sample.id(5))
        #expect(started.startDate == Sample.base)
        #expect(started.endDate == Sample.base.addingTimeInterval(90))
        #expect(settings.restTimerState == started)
        #expect(timer.secondsRemaining(at: time.date) == 90)

        time.advance(by: 30)
        #expect(timer.secondsRemaining(at: time.date) == 60)
        #expect(timer.remaining(at: time.date) == 60)
        #expect(timer.isRunning(at: time.date))
        #expect(!timer.isOver(at: time.date))

        timer.extend()
        #expect(timer.secondsRemaining(at: time.date) == 90)
        #expect(settings.restTimerState == timer.state)

        timer.skip()
        #expect(timer.state?.wasSkipped == true)
        #expect(!timer.isRunning(at: time.date))
        #expect(!timer.isOver(at: time.date), "A skipped rest is not announced as over")
        #expect(settings.restTimerState?.wasSkipped == true)

        // +30 on a rest that is over starts a new rest for the same exercise.
        timer.extend(by: 30)
        #expect(timer.secondsRemaining(at: time.date) == 30)
        #expect(timer.state?.wasSkipped == false)
        #expect(timer.state?.exerciseName == "Squat")
        #expect(timer.isRunning(at: time.date))

        time.advance(by: 31)
        #expect(timer.isOver(at: time.date))
        #expect(timer.secondsRemaining(at: time.date) == 0)

        timer.clear(ifWorkout: Sample.id(99))
        #expect(timer.state != nil)
        timer.clear(ifWorkout: workoutID)
        #expect(timer.state == nil)
        #expect(settings.restTimerState == nil)

        // A state built by LiftCore becomes the timer as it is.
        let built = RestTimerState.start(duration: 45, now: time.date, exerciseName: "Row")
        timer.start(built)
        #expect(timer.state == built)
        #expect(settings.restTimerState == built)
        timer.clear()
        #expect(timer.state == nil)
        #expect(settings.restTimerState == nil)
    }

    @Test("After a launch a running rest goes on; one that ended meanwhile is removed")
    func restTimerRestore() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        let time = TestClock()

        let first = RestTimerController(settings: settings, clock: time.clock)
        first.start(seconds: 120, exerciseName: "Squat", workoutID: Sample.id(2))
        let saved = try #require(first.state)

        // A relaunch 20 seconds later: new settings object on the same defaults, new controller.
        time.advance(by: 20)
        let relaunched = RestTimerController(settings: SharedSettings(defaults: scratch.defaults), clock: time.clock)
        #expect(relaunched.state == nil, "Nothing is read before restoreAfterLaunch()")
        relaunched.restoreAfterLaunch()
        #expect(relaunched.state == saved)
        #expect(relaunched.secondsRemaining(at: time.date) == 100)

        // A relaunch after the end: no old "rest over".
        time.advance(by: 200)
        let later = RestTimerController(settings: SharedSettings(defaults: scratch.defaults), clock: time.clock)
        later.restoreAfterLaunch()
        #expect(later.state == nil)
        #expect(SharedSettings(defaults: scratch.defaults).restTimerState == nil)

        // A skipped rest is not restored either.
        let skipping = RestTimerController(settings: settings, clock: time.clock)
        skipping.start(seconds: 120, exerciseName: "Squat")
        skipping.skip()
        let afterSkip = RestTimerController(settings: SharedSettings(defaults: scratch.defaults), clock: time.clock)
        afterSkip.restoreAfterLaunch()
        #expect(afterSkip.state == nil)
    }

    @Test("Marking a set done in the store gives a decision the rest timer starts from")
    func restTimerFromTheStore() throws {
        let world = try StoreWorld()
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let time = TestClock()
        let timer = RestTimerController(settings: SharedSettings(defaults: scratch.defaults), clock: time.clock)

        let workout = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: time.date)
        let entry = try #require(workout.orderedExercises.first)
        let set = try #require(entry.orderedSets.first)
        let completion = try world.workouts.markSetDone(set.id, in: workout.id, now: time.date)
        let started = timer.start(
            completion.restDecision,
            exerciseName: "Chest Press",
            exerciseID: entry.exerciseID,
            workoutID: workout.id,
            workoutExerciseID: entry.id,
            setID: set.id
        )
        #expect(started == completion.restDecision.startsTimer)
        if let seconds = completion.restDecision.seconds {
            #expect(timer.secondsRemaining(at: time.date) == seconds)
            #expect(timer.state?.setID == set.id)
        } else {
            #expect(timer.state == nil)
        }
    }

    // MARK: Exercise picker

    @Test("The exercise picker offers the exercises that are not archived and not excluded")
    func pickerCandidates() throws {
        let world = try StoreWorld()
        let all = try world.exercises.exercises()
        #expect(all.count >= 3)
        let offered = try ExercisePickerSheet.candidates(search: "", excluding: [], in: world.exercises)
        #expect(offered.map(\.id) == all.map(\.id), "Everything, in the order of the library")

        let excluded = all[0]
        let archived = all[1]
        try world.exercises.setArchived(true, exercise: archived.id)
        let filtered = try ExercisePickerSheet.candidates(search: "", excluding: [excluded.id], in: world.exercises)
        #expect(!filtered.contains { $0.id == excluded.id })
        #expect(!filtered.contains { $0.id == archived.id })
        #expect(filtered.count == all.count - 2)

        let target = all[2]
        let found = try ExercisePickerSheet.candidates(search: target.name.uppercased(), excluding: [], in: world.exercises)
        #expect(found.contains { $0.id == target.id })
        #expect(try ExercisePickerSheet.candidates(search: "zzzzqqqq", excluding: [], in: world.exercises).isEmpty)

        let english = ExercisePickerSheet.caption(of: target, language: .english)
        let hebrew = ExercisePickerSheet.caption(of: target, language: .hebrew)
        #expect(english == "\(target.muscleGroup.displayName(in: .english)) · \(target.equipment.displayName(in: .english))")
        #expect(hasHebrewLetters(hebrew))
        #expect(!hasHebrewLetters(english))
    }

    // MARK: Exercise detail

    @Test("The exercise detail reads the exercise and its sessions, newest first")
    func exerciseDetailSnapshot() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let older = try world.logSession(at: Sample.base, ids: ids, weight: 40)
        let newer = try world.logSession(at: Sample.base.addingTimeInterval(week), ids: ids, weight: 42.5)
        let exerciseID = try #require(newer.orderedExercises.first?.exerciseID)

        let snapshot = try ExerciseDetailView.snapshot(of: exerciseID, exercises: world.exercises, workouts: world.workouts)
        #expect(snapshot.exercise?.id == exerciseID)
        #expect(snapshot.sessions.map(\.workoutID) == [newer.id, older.id])
        #expect(snapshot.sessions.allSatisfy { !$0.sets.isEmpty })

        let limited = try ExerciseDetailView.snapshot(
            of: exerciseID, exercises: world.exercises, workouts: world.workouts, limit: 1
        )
        #expect(limited.sessions.map(\.workoutID) == [newer.id])

        let missing = try ExerciseDetailView.snapshot(of: Sample.id(987_654), exercises: world.exercises, workouts: world.workouts)
        #expect(missing.exercise == nil)
        #expect(missing.sessions.isEmpty)

        let exercise = try #require(snapshot.exercise)
        #expect(ExerciseDetailView.caption(of: exercise, language: .english).contains(" · "))
        #expect(hasHebrewLetters(ExerciseDetailView.caption(of: exercise, language: .hebrew)))
    }

    @Test("Working sets are numbered among the working sets; other types have no number")
    func workingNumbers() {
        func set(_ number: Int, _ type: SetType) -> SetRecord {
            SetRecord(id: Sample.id(number), order: number, type: type, weightKg: 40, reps: 10, updatedAt: Sample.base)
        }
        let sets = [set(1, .warmup), set(2, .working), set(3, .working), set(4, .drop)]
        #expect(ExerciseDetailView.workingNumber(of: sets[0], in: sets) == nil)
        #expect(ExerciseDetailView.workingNumber(of: sets[1], in: sets) == 1)
        #expect(ExerciseDetailView.workingNumber(of: sets[2], in: sets) == 2)
        #expect(ExerciseDetailView.workingNumber(of: sets[3], in: sets) == nil)
        #expect(WorkoutDetailView.workingNumber(of: sets[2], in: sets) == 2)
    }

    // MARK: Workout detail

    @Test("The workout detail reads the workout and the names of its exercises")
    func workoutDetailSnapshot() throws {
        let world = try StoreWorld()
        let finished = try world.logSession(at: Sample.base, ids: IDSource())

        let snapshot = try WorkoutDetailView.snapshot(of: finished.id, workouts: world.workouts, exercises: world.exercises)
        let workout = try #require(snapshot.workout)
        #expect(workout.id == finished.id)
        #expect(workout.isDone)
        let library = try world.exercises.exercisesByID()
        for entry in workout.exercises {
            #expect(snapshot.exerciseNames[entry.exerciseID] == library[entry.exerciseID]?.name)
            #expect(snapshot.exerciseNames[entry.exerciseID]?.isEmpty == false)
        }

        let missing = try WorkoutDetailView.snapshot(of: Sample.id(987_654), workouts: world.workouts, exercises: world.exercises)
        #expect(missing.workout == nil)
        #expect(missing.exerciseNames.isEmpty)
    }

    // MARK: Log weight

    @Test("Logging a weight stores what was typed, in kg, at the given time")
    func logWeight() throws {
        let world = try StoreWorld()

        let first = try LogWeightSheet.log("82,4", unit: .kg, date: nil, now: Sample.base, in: world.body)
        #expect(first.kind == .weight)
        #expect(first.value == 82.4)
        #expect(first.date == Sample.base)

        let measuredAt = Sample.base.addingTimeInterval(-3600)
        let second = try LogWeightSheet.log("180", unit: .lb, date: measuredAt, now: Sample.base, in: world.body)
        #expect(second.value == Units.kilograms(fromDisplayValue: 180, in: .lb))
        #expect(second.date == measuredAt)
        #expect(try world.body.measurements(kind: .weight).count == 2)

        for text in ["", "abc", "0", "-3", "1.2.3"] {
            #expect(LogWeightSheet.kilograms(fromInput: text, unit: .kg) == nil, "\(text) is not a weight")
            #expect(throws: StoreError.self) {
                try LogWeightSheet.log(text, unit: .kg, date: nil, now: Sample.base, in: world.body)
            }
        }
        #expect(try world.body.measurements(kind: .weight).count == 2, "A refused value stores nothing")
    }

    @Test("A failed save is explained in English and in Hebrew")
    func logWeightMessages() {
        let invalid = StoreError.invalidValue(field: "weight")
        let storage = StoreError.storage("disk full")
        #expect(LogWeightSheet.message(for: invalid, language: .english) == "Enter a weight above zero.")
        #expect(hasHebrewLetters(LogWeightSheet.message(for: invalid, language: .hebrew)))
        let english = LogWeightSheet.message(for: storage, language: .english)
        #expect(english.hasPrefix("The weight was not saved. "))
        #expect(english.contains("disk full"))
        let hebrew = LogWeightSheet.message(for: storage, language: .hebrew)
        #expect(hasHebrewLetters(hebrew))
        #expect(hebrew.contains("disk full"))
        #expect(!hebrew.contains("%"))
    }

    // MARK: Number input

    @Test("Typed numbers are read with a decimal point or comma", arguments: [
        ("82.4", 82.4 as Double?), ("82,4", 82.4), (" 80 ", 80), (".5", 0.5), ("5.", 5), ("٨٢٫٤", 82.4),
        ("-5", -5), ("", nil), ("abc", nil), ("1.2.3", nil), ("1e5", nil), ("12 kg", nil),
    ])
    func numberInput(text: String, expected: Double?) {
        #expect(NumberInput.decimal(text) == expected)
    }

    @Test("A typed weight is converted to kg without rounding")
    func numberInputKilograms() {
        #expect(NumberInput.kilograms("42.5", unit: .kg) == 42.5)
        #expect(NumberInput.kilograms("100", unit: .lb) == Units.kilograms(fromDisplayValue: 100, in: .lb))
        #expect(NumberInput.kilograms("", unit: .kg) == nil)
    }

    @Test("The time left on the rest timer is spoken in minutes and seconds, in both languages")
    func spokenCountdown() {
        #expect(DurationText.spokenCountdown(90, language: .english) == "1 minute, 30 seconds")
        #expect(DurationText.spokenCountdown(120, language: .english) == "2 minutes")
        #expect(DurationText.spokenCountdown(45, language: .english) == "45 seconds")
        #expect(DurationText.spokenCountdown(-3, language: .english) == DurationText.spokenCountdown(0, language: .english))
        let hebrew = DurationText.spokenCountdown(90, language: .hebrew)
        #expect(hebrew.contains("30"))
        #expect(hebrew != DurationText.spokenCountdown(90, language: .english))
    }
}
