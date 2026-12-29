import Foundation
import Testing
@testable import LiftCore

@Suite("Session: swap candidates")
struct SwapCandidatesTests {
    /// The standard workout: chest press, lat pulldown, cable crunch.
    static func workout(notFeelingWell: Bool = false) -> WorkoutRecord {
        SessionKit.start(notFeelingWell: notFeelingWell)
    }

    static func candidates(
        for exerciseID: UUID,
        in workout: WorkoutRecord,
        library: [ExerciseRecord] = SessionKit.library,
        history: [WorkoutRecord] = []
    ) -> [SwapCandidate] {
        SwapCandidates.candidates(
            forExercise: SessionKit.entry(exerciseID, in: workout).id, in: workout, exercises: library, history: history
        )
    }

    @Test("the same muscle group comes first, by name; then the other groups in their usual order")
    func ordering() {
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout())
        #expect(result.map(\.exercise.id) == [
            SessionKit.dbBench, SessionKit.inclinePress,          // chest, by name
            SessionKit.assistedPullUp,                             // back
            SessionKit.lateralRaise,                               // side delts
            SessionKit.legPress,                                   // quads
            SessionKit.reverseCrunch,                              // abs
        ])
        #expect(result.map(\.isSameMuscleGroup) == [true, true, false, false, false, false])
    }

    @Test("the muscle group is the one of the exercise being swapped")
    func orderingForAnotherGroup() {
        let result = Self.candidates(for: SessionKit.latPulldown, in: Self.workout())
        #expect(result.map(\.exercise.id) == [
            SessionKit.assistedPullUp,
            SessionKit.dbBench, SessionKit.inclinePress,
            SessionKit.lateralRaise, SessionKit.legPress, SessionKit.reverseCrunch,
        ])
        #expect(result.map(\.isSameMuscleGroup) == [true, false, false, false, false, false])
    }

    @Test("archived exercises are never offered")
    func archivedExcluded() {
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout())
        #expect(!result.contains { $0.exercise.id == SessionKit.pecFly })
        #expect(!result.contains { $0.exercise.isArchived })
    }

    @Test("exercises marked never suggest are never offered")
    func neverSuggestExcluded() {
        let result = Self.candidates(for: SessionKit.latPulldown, in: Self.workout())
        #expect(!result.contains { $0.exercise.id == SessionKit.deadlift })
    }

    @Test("a deadlift is never offered, whatever its switch says")
    func theNameRuleCannotBeSwitchedOff() {
        var library = SessionKit.library
        let index = library.firstIndex { $0.id == SessionKit.deadlift }!
        library[index].neverSuggest = false
        let result = Self.candidates(for: SessionKit.latPulldown, in: Self.workout(), library: library)
        // The spec says "never suggest deadlifts": a cleared switch (an old file, a careless
        // import) does not bring it back.
        #expect(!result.contains { $0.exercise.id == SessionKit.deadlift })
        #expect(result.first?.exercise.id == SessionKit.assistedPullUp)
    }

    @Test("the switch hides an exercise whose name says nothing")
    func theSwitchHidesAnyExercise() {
        var library = SessionKit.library
        let index = library.firstIndex { $0.id == SessionKit.assistedPullUp }!
        library[index].neverSuggest = true
        let result = Self.candidates(for: SessionKit.latPulldown, in: Self.workout(), library: library)
        #expect(!result.contains { $0.exercise.id == SessionKit.assistedPullUp })
    }

    @Test("exercises already in the workout are not offered, the swapped one included")
    func exercisesInTheWorkoutExcluded() {
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout())
        let offered = Set(result.map(\.exercise.id))
        #expect(offered.isDisjoint(with: [SessionKit.chestPress, SessionKit.latPulldown, SessionKit.cableCrunch]))
    }

    @Test("an exercise added to the workout stops being offered")
    func addedExerciseExcluded() {
        let workout = Self.workout()
        let added = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.dbBench), to: workout, history: [], now: SessionKit.later
        ).workout
        let result = Self.candidates(for: SessionKit.chestPress, in: added)
        #expect(result.filter { $0.isSameMuscleGroup }.map(\.exercise.id) == [SessionKit.inclinePress])
    }

    @Test("not feeling well leaves out exercises done lying on the floor")
    func floorExercisesExcludedWhenNotFeelingWell() {
        let well = Self.candidates(for: SessionKit.chestPress, in: Self.workout())
        #expect(well.contains { $0.exercise.id == SessionKit.reverseCrunch })
        let unwell = Self.candidates(for: SessionKit.chestPress, in: Self.workout(notFeelingWell: true))
        #expect(!unwell.contains { $0.exercise.isFloorExercise })
        #expect(unwell.map(\.exercise.id) == well.map(\.exercise.id).filter { $0 != SessionKit.reverseCrunch })
    }

    @Test("names are compared without regard to letter case")
    func namesIgnoreCase() {
        let library = SessionKit.library + [
            SessionKit.exercise(Fixed.uuid(8020), "cable fly", .chest),
            SessionKit.exercise(Fixed.uuid(8021), "Smith Bench", .chest),
        ]
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout(), library: library)
        #expect(result.filter { $0.isSameMuscleGroup }.map(\.exercise.name) == [
            "cable fly", "DB Bench Press", "Incline Chest Press Machine", "Smith Bench",
        ])
    }

    @Test("the order of the library does not matter, and an exercise listed twice is offered once")
    func libraryOrderDoesNotMatter() {
        let expected = Self.candidates(for: SessionKit.chestPress, in: Self.workout())
        let shuffled = Array(SessionKit.library.reversed()) + [SessionKit.exercise(SessionKit.dbBench)]
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout(), library: shuffled)
        #expect(result == expected)
    }

    @Test("each option carries its last result; options never done carry none")
    func lastResult() throws {
        let history = [
            ProgressionKit.workout(day: -5, planDay: SessionKit.upperB, id: Fixed.uuid(8401), [
                ProgressionKit.entry(SessionKit.dbBench, ProgressionKit.sets(18, [12, 11, 10])),
            ]),
        ]
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout(), history: history)
        let bench = try #require(result.first { $0.exercise.id == SessionKit.dbBench })
        let last = try #require(bench.lastResult)
        #expect(last.workoutID == Fixed.uuid(8401))
        #expect(last.topWeightKg == 18)
        #expect(last.repsAtTopWeight == [12, 11, 10])
        #expect(last.isSamePlanDay == false)
        #expect(result.filter { $0.exercise.id != SessionKit.dbBench }.allSatisfy { $0.lastResult == nil })
    }

    @Test("the last result prefers the same plan day, like everywhere else")
    func lastResultPrefersTheSamePlanDay() throws {
        let history = [
            ProgressionKit.workout(day: -9, planDay: SessionKit.upperA, id: Fixed.uuid(8401), [
                ProgressionKit.entry(SessionKit.dbBench, ProgressionKit.sets(16, [12, 12, 12])),
            ]),
            ProgressionKit.workout(day: -2, planDay: SessionKit.upperB, id: Fixed.uuid(8402), [
                ProgressionKit.entry(SessionKit.dbBench, ProgressionKit.sets(18, [10, 10, 10])),
            ]),
        ]
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout(), history: history)
        let bench = try #require(result.first { $0.exercise.id == SessionKit.dbBench })
        #expect(bench.lastResult?.workoutID == Fixed.uuid(8401))
        #expect(bench.lastResult?.isSamePlanDay == true)
        #expect(bench.lastResult?.topWeightKg == 16)
    }

    @Test("workouts that are open or started after this one are not a last result")
    func lastResultIgnoresLaterAndOpenWorkouts() throws {
        let history = [
            ProgressionKit.workout(day: 1, planDay: SessionKit.upperA, [
                ProgressionKit.entry(SessionKit.dbBench, ProgressionKit.sets(20, [12, 12, 12])),
            ]),
            ProgressionKit.workout(day: -1, planDay: SessionKit.upperA, status: .open, [
                ProgressionKit.entry(SessionKit.dbBench, ProgressionKit.sets(22, [12, 12, 12])),
            ]),
        ]
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout(), history: history)
        let bench = try #require(result.first { $0.exercise.id == SessionKit.dbBench })
        #expect(bench.lastResult == nil)
    }

    @Test("an unknown workout exercise has no candidates")
    func unknownWorkoutExercise() {
        let result = SwapCandidates.candidates(
            forExercise: Fixed.uuid(1), in: Self.workout(), exercises: SessionKit.library, history: []
        )
        #expect(result.isEmpty)
    }

    @Test("an exercise missing from the library still gets candidates, none marked same group")
    func exerciseMissingFromLibrary() {
        let workout = Self.workout()
        let library = SessionKit.library.filter { $0.id != SessionKit.chestPress }
        let result = Self.candidates(for: SessionKit.chestPress, in: workout, library: library)
        #expect(result.map(\.exercise.id) == [
            SessionKit.dbBench, SessionKit.inclinePress, SessionKit.assistedPullUp,
            SessionKit.lateralRaise, SessionKit.legPress, SessionKit.reverseCrunch,
        ])
        #expect(result.allSatisfy { !$0.isSameMuscleGroup })
    }

    @Test("an empty library gives no candidates")
    func emptyLibrary() {
        #expect(Self.candidates(for: SessionKit.chestPress, in: Self.workout(), library: []).isEmpty)
    }

    @Test("a candidate is identified by its exercise")
    func identity() {
        let result = Self.candidates(for: SessionKit.chestPress, in: Self.workout())
        #expect(result.map(\.id) == result.map(\.exercise.id))
    }

    // MARK: Seed library

    @Test("example plan: swapping the chest press offers the other chest exercises first")
    func seedChestPress() throws {
        let plan = SeedData.examplePlan(updatedAt: Fixed.now)
        let library = SeedData.exerciseLibrary(updatedAt: Fixed.now)
        let upperA = try #require(plan.days.first { $0.id == SeedData.PlanID.upperA })
        let workout = WorkoutBuilder.start(planDay: upperA, exercises: library, history: [], now: SessionKit.now)
        let entry = try #require(workout.exercises.first { $0.exerciseID == SeedData.ExerciseID.chestPressMachine })

        let result = SwapCandidates.candidates(forExercise: entry.id, in: workout, exercises: library, history: [])
        #expect(result.filter { $0.isSameMuscleGroup }.map(\.exercise.name) == [
            "DB Bench Press", "Incline Chest Press Machine", "Incline DB Press",
        ])
        // Everything in the library is offered except what the workout already has.
        #expect(result.count == library.count - workout.exercises.count)
        #expect(Set(result.map(\.exercise.id)).isDisjoint(with: Set(workout.exercises.map(\.exerciseID))))
    }

    @Test("example plan: with not feeling well the abdominal machine is swapped for the cable crunch only")
    func seedAbsWhenNotFeelingWell() throws {
        let plan = SeedData.examplePlan(updatedAt: Fixed.now)
        let library = SeedData.exerciseLibrary(updatedAt: Fixed.now)
        let lowerA = try #require(plan.days.first { $0.id == SeedData.PlanID.lowerA })

        let well = WorkoutBuilder.start(planDay: lowerA, exercises: library, history: [], now: SessionKit.now)
        let wellEntry = try #require(well.exercises.first { $0.exerciseID == SeedData.ExerciseID.totalAbdominal })
        let wellResult = SwapCandidates.candidates(forExercise: wellEntry.id, in: well, exercises: library, history: [])
        #expect(wellResult.filter { $0.isSameMuscleGroup }.map(\.exercise.name) == ["Cable Crunch", "Reverse Crunch"])

        let unwell = WorkoutBuilder.start(
            planDay: lowerA, exercises: library, history: [], now: SessionKit.now, notFeelingWell: true
        )
        let unwellEntry = try #require(unwell.exercises.first { $0.exerciseID == SeedData.ExerciseID.totalAbdominal })
        let unwellResult = SwapCandidates.candidates(forExercise: unwellEntry.id, in: unwell, exercises: library, history: [])
        #expect(unwellResult.filter { $0.isSameMuscleGroup }.map(\.exercise.name) == ["Cable Crunch"])
    }
}

@Suite("Session: floor exercises when not feeling well")
struct FloorExerciseAlternativesTests {
    static let plank = Fixed.uuid(8030)
    static let gluteBridge = Fixed.uuid(8031)
    static let hipThrust = Fixed.uuid(8032)

    static let library: [ExerciseRecord] = SessionKit.library + [
        SessionKit.exercise(plank, "Plank", .abs, floor: true),
        SessionKit.exercise(gluteBridge, "Glute Bridge", .glutes, floor: true),
        SessionKit.exercise(hipThrust, "Hip Thrust Machine", .glutes),
    ]

    /// Glute bridge (floor), chest press, reverse crunch (floor).
    static let floorDay = SessionKit.planDay([
        SessionKit.item(gluteBridge, order: 0, sets: 2),
        SessionKit.item(SessionKit.chestPress, order: 1, sets: 3),
        SessionKit.item(SessionKit.reverseCrunch, order: 2, sets: 2),
    ])

    static func start(_ day: PlanDayRecord = floorDay, notFeelingWell: Bool) -> WorkoutRecord {
        SessionKit.start(day, notFeelingWell: notFeelingWell, library: library)
    }

    @Test("nothing is flagged while the switch is off")
    func nothingWhenFeelingWell() {
        let workout = Self.start(notFeelingWell: false)
        #expect(SwapCandidates.floorExercises(in: workout, exercises: Self.library, history: []).isEmpty)
    }

    @Test("floor exercises of the workout are flagged in workout order with their non-floor alternatives")
    func flagsFloorExercises() {
        let workout = Self.start(notFeelingWell: true)
        let flagged = SwapCandidates.floorExercises(in: workout, exercises: Self.library, history: [])
        #expect(flagged.map(\.workoutExerciseID) == [workout.exercises[0].id, workout.exercises[2].id])
        #expect(flagged.map(\.exercise.id) == [Self.gluteBridge, SessionKit.reverseCrunch])
        #expect(flagged.map(\.id) == flagged.map(\.workoutExerciseID))
        // Same muscle group only, and never another floor exercise (the plank is left out).
        #expect(flagged[0].alternatives.map(\.exercise.id) == [Self.hipThrust])
        #expect(flagged[1].alternatives.map(\.exercise.id) == [SessionKit.cableCrunch])
        #expect(flagged.flatMap(\.alternatives).allSatisfy { $0.isSameMuscleGroup && !$0.exercise.isFloorExercise })
    }

    @Test("a workout without floor exercises has nothing to flag")
    func noFloorExercises() {
        let workout = SessionKit.start(notFeelingWell: true)
        #expect(SwapCandidates.floorExercises(in: workout, exercises: SessionKit.library, history: []).isEmpty)
    }

    @Test("a floor exercise is flagged even when there is no alternative to offer")
    func flaggedWithoutAlternatives() {
        // The only non-floor abs exercise is already in the workout.
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.cableCrunch, order: 0, sets: 2),
            SessionKit.item(SessionKit.reverseCrunch, order: 1, sets: 2),
        ])
        let workout = SessionKit.start(day, notFeelingWell: true)
        let flagged = SwapCandidates.floorExercises(in: workout, exercises: SessionKit.library, history: [])
        #expect(flagged.count == 1)
        #expect(flagged[0].alternatives.isEmpty)
    }

    @Test("it says whether work was already logged on the floor exercise")
    func hasDoneSets() {
        var workout = Self.start(notFeelingWell: true)
        var flagged = SwapCandidates.floorExercises(in: workout, exercises: Self.library, history: [])
        #expect(flagged.map(\.hasDoneSets) == [false, false])
        workout = WorkoutEditor.markSetDone(workout.exercises[2].sets[0].id, in: workout, now: SessionKit.later).workout
        flagged = SwapCandidates.floorExercises(in: workout, exercises: Self.library, history: [])
        #expect(flagged.map(\.hasDoneSets) == [false, true])
    }

    @Test("the alternatives carry their last result")
    func alternativesCarryLastResult() {
        let history = [
            ProgressionKit.workout(day: -4, planDay: SessionKit.upperB, [
                ProgressionKit.entry(SessionKit.cableCrunch, ProgressionKit.sets(25, [15, 14])),
            ]),
        ]
        let workout = Self.start(notFeelingWell: true)
        let flagged = SwapCandidates.floorExercises(in: workout, exercises: Self.library, history: history)
        #expect(flagged[1].alternatives.first?.lastResult?.topWeightKg == 25)
        #expect(flagged[0].alternatives.first?.lastResult == nil)
    }

    @Test("switching the workout to not feeling well makes its floor exercises show up, and swapping clears them")
    func switchThenSwap() throws {
        let well = Self.start(notFeelingWell: false)
        let unwell = WorkoutEditor.setNotFeelingWell(true, in: well, exercises: Self.library, history: [], now: SessionKit.later)
        var flagged = SwapCandidates.floorExercises(in: unwell, exercises: Self.library, history: [])
        #expect(flagged.count == 2)

        var workout = unwell
        for item in flagged {
            let alternative = try #require(item.alternatives.first)
            let swap = try #require(WorkoutEditor.swapExercise(
                item.workoutExerciseID, with: alternative.exercise, in: workout, history: [], now: SessionKit.evenLater
            ))
            #expect(swap.keptOriginal == false)
            workout = swap.workout
        }
        flagged = SwapCandidates.floorExercises(in: workout, exercises: Self.library, history: [])
        #expect(flagged.isEmpty)
        #expect(SessionKit.exerciseIDs(workout) == [Self.hipThrust, SessionKit.chestPress, SessionKit.cableCrunch])
    }

    @Test("example plan: an added reverse crunch is flagged with the cable crunch as its alternative")
    func seedReverseCrunch() throws {
        let plan = SeedData.examplePlan(updatedAt: Fixed.now)
        let library = SeedData.exerciseLibrary(updatedAt: Fixed.now)
        let lowerA = try #require(plan.days.first { $0.id == SeedData.PlanID.lowerA })
        let reverseCrunch = try #require(library.first { $0.id == SeedData.ExerciseID.reverseCrunch })
        let started = WorkoutBuilder.start(
            planDay: lowerA, exercises: library, history: [], now: SessionKit.now, notFeelingWell: true
        )
        let addition = WorkoutEditor.addExercise(reverseCrunch, to: started, history: [], now: SessionKit.later)

        let flagged = SwapCandidates.floorExercises(in: addition.workout, exercises: library, history: [])
        #expect(flagged.map(\.workoutExerciseID) == [addition.workoutExerciseID])
        // Total Abdominal is already in Lower A, so the cable crunch is what is left.
        #expect(flagged.first?.alternatives.map(\.exercise.name) == ["Cable Crunch"])
    }
}
