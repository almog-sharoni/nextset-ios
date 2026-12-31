import Foundation
import Testing
@testable import LiftCore

/// Shared pieces of the editor tests.
private enum EditorKit {
    /// Ids handed out by edits, so they never collide with the ids of the started workout.
    static func editIDs() -> SessionKit.IDs { SessionKit.IDs(start: 71_000) }
    static func editID(_ index: Int) -> UUID { Fixed.uuid(71_000 + index) }

    /// Chest press and incline press: both earn an increase from ``SessionKit/increaseHistory``.
    static let twoIncreaseDay = SessionKit.planDay([
        SessionKit.item(SessionKit.chestPress, order: 0, sets: 3),
        SessionKit.item(SessionKit.inclinePress, order: 1, sets: 3),
    ])

    /// ``SessionKit/increaseHistory`` plus a leg press session that earns an increase as well
    /// (3 × 15 at 100 kg, RIR 2, in another plan day).
    static let historyWithLegPress: [WorkoutRecord] = SessionKit.increaseHistory + [
        ProgressionKit.workout(day: -6, planDay: SessionKit.upperB, [
            ProgressionKit.entry(SessionKit.legPress, ProgressionKit.sets(100, [15, 15, 15]), repMin: 12, repMax: 15, step: 5),
        ]),
    ]

    /// Chest press (rest 150) and lat pulldown (rest 90) as a superset, then cable crunch alone.
    static let supersetDay = SessionKit.planDay([
        SessionKit.item(SessionKit.chestPress, order: 0, sets: 3, superset: 1),
        SessionKit.item(SessionKit.latPulldown, order: 1, sets: 2, rest: 90, superset: 1),
        SessionKit.item(SessionKit.cableCrunch, order: 2, sets: 2),
    ])

    /// The standard workout: chest press, lat pulldown, cable crunch.
    static func standard(history: [WorkoutRecord] = []) -> WorkoutRecord {
        SessionKit.start(history: history)
    }

    static func add(
        _ exerciseID: UUID,
        to workout: WorkoutRecord,
        history: [WorkoutRecord] = [],
        plannedSets: Int? = nil,
        now: Date = SessionKit.later
    ) -> ExerciseAddition {
        let ids = editIDs()
        return WorkoutEditor.addExercise(
            SessionKit.exercise(exerciseID), to: workout, history: history, now: now,
            plannedSets: plannedSets, idGenerator: ids.next
        )
    }

    static func swap(
        _ workoutExerciseID: UUID,
        with exerciseID: UUID,
        in workout: WorkoutRecord,
        history: [WorkoutRecord] = []
    ) -> ExerciseSwap? {
        let ids = editIDs()
        return WorkoutEditor.swapExercise(
            workoutExerciseID, with: SessionKit.exercise(exerciseID), in: workout, history: history,
            now: SessionKit.later, idGenerator: ids.next
        )
    }

    static func entry(_ id: UUID, in workout: WorkoutRecord) -> WorkoutExerciseRecord? {
        workout.exercises.first { $0.id == id }
    }
}

// MARK: - Adding an exercise

@Suite("Session: adding an exercise that is not in the plan")
struct SessionAddExerciseTests {
    @Test("the exercise goes to the end, is not from the plan and has the exercise's own values")
    func addAppends() throws {
        let workout = EditorKit.standard()
        let addition = EditorKit.add(SessionKit.legPress, to: workout)
        let result = addition.workout

        #expect(addition.workoutExerciseID == EditorKit.editID(0))
        #expect(SessionKit.exerciseIDs(result) == [
            SessionKit.chestPress, SessionKit.latPulldown, SessionKit.cableCrunch, SessionKit.legPress,
        ])
        let added = try #require(EditorKit.entry(addition.workoutExerciseID, in: result))
        #expect(added.order == 3)
        #expect(added.isFromPlan == false)
        #expect(added.plannedSets == 3)
        #expect(added.repMin == 12)
        #expect(added.repMax == 15)
        #expect(added.restSeconds == 180)
        #expect(added.stepKg == 5)
        #expect(added.machine == nil)
        #expect(added.supersetGroup == nil)
        #expect(added.suggestionAccepted == nil)
        #expect(added.suggestion?.kind == .firstTime)
        #expect(added.orderedSets.map(\.id) == [EditorKit.editID(1), EditorKit.editID(2), EditorKit.editID(3)])
        #expect(SessionKit.values(added) == [SetValues(nil, 12), SetValues(nil, 12), SetValues(nil, 12)])
    }

    @Test("the workout and the new records are stamped now; the other exercises are not touched")
    func addStamps() throws {
        let workout = EditorKit.standard()
        let addition = EditorKit.add(SessionKit.legPress, to: workout)
        let added = try #require(EditorKit.entry(addition.workoutExerciseID, in: addition.workout))
        #expect(addition.workout.updatedAt == SessionKit.later)
        #expect(added.updatedAt == SessionKit.later)
        #expect(added.sets.allSatisfy { $0.updatedAt == SessionKit.later })
        #expect(Array(addition.workout.exercises.prefix(3)) == workout.exercises)
        #expect(addition.workout.exercises.prefix(3).allSatisfy { $0.isFromPlan })
    }

    @Test("the remembered machine setting is prefilled")
    func addPrefillsMachine() throws {
        let empty = WorkoutBuilder.startEmpty(name: "Workout", colorHex: "#336699", now: SessionKit.now)
        let addition = EditorKit.add(SessionKit.chestPress, to: empty)
        #expect(addition.workout.exercises[0].machine == "Seat 4")
        #expect(addition.workout.exercises[0].order == 0)
    }

    @Test("a number of sets can be given; it is at least 1", arguments: [(2, 2), (5, 5), (0, 1), (-3, 1)])
    func addWithPlannedSets(asked: Int, expected: Int) throws {
        let addition = EditorKit.add(SessionKit.legPress, to: EditorKit.standard(), plannedSets: asked)
        let added = try #require(EditorKit.entry(addition.workoutExerciseID, in: addition.workout))
        #expect(added.plannedSets == expected)
        #expect(added.sets.count == expected)
    }

    @Test("without a number, the sets planned the last time the exercise was done are taken")
    func addTakesPlannedSetsOfLastTime() throws {
        let last = ProgressionKit.workout(day: -7, planDay: SessionKit.upperB, [
            ProgressionKit.entry(
                SessionKit.legPress, ProgressionKit.sets(100, [15, 14, 13, 12]), planned: 4, repMin: 12, repMax: 15, step: 5
            ),
        ])
        let addition = EditorKit.add(SessionKit.legPress, to: EditorKit.standard(), history: [last])
        let added = try #require(EditorKit.entry(addition.workoutExerciseID, in: addition.workout))
        #expect(added.plannedSets == 4)
        #expect(SessionKit.values(added) == [SetValues(100, 15), SetValues(100, 14), SetValues(100, 13), SetValues(100, 12)])
        #expect(added.suggestion?.kind == .hold)
        #expect(added.suggestion?.comparedSameDay == false)
    }

    @Test("an earned increase is suggested and prefilled for an added exercise")
    func addWithIncrease() throws {
        let addition = EditorKit.add(SessionKit.legPress, to: EditorKit.standard(), history: EditorKit.historyWithLegPress)
        let added = try #require(EditorKit.entry(addition.workoutExerciseID, in: addition.workout))
        #expect(added.suggestion?.kind == .increase)
        #expect(SessionKit.values(added) == [SetValues(105, 12), SetValues(105, 12), SetValues(105, 12)])
    }

    @Test("history is read up to the start of the workout, not up to the moment of adding")
    func addReadsHistoryBeforeTheWorkoutStart() throws {
        var between = SessionKit.chestHistory(day: 0, weight: 60, reps: [12, 12, 12])
        between.startedAt = Fixed.time(300)
        between.endedAt = Fixed.time(400)
        let empty = WorkoutBuilder.startEmpty(name: "Workout", colorHex: "#336699", now: SessionKit.now)
        let addition = EditorKit.add(SessionKit.chestPress, to: empty, history: [between])
        #expect(addition.workout.exercises[0].suggestion?.kind == .firstTime)
        #expect(addition.workout.exercises[0].sets.allSatisfy { $0.weightKg == nil })
    }

    @Test("the workout's switches apply to an added exercise")
    func addFollowsTheSwitches() throws {
        let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])]

        let unwell = WorkoutBuilder.startEmpty(name: "W", colorHex: "#336699", now: SessionKit.now, notFeelingWell: true)
        let unwellEntry = EditorKit.add(SessionKit.chestPress, to: unwell, history: history).workout.exercises[0]
        #expect(unwellEntry.suggestion?.reason == .notFeelingWell)
        #expect(SessionKit.values(unwellEntry) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])

        let lighter = WorkoutBuilder.startEmpty(name: "W", colorHex: "#336699", now: SessionKit.now, isDeload: true)
        let lighterEntry = EditorKit.add(SessionKit.chestPress, to: lighter, history: history).workout.exercises[0]
        #expect(lighterEntry.suggestion?.reason == .deloadWeek)
        #expect(SessionKit.values(lighterEntry) == [SetValues(35, 10), SetValues(35, 10), SetValues(35, 10)])
    }

    @Test("rule 7 counts the added exercise: a third increase is flagged")
    func addAppliesRuleSeven() throws {
        let workout = SessionKit.start(EditorKit.twoIncreaseDay, history: EditorKit.historyWithLegPress)
        let addition = EditorKit.add(SessionKit.legPress, to: workout, history: EditorKit.historyWithLegPress)
        #expect(addition.workout.orderedExercises.map { $0.suggestion?.kind } == [.increase, .increase, .increase])
        #expect(addition.workout.orderedExercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true])
    }

    @Test("an exercise the workout already has becomes a second entry")
    func addDuplicate() {
        let workout = EditorKit.standard()
        let addition = EditorKit.add(SessionKit.chestPress, to: workout)
        #expect(addition.workout.exercises.filter { $0.exerciseID == SessionKit.chestPress }.count == 2)
        #expect(Set(addition.workout.exercises.map(\.id)).count == 4)
    }

    @Test("after a removal the new exercise still goes last")
    func addAfterRemoval() {
        let workout = EditorKit.standard()
        let removed = WorkoutEditor.removeExercise(workout.exercises[1].id, from: workout, now: SessionKit.later)
        let addition = EditorKit.add(SessionKit.legPress, to: removed, now: SessionKit.evenLater)
        #expect(SessionKit.exerciseIDs(addition.workout) == [SessionKit.chestPress, SessionKit.cableCrunch, SessionKit.legPress])
        #expect(addition.workout.orderedExercises.map(\.order) == [0, 2, 3])
    }
}

// MARK: - Swapping

@Suite("Session: swapping an exercise mid-workout")
struct SessionSwapExerciseTests {
    @Test("an exercise without done sets is replaced in its place")
    func swapReplaces() throws {
        let workout = SessionKit.start(EditorKit.supersetDay)
        let old = workout.exercises[1]
        let swap = try #require(EditorKit.swap(old.id, with: SessionKit.assistedPullUp, in: workout))

        #expect(swap.keptOriginal == false)
        #expect(swap.newWorkoutExerciseID == EditorKit.editID(0))
        #expect(SessionKit.exerciseIDs(swap.workout) == [SessionKit.chestPress, SessionKit.assistedPullUp, SessionKit.cableCrunch])
        #expect(EditorKit.entry(old.id, in: swap.workout) == nil)

        let new = try #require(EditorKit.entry(swap.newWorkoutExerciseID, in: swap.workout))
        // Place, planned sets and superset group of the old entry …
        #expect(new.order == 1)
        #expect(new.plannedSets == 2)
        #expect(new.supersetGroup == 1)
        // … everything else is the new exercise's own.
        #expect(new.repMin == 6)
        #expect(new.repMax == 10)
        #expect(new.restSeconds == 120)
        #expect(new.stepKg == 5)
        #expect(new.isFromPlan == false)
        #expect(new.sets.count == 2)
        #expect(new.updatedAt == SessionKit.later)
        #expect(swap.workout.updatedAt == SessionKit.later)
        // The neighbours are not touched.
        #expect(swap.workout.exercises[0] == workout.exercises[0])
        #expect(swap.workout.exercises[2] == workout.exercises[2])
    }

    @Test("values typed into sets that were not marked done do not keep the old exercise")
    func swapReplacesWhenNothingIsDone() throws {
        var workout = EditorKit.standard()
        workout = WorkoutEditor.updateSet(workout.exercises[1].sets[0].id, in: workout, now: SessionKit.later) {
            $0.weightKg = 50
            $0.reps = 10
        }
        let swap = try #require(EditorKit.swap(workout.exercises[1].id, with: SessionKit.assistedPullUp, in: workout))
        #expect(swap.keptOriginal == false)
        #expect(swap.workout.exercises.count == 3)
    }

    @Test("an exercise with done sets keeps them, loses its open sets, and the new one is inserted right after it")
    func swapKeepsLoggedWork() throws {
        var workout = EditorKit.standard()
        workout = WorkoutEditor.markSetDone(workout.exercises[1].sets[0].id, in: workout, now: SessionKit.later).workout
        let old = workout.exercises[1]
        let ids = EditorKit.editIDs()
        let swap = try #require(WorkoutEditor.swapExercise(
            old.id, with: SessionKit.exercise(SessionKit.assistedPullUp), in: workout, history: [],
            now: SessionKit.evenLater, idGenerator: ids.next
        ))

        #expect(swap.keptOriginal == true)
        #expect(SessionKit.exerciseIDs(swap.workout) == [
            SessionKit.chestPress, SessionKit.latPulldown, SessionKit.assistedPullUp, SessionKit.cableCrunch,
        ])
        #expect(swap.workout.orderedExercises.map(\.order) == [0, 1, 2, 3])
        // The old entry keeps its done set as it is. Its sets that were still open go: the lifter
        // moved on to another exercise, and open sets would only be dropped at the finish anyway.
        let kept = try #require(EditorKit.entry(old.id, in: swap.workout))
        #expect(kept.sets == old.sets.filter(\.isDone))
        #expect(kept.sets.count == 1)
        #expect(kept.updatedAt == SessionKit.evenLater)
        var expected = old
        expected.sets = kept.sets
        expected.updatedAt = SessionKit.evenLater
        #expect(kept == expected)
        // The chest press before it is not touched; the cable crunch moved down and is stamped.
        #expect(swap.workout.orderedExercises[0] == workout.exercises[0])
        #expect(swap.workout.orderedExercises[3].updatedAt == SessionKit.evenLater)
        #expect(swap.workout.orderedExercises[3].sets == workout.exercises[2].sets)
        #expect(swap.workout.updatedAt == SessionKit.evenLater)
        #expect(swap.workout.orderedExercises[2].id == swap.newWorkoutExerciseID)
    }

    @Test("an unknown id changes nothing")
    func swapUnknown() {
        let workout = EditorKit.standard()
        #expect(EditorKit.swap(Fixed.uuid(1), with: SessionKit.assistedPullUp, in: workout) == nil)
    }

    @Test("the new exercise is prefilled from its own history")
    func swapPrefills() throws {
        let last = ProgressionKit.workout(day: -5, planDay: SessionKit.upperB, [
            ProgressionKit.entry(SessionKit.dbBench, ProgressionKit.sets(18, [12, 11, 10])),
        ])
        let workout = EditorKit.standard()
        let swap = try #require(EditorKit.swap(workout.exercises[0].id, with: SessionKit.dbBench, in: workout, history: [last]))
        let new = try #require(EditorKit.entry(swap.newWorkoutExerciseID, in: swap.workout))
        #expect(SessionKit.values(new) == [SetValues(18, 12), SetValues(18, 11), SetValues(18, 10)])
        #expect(new.machine == nil)
        #expect(new.suggestion?.weightKg == 18)
    }

    @Test("rule 7 is applied again: swapping out an increase clears the notice on the third one")
    func swapReappliesRuleSeven() throws {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        #expect(workout.exercises[2].suggestion?.exceedsRecommendedIncreases == true)

        let swap = try #require(EditorKit.swap(
            workout.exercises[0].id, with: SessionKit.cableCrunch, in: workout, history: SessionKit.increaseHistory
        ))
        let lat = SessionKit.entry(SessionKit.latPulldown, in: swap.workout)
        #expect(lat.suggestion?.kind == .increase)
        #expect(lat.suggestion?.exceedsRecommendedIncreases == false)
        #expect(lat.updatedAt == SessionKit.later)
        // The incline press in between did not change.
        #expect(swap.workout.exercises[1] == workout.exercises[1])
    }
}

// MARK: - Order

@Suite("Session: reordering exercises")
struct SessionReorderTests {
    @Test("moving the last exercise to the top renumbers and stamps what changed")
    func moveToTop() {
        let workout = EditorKit.standard()
        let moved = WorkoutEditor.moveExercise(workout.exercises[2].id, toIndex: 0, in: workout, now: SessionKit.later)
        #expect(SessionKit.exerciseIDs(moved) == [SessionKit.cableCrunch, SessionKit.chestPress, SessionKit.latPulldown])
        #expect(moved.orderedExercises.map(\.order) == [0, 1, 2])
        #expect(moved.exercises.allSatisfy { $0.updatedAt == SessionKit.later })
        #expect(moved.updatedAt == SessionKit.later)
        // Sets are not part of a move.
        #expect(moved.exercises.map(\.sets) == workout.exercises.map(\.sets))
    }

    @Test("an exercise whose place does not change is not touched")
    func moveTouchesOnlyWhatMoved() {
        let workout = EditorKit.standard()
        let moved = WorkoutEditor.moveExercise(workout.exercises[2].id, toIndex: 1, in: workout, now: SessionKit.later)
        #expect(SessionKit.exerciseIDs(moved) == [SessionKit.chestPress, SessionKit.cableCrunch, SessionKit.latPulldown])
        #expect(SessionKit.entry(SessionKit.chestPress, in: moved) == workout.exercises[0])
        #expect(SessionKit.entry(SessionKit.cableCrunch, in: moved).updatedAt == SessionKit.later)
        #expect(SessionKit.entry(SessionKit.latPulldown, in: moved).updatedAt == SessionKit.later)
    }

    @Test("moving to the same place, or an unknown exercise, returns the workout as given")
    func moveNoOp() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.moveExercise(workout.exercises[1].id, toIndex: 1, in: workout, now: SessionKit.later) == workout)
        #expect(WorkoutEditor.moveExercise(Fixed.uuid(1), toIndex: 0, in: workout, now: SessionKit.later) == workout)
    }

    @Test("an index outside the list is clamped", arguments: [(99, 2), (3, 2), (-5, 0)])
    func moveClamps(index: Int, expectedPlace: Int) {
        let workout = EditorKit.standard()
        let moved = WorkoutEditor.moveExercise(workout.exercises[1].id, toIndex: index, in: workout, now: SessionKit.later)
        #expect(moved.orderedExercises[expectedPlace].exerciseID == SessionKit.latPulldown)
    }

    @Test(
        "drag-and-drop offsets move exercises like a list does",
        arguments: [
            ([0], 3, [1, 2, 0]),
            ([0], 2, [1, 0, 2]),
            ([2], 0, [2, 0, 1]),
            ([0, 2], 2, [1, 0, 2]),
            ([0, 1], 3, [2, 0, 1]),
            ([1, 2], 0, [1, 2, 0]),
            ([2], 99, [0, 1, 2]),
        ] as [([Int], Int, [Int])]
    )
    func moveOffsets(offsets: [Int], destination: Int, expected: [Int]) {
        let workout = EditorKit.standard()
        let original = workout.exercises.map(\.id)
        let moved = WorkoutEditor.moveExercises(
            fromOffsets: IndexSet(offsets), toOffset: destination, in: workout, now: SessionKit.later
        )
        #expect(moved.orderedExercises.map(\.id) == expected.map { original[$0] })
        #expect(moved.orderedExercises.map(\.order) == [0, 1, 2])
    }

    @Test("offsets that leave the order as it is, or lie outside the list, return the workout as given")
    func moveOffsetsNoOp() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.moveExercises(fromOffsets: [0], toOffset: 0, in: workout, now: SessionKit.later) == workout)
        #expect(WorkoutEditor.moveExercises(fromOffsets: [0], toOffset: 1, in: workout, now: SessionKit.later) == workout)
        #expect(WorkoutEditor.moveExercises(fromOffsets: [7], toOffset: 0, in: workout, now: SessionKit.later) == workout)
        #expect(WorkoutEditor.moveExercises(fromOffsets: [], toOffset: 0, in: workout, now: SessionKit.later) == workout)
    }

    @Test("a full list of ids sets the order")
    func reorderFullList() {
        let workout = EditorKit.standard()
        let ids = workout.exercises.map(\.id)
        let result = WorkoutEditor.reorderExercises(in: workout, order: [ids[2], ids[0], ids[1]], now: SessionKit.later)
        #expect(result.orderedExercises.map(\.id) == [ids[2], ids[0], ids[1]])
        #expect(result.orderedExercises.map(\.order) == [0, 1, 2])
        #expect(result.updatedAt == SessionKit.later)
    }

    @Test("exercises that are not listed follow in their present order; unknown ids and repeats are ignored")
    func reorderPartialList() {
        let workout = EditorKit.standard()
        let ids = workout.exercises.map(\.id)
        let result = WorkoutEditor.reorderExercises(
            in: workout, order: [ids[2], Fixed.uuid(1), ids[2]], now: SessionKit.later
        )
        #expect(result.orderedExercises.map(\.id) == [ids[2], ids[0], ids[1]])
    }

    @Test("the order the workout already has returns the workout as given")
    func reorderNoOp() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.reorderExercises(in: workout, order: workout.exercises.map(\.id), now: SessionKit.later) == workout)
        #expect(WorkoutEditor.reorderExercises(in: workout, order: [], now: SessionKit.later) == workout)
    }

    @Test("a move closes the gap a removal left")
    func moveRenumbersGaps() {
        let workout = EditorKit.standard()
        let removed = WorkoutEditor.removeExercise(workout.exercises[1].id, from: workout, now: SessionKit.later)
        #expect(removed.orderedExercises.map(\.order) == [0, 2])
        let moved = WorkoutEditor.moveExercise(workout.exercises[2].id, toIndex: 0, in: removed, now: SessionKit.evenLater)
        #expect(SessionKit.exerciseIDs(moved) == [SessionKit.cableCrunch, SessionKit.chestPress])
        #expect(moved.orderedExercises.map(\.order) == [0, 1])
    }

    @Test("rule 7 follows the new order: the notice moves to the increase that is now third")
    func reorderReappliesRuleSeven() {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        let moved = WorkoutEditor.moveExercise(workout.exercises[2].id, toIndex: 0, in: workout, now: SessionKit.later)
        #expect(SessionKit.exerciseIDs(moved) == [SessionKit.latPulldown, SessionKit.chestPress, SessionKit.inclinePress])
        #expect(moved.orderedExercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true])
    }
}

// MARK: - Removing

@Suite("Session: removing and restoring an exercise")
struct SessionRemoveExerciseTests {
    @Test("the exercise goes with its sets; the others keep their order and are not touched")
    func remove() {
        let workout = EditorKit.standard()
        let result = WorkoutEditor.removeExercise(workout.exercises[1].id, from: workout, now: SessionKit.later)
        #expect(result.exercises == [workout.exercises[0], workout.exercises[2]])
        #expect(result.exercises.map(\.order) == [0, 2])
        #expect(result.updatedAt == SessionKit.later)
    }

    @Test("an unknown id returns the workout as given")
    func removeUnknown() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.removeExercise(Fixed.uuid(1), from: workout, now: SessionKit.later) == workout)
    }

    @Test("removing the last exercise leaves an empty workout")
    func removeAll() {
        let workout = SessionKit.start(SessionKit.chestDay)
        let result = WorkoutEditor.removeExercise(workout.exercises[0].id, from: workout, now: SessionKit.later)
        #expect(result.exercises.isEmpty)
        #expect(result.isOpen)
    }

    @Test("a removed exercise can be put back in its old place with everything it had")
    func restore() {
        var workout = EditorKit.standard()
        workout = WorkoutEditor.markSetDone(workout.exercises[1].sets[0].id, in: workout, now: SessionKit.later).workout
        let removedEntry = workout.exercises[1]
        let removed = WorkoutEditor.removeExercise(removedEntry.id, from: workout, now: SessionKit.later)
        let restored = WorkoutEditor.restoreExercise(removedEntry, to: removed, now: SessionKit.evenLater)

        #expect(SessionKit.exerciseIDs(restored) == [SessionKit.chestPress, SessionKit.latPulldown, SessionKit.cableCrunch])
        let back = SessionKit.entry(SessionKit.latPulldown, in: restored)
        #expect(back.id == removedEntry.id)
        #expect(back.order == 1)
        #expect(back.sets == removedEntry.sets)
        #expect(back.doneSets.count == 1)
        #expect(back.updatedAt == SessionKit.evenLater)
        #expect(restored.updatedAt == SessionKit.evenLater)
    }

    @Test("restoring an exercise the workout still has returns the workout as given")
    func restoreExisting() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.restoreExercise(workout.exercises[0], to: workout, now: SessionKit.later) == workout)
    }

    @Test("rule 7 is applied again: removing an increase clears the notice on the third one")
    func removeReappliesRuleSeven() {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        let result = WorkoutEditor.removeExercise(workout.exercises[0].id, from: workout, now: SessionKit.later)
        let lat = SessionKit.entry(SessionKit.latPulldown, in: result)
        #expect(lat.suggestion?.exceedsRecommendedIncreases == false)
        #expect(lat.updatedAt == SessionKit.later)
        #expect(SessionKit.entry(SessionKit.inclinePress, in: result) == workout.exercises[1])

        // Putting it back brings the notice back.
        let restored = WorkoutEditor.restoreExercise(workout.exercises[0], to: result, now: SessionKit.evenLater)
        #expect(SessionKit.entry(SessionKit.latPulldown, in: restored).suggestion?.exceedsRecommendedIncreases == true)
    }
}

// MARK: - Sets

@Suite("Session: adding, removing and editing sets")
struct SessionSetTests {
    static let history = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])]

    /// Chest press only, prefilled 40 × 12 / 11 / 10.
    static func chestWorkout() -> WorkoutRecord {
        SessionKit.start(SessionKit.chestDay, history: history)
    }

    @Test("a new set copies weight, reps and type of the last set and is not done")
    func addSetCopiesTheLastSet() {
        let workout = Self.chestWorkout()
        let result = WorkoutEditor.addSet(
            toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later, idGenerator: { Fixed.uuid(71_000) }
        )
        let sets = result.exercises[0].orderedSets
        #expect(sets.count == 4)
        let added = sets[3]
        #expect(added.id == Fixed.uuid(71_000))
        #expect(added.order == 3)
        #expect(added.type == .working)
        #expect(added.weightKg == 40)
        #expect(added.reps == 10)
        #expect(added.rir == nil)
        #expect(added.isDone == false)
        #expect(added.updatedAt == SessionKit.later)
    }

    @Test("adding a set stamps the exercise, not the workout or the other sets")
    func addSetStamps() {
        let workout = Self.chestWorkout()
        let result = WorkoutEditor.addSet(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        #expect(result.exercises[0].updatedAt == SessionKit.later)
        #expect(result.updatedAt == workout.updatedAt)
        #expect(Array(result.exercises[0].orderedSets.prefix(3)) == workout.exercises[0].orderedSets)
    }

    @Test("RIR and the done mark of the last set are not copied")
    func addSetDoesNotCopyRIROrDoneMark() {
        var workout = Self.chestWorkout()
        let last = workout.exercises[0].orderedSets[2]
        workout = WorkoutEditor.updateSet(last.id, in: workout, now: SessionKit.later) { $0.rir = 1.5 }
        workout = WorkoutEditor.markSetDone(last.id, in: workout, now: SessionKit.later).workout
        let result = WorkoutEditor.addSet(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.evenLater)
        let added = result.exercises[0].orderedSets[3]
        #expect(added.weightKg == 40)
        #expect(added.reps == 10)
        #expect(added.rir == nil)
        #expect(added.completedAt == nil)
    }

    @Test("the last set is the last in set order, wherever it sits in the array")
    func addSetUsesSetOrder() {
        var workout = Self.chestWorkout()
        workout.exercises[0].sets.reverse()
        let result = WorkoutEditor.addSet(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        #expect(result.exercises[0].orderedSets.last?.reps == 10)
        #expect(result.exercises[0].orderedSets.last?.order == 3)
    }

    @Test("a type can be given; the next set then copies it")
    func addSetWithType() {
        let workout = Self.chestWorkout()
        let entryID = workout.exercises[0].id
        let withDrop = WorkoutEditor.addSet(toExercise: entryID, in: workout, now: SessionKit.later, type: .drop)
        #expect(withDrop.exercises[0].orderedSets.map(\.type) == [.working, .working, .working, .drop])
        #expect(withDrop.exercises[0].orderedSets[3].weightKg == 40)
        let another = WorkoutEditor.addSet(toExercise: entryID, in: withDrop, now: SessionKit.evenLater)
        #expect(another.exercises[0].orderedSets.map(\.type) == [.working, .working, .working, .drop, .drop])
    }

    @Test("an exercise without sets gets a blank working set")
    func addSetToEmptyExercise() {
        var workout = Self.chestWorkout()
        workout.exercises[0].sets = []
        let result = WorkoutEditor.addSet(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        #expect(result.exercises[0].sets.count == 1)
        #expect(result.exercises[0].sets[0].order == 0)
        #expect(result.exercises[0].sets[0].type == .working)
        #expect(result.exercises[0].sets[0].weightKg == nil)
        #expect(result.exercises[0].sets[0].reps == nil)
    }

    @Test("an unknown exercise returns the workout as given")
    func addSetUnknown() {
        let workout = Self.chestWorkout()
        #expect(WorkoutEditor.addSet(toExercise: Fixed.uuid(1), in: workout, now: SessionKit.later) == workout)
    }

    @Test("removing a set leaves the order of the others and stamps the exercise")
    func removeSet() {
        let workout = Self.chestWorkout()
        let sets = workout.exercises[0].orderedSets
        let result = WorkoutEditor.removeSet(sets[1].id, in: workout, now: SessionKit.later)
        #expect(result.exercises[0].orderedSets == [sets[0], sets[2]])
        #expect(result.exercises[0].orderedSets.map(\.order) == [0, 2])
        #expect(result.exercises[0].updatedAt == SessionKit.later)
        #expect(result.updatedAt == workout.updatedAt)
    }

    @Test("a set added after a removal still goes last")
    func addSetAfterRemoval() {
        let workout = Self.chestWorkout()
        let removed = WorkoutEditor.removeSet(workout.exercises[0].orderedSets[1].id, in: workout, now: SessionKit.later)
        let result = WorkoutEditor.addSet(toExercise: workout.exercises[0].id, in: removed, now: SessionKit.evenLater)
        #expect(result.exercises[0].orderedSets.map(\.order) == [0, 2, 3])
    }

    @Test("removing an unknown set returns the workout as given")
    func removeSetUnknown() {
        let workout = Self.chestWorkout()
        #expect(WorkoutEditor.removeSet(Fixed.uuid(1), in: workout, now: SessionKit.later) == workout)
    }

    @Test("a removed set can be put back in its old place with its values and done mark")
    func restoreSet() {
        var workout = Self.chestWorkout()
        let entryID = workout.exercises[0].id
        let middle = workout.exercises[0].orderedSets[1]
        workout = WorkoutEditor.markSetDone(middle.id, in: workout, now: SessionKit.later).workout
        let doneSet = workout.exercises[0].orderedSets[1]
        let removed = WorkoutEditor.removeSet(doneSet.id, in: workout, now: SessionKit.later)
        let restored = WorkoutEditor.restoreSet(doneSet, toExercise: entryID, in: removed, now: SessionKit.evenLater)

        let back = restored.exercises[0].orderedSets[1]
        #expect(back.id == doneSet.id)
        #expect(back.order == 1)
        #expect(back.weightKg == 40)
        #expect(back.reps == 11)
        #expect(back.completedAt == SessionKit.later)
        #expect(back.updatedAt == SessionKit.evenLater)
        #expect(restored.exercises[0].updatedAt == SessionKit.evenLater)
        #expect(restored.exercises[0].sets.count == 3)
    }

    @Test("restoring a set that is still there, or to an unknown exercise, returns the workout as given")
    func restoreSetNoOp() {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        #expect(WorkoutEditor.restoreSet(set, toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later) == workout)
        let removed = WorkoutEditor.removeSet(set.id, in: workout, now: SessionKit.later)
        #expect(WorkoutEditor.restoreSet(set, toExercise: Fixed.uuid(1), in: removed, now: SessionKit.later) == removed)
    }

    @Test("editing a set stamps the set only")
    func updateSet() {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].orderedSets[0]
        let result = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
            $0.weightKg = 42.5
            $0.reps = 9
            $0.rir = 1.5
            $0.type = .failure
        }
        let edited = result.exercises[0].orderedSets[0]
        #expect(edited.weightKg == 42.5)
        #expect(edited.reps == 9)
        #expect(edited.rir == 1.5)
        #expect(edited.type == .failure)
        #expect(edited.updatedAt == SessionKit.later)
        #expect(result.exercises[0].updatedAt == workout.exercises[0].updatedAt)
        #expect(result.updatedAt == workout.updatedAt)
        #expect(Array(result.exercises[0].orderedSets.dropFirst()) == Array(workout.exercises[0].orderedSets.dropFirst()))
    }

    @Test(
        "RIR is brought onto the allowed grid",
        arguments: [(1.2, 1.0), (1.25, 1.5), (7, 4), (-1, 0), (2.5, 2.5)] as [(Double, Double)]
    )
    func updateSetNormalizesRIR(raw: Double, expected: Double) {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        let result = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) { $0.rir = raw }
        #expect(result.exercises[0].sets[0].rir == expected)
    }

    @Test("a weight that cannot be right is stored as blank", arguments: [-5, Double.nan, Double.infinity])
    func updateSetCleansWeight(raw: Double) {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        let result = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) { $0.weightKg = raw }
        #expect(result.exercises[0].sets[0].weightKg == nil)
        #expect(result.exercises[0].sets[0].updatedAt == SessionKit.later)
    }

    @Test("negative reps are stored as blank; zero weight and zero reps are kept")
    func updateSetCleansReps() {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        let negative = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) { $0.reps = -1 }
        #expect(negative.exercises[0].sets[0].reps == nil)
        let zero = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
            $0.reps = 0
            $0.weightKg = 0
        }
        #expect(zero.exercises[0].sets[0].reps == 0)
        #expect(zero.exercises[0].sets[0].weightKg == 0)
    }

    @Test("a set can be cleared back to blank")
    func updateSetClears() {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        let result = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
            $0.weightKg = nil
            $0.reps = nil
        }
        #expect(result.exercises[0].sets[0].weightKg == nil)
        #expect(result.exercises[0].sets[0].reps == nil)
    }

    @Test("id, order and updatedAt cannot be changed by the edit")
    func updateSetProtectsIdentity() {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        let result = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
            $0.id = Fixed.uuid(1)
            $0.order = 9
            $0.updatedAt = Fixed.time(-999)
        }
        #expect(result == workout)
    }

    @Test("an edit that changes nothing, or an unknown set, returns the workout as given")
    func updateSetNoOp() {
        let workout = Self.chestWorkout()
        let set = workout.exercises[0].sets[0]
        #expect(WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) { $0.weightKg = 40 } == workout)
        #expect(WorkoutEditor.updateSet(Fixed.uuid(1), in: workout, now: SessionKit.later) { $0.weightKg = 1 } == workout)
    }
}

// MARK: - Exercise fields

@Suite("Session: editing an exercise of a workout")
struct SessionUpdateExerciseTests {
    @Test("notes, machine and targets change and stamp the exercise only")
    func update() {
        let workout = EditorKit.standard()
        let entry = workout.exercises[0]
        let result = WorkoutEditor.updateExercise(entry.id, in: workout, now: SessionKit.later) {
            $0.notes = "Elbows in"
            $0.machine = "Seat 5"
            $0.plannedSets = 4
            $0.restSeconds = 180
            $0.supersetGroup = 2
        }
        let edited = result.exercises[0]
        #expect(edited.notes == "Elbows in")
        #expect(edited.machine == "Seat 5")
        #expect(edited.plannedSets == 4)
        #expect(edited.restSeconds == 180)
        #expect(edited.supersetGroup == 2)
        #expect(edited.updatedAt == SessionKit.later)
        #expect(edited.sets == entry.sets)
        #expect(result.updatedAt == workout.updatedAt)
        #expect(Array(result.exercises.dropFirst()) == Array(workout.exercises.dropFirst()))
    }

    @Test("a blank machine text is stored as none")
    func blankMachine() {
        let workout = EditorKit.standard()
        let result = WorkoutEditor.updateExercise(workout.exercises[0].id, in: workout, now: SessionKit.later) {
            $0.machine = "  "
        }
        #expect(result.exercises[0].machine == nil)
        #expect(result.exercises[0].updatedAt == SessionKit.later)
    }

    @Test("identity, order and sets cannot be changed by the edit")
    func protectedFields() {
        let workout = EditorKit.standard()
        let result = WorkoutEditor.updateExercise(workout.exercises[0].id, in: workout, now: SessionKit.later) {
            $0.id = Fixed.uuid(1)
            $0.exerciseID = Fixed.uuid(2)
            $0.order = 9
            $0.sets = []
            $0.updatedAt = Fixed.time(-999)
        }
        #expect(result == workout)
    }

    @Test("an edit that changes nothing, or an unknown exercise, returns the workout as given")
    func noOp() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.updateExercise(workout.exercises[0].id, in: workout, now: SessionKit.later) { $0.notes = "" } == workout)
        #expect(WorkoutEditor.updateExercise(Fixed.uuid(1), in: workout, now: SessionKit.later) { $0.notes = "x" } == workout)
    }
}

// MARK: - Done marks and the rest timer

@Suite("Session: marking sets done and the rest timer")
struct SessionMarkDoneTests {
    @Test("a set is marked done at now and its own rest time starts")
    func markDone() {
        let workout = EditorKit.standard()
        let set = workout.exercises[0].orderedSets[0]
        let completion = WorkoutEditor.markSetDone(set.id, in: workout, now: SessionKit.later)
        let done = completion.workout.exercises[0].orderedSets[0]
        #expect(done.completedAt == SessionKit.later)
        #expect(done.updatedAt == SessionKit.later)
        #expect(completion.restDecision == .start(seconds: 150))
        // Only the set changed.
        #expect(completion.workout.exercises[0].updatedAt == workout.exercises[0].updatedAt)
        #expect(completion.workout.updatedAt == workout.updatedAt)
        #expect(completion.workout.doneSetCount == 1)
    }

    @Test("the rest time is the one captured in the workout (the plan item's override)")
    func markDoneUsesCapturedRest() {
        let workout = EditorKit.standard()
        let completion = WorkoutEditor.markSetDone(workout.exercises[1].sets[0].id, in: workout, now: SessionKit.later)
        #expect(completion.restDecision == .start(seconds: 90))
    }

    @Test("a set without a weight can be marked done; the weight stays blank")
    func markBlankSetDone() {
        let workout = EditorKit.standard()
        let completion = WorkoutEditor.markSetDone(workout.exercises[0].sets[0].id, in: workout, now: SessionKit.later)
        #expect(completion.workout.exercises[0].sets[0].isDone)
        #expect(completion.workout.exercises[0].sets[0].weightKg == nil)
        #expect(completion.workout.exercises[0].sets[0].reps == 10)
    }

    @Test("a set that is already done is left alone and starts no timer")
    func markDoneTwice() {
        let workout = EditorKit.standard()
        let setID = workout.exercises[0].sets[0].id
        let first = WorkoutEditor.markSetDone(setID, in: workout, now: SessionKit.later)
        let second = WorkoutEditor.markSetDone(setID, in: first.workout, now: SessionKit.evenLater)
        #expect(second.workout == first.workout)
        #expect(second.restDecision == .noRest)
    }

    @Test("an unknown set changes nothing and starts no timer")
    func markDoneUnknown() {
        let workout = EditorKit.standard()
        let completion = WorkoutEditor.markSetDone(Fixed.uuid(1), in: workout, now: SessionKit.later)
        #expect(completion.workout == workout)
        #expect(completion.restDecision == .noRest)
    }

    @Test("an exercise with no rest time starts no timer")
    func noRestTime() {
        var workout = EditorKit.standard()
        workout = WorkoutEditor.updateExercise(workout.exercises[0].id, in: workout, now: SessionKit.later) { $0.restSeconds = 0 }
        let completion = WorkoutEditor.markSetDone(workout.exercises[0].sets[0].id, in: workout, now: SessionKit.later)
        #expect(completion.workout.exercises[0].sets[0].isDone)
        #expect(completion.restDecision == .noRest)
    }

    @Test("taking the done mark off keeps the values")
    func markUndone() {
        var workout = SessionKit.start(SessionKit.chestDay, history: SessionSetTests.history)
        let setID = workout.exercises[0].orderedSets[0].id
        workout = WorkoutEditor.updateSet(setID, in: workout, now: SessionKit.later) { $0.rir = 2 }
        workout = WorkoutEditor.markSetDone(setID, in: workout, now: SessionKit.later).workout
        let result = WorkoutEditor.markSetUndone(setID, in: workout, now: SessionKit.evenLater)
        let set = result.exercises[0].orderedSets[0]
        #expect(set.completedAt == nil)
        #expect(set.weightKg == 40)
        #expect(set.reps == 12)
        #expect(set.rir == 2)
        #expect(set.updatedAt == SessionKit.evenLater)
        #expect(result.doneSetCount == 0)
    }

    @Test("taking the mark off a set that is not done, or an unknown set, returns the workout as given")
    func markUndoneNoOp() {
        let workout = EditorKit.standard()
        #expect(WorkoutEditor.markSetUndone(workout.exercises[0].sets[0].id, in: workout, now: SessionKit.later) == workout)
        #expect(WorkoutEditor.markSetUndone(Fixed.uuid(1), in: workout, now: SessionKit.later) == workout)
    }

    @Test("done again after undone: the time is the new one")
    func markDoneAgain() {
        let workout = EditorKit.standard()
        let setID = workout.exercises[0].sets[0].id
        let done = WorkoutEditor.markSetDone(setID, in: workout, now: SessionKit.later).workout
        let undone = WorkoutEditor.markSetUndone(setID, in: done, now: SessionKit.later)
        let again = WorkoutEditor.markSetDone(setID, in: undone, now: SessionKit.evenLater)
        #expect(again.workout.exercises[0].sets[0].completedAt == SessionKit.evenLater)
        #expect(again.restDecision == .start(seconds: 150))
    }
}

@Suite("Session: superset rest decisions")
struct SessionSupersetTests {
    @Test("after the first exercise of a superset there is no rest: go on with the next one")
    func firstMemberContinues() {
        let workout = SessionKit.start(EditorKit.supersetDay)
        let completion = WorkoutEditor.markSetDone(workout.exercises[0].orderedSets[0].id, in: workout, now: SessionKit.later)
        #expect(completion.restDecision == .continueSuperset(nextWorkoutExerciseID: workout.exercises[1].id))
    }

    @Test("after the last exercise of the round the longest rest time of the group starts")
    func lastMemberStartsLongestRest() {
        var workout = SessionKit.start(EditorKit.supersetDay)
        workout = WorkoutEditor.markSetDone(workout.exercises[0].orderedSets[0].id, in: workout, now: SessionKit.later).workout
        let completion = WorkoutEditor.markSetDone(workout.exercises[1].orderedSets[0].id, in: workout, now: SessionKit.evenLater)
        // Lat pulldown rests 90 s on its own; the chest press's 150 s is the longest of the group.
        #expect(completion.restDecision == .start(seconds: 150))
    }

    @Test("a round the partner has no set for ends with the exercise that has one")
    func unevenRounds() {
        let workout = SessionKit.start(EditorKit.supersetDay)
        // The chest press has three sets, the lat pulldown two: round three is the chest press alone.
        let completion = WorkoutEditor.markSetDone(workout.exercises[0].orderedSets[2].id, in: workout, now: SessionKit.later)
        #expect(completion.restDecision == .start(seconds: 150))
    }

    @Test("the second round works like the first")
    func secondRound() {
        let workout = SessionKit.start(EditorKit.supersetDay)
        let completion = WorkoutEditor.markSetDone(workout.exercises[0].orderedSets[1].id, in: workout, now: SessionKit.later)
        #expect(completion.restDecision == .continueSuperset(nextWorkoutExerciseID: workout.exercises[1].id))
    }

    @Test("an exercise outside the superset rests on its own")
    func exerciseOutsideTheSuperset() {
        let workout = SessionKit.start(EditorKit.supersetDay)
        let completion = WorkoutEditor.markSetDone(workout.exercises[2].orderedSets[0].id, in: workout, now: SessionKit.later)
        #expect(completion.restDecision == .start(seconds: 90))
    }

    @Test("a warm-up set in a superset follows the plain rule")
    func warmupInSuperset() {
        var workout = SessionKit.start(EditorKit.supersetDay)
        workout = WorkoutEditor.addSet(
            toExercise: workout.exercises[1].id, in: workout, now: SessionKit.later, type: .warmup,
            idGenerator: { Fixed.uuid(71_000) }
        )
        let completion = WorkoutEditor.markSetDone(Fixed.uuid(71_000), in: workout, now: SessionKit.evenLater)
        // Its own 90 s, not the group's 150 s, and no "go on with the next exercise".
        #expect(completion.restDecision == .start(seconds: 90))
    }

    @Test("an added set extends the superset by a round")
    func addedSetExtendsTheRounds() {
        var workout = SessionKit.start(EditorKit.supersetDay)
        workout = WorkoutEditor.addSet(
            toExercise: workout.exercises[1].id, in: workout, now: SessionKit.later, idGenerator: { Fixed.uuid(71_000) }
        )
        // Now both have three sets: the chest press's third set is no longer the end of the round.
        let completion = WorkoutEditor.markSetDone(workout.exercises[0].orderedSets[2].id, in: workout, now: SessionKit.evenLater)
        #expect(completion.restDecision == .continueSuperset(nextWorkoutExerciseID: workout.exercises[1].id))
    }

    @Test("an exercise swapped into a superset takes the place in the group")
    func swappedExerciseJoinsTheSuperset() throws {
        let workout = SessionKit.start(EditorKit.supersetDay)
        let swap = try #require(EditorKit.swap(workout.exercises[1].id, with: SessionKit.assistedPullUp, in: workout))
        let completion = WorkoutEditor.markSetDone(
            swap.workout.exercises[0].orderedSets[0].id, in: swap.workout, now: SessionKit.evenLater
        )
        #expect(completion.restDecision == .continueSuperset(nextWorkoutExerciseID: swap.newWorkoutExerciseID))
    }
}

// MARK: - Suggestions

@Suite("Session: taking a suggestion or its alternative")
struct SessionSuggestionTests {
    static let increaseHistory = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])]
    static let holdHistory = [SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])]
    /// 40 kg went well, the step to 42.5 kg was too hard (RIR 1): rule 6 offers 40 kg again.
    static let tooHardHistory = [
        SessionKit.chestHistory(day: -14, weight: 40, reps: [12, 12, 12], id: Fixed.uuid(8401)),
        SessionKit.chestHistory(day: -7, weight: 42.5, reps: [10, 10, 10], rir: 1, id: Fixed.uuid(8402)),
    ]

    @Test("taking an increase that is already prefilled only records the decision")
    func applyPrefilledIncrease() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let result = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        #expect(result.exercises[0].suggestionAccepted == true)
        #expect(result.exercises[0].updatedAt == SessionKit.later)
        #expect(result.exercises[0].sets == workout.exercises[0].sets)
        #expect(result.updatedAt == workout.updatedAt)
    }

    @Test("taking an increase writes weight and bottom of the range into the sets that are not done")
    func applyIncrease() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let sets = workout.exercises[0].orderedSets
        // The lifter first went back to last time's numbers and did one set.
        for set in sets {
            workout = WorkoutEditor.updateSet(set.id, in: workout, now: SessionKit.later) {
                $0.weightKg = 40
                $0.reps = 12
            }
        }
        workout = WorkoutEditor.markSetDone(sets[0].id, in: workout, now: SessionKit.later).workout

        let result = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.evenLater)
        #expect(SessionKit.values(result.exercises[0]) == [SetValues(40, 12), SetValues(42.5, 10), SetValues(42.5, 10)])
        #expect(result.exercises[0].orderedSets[0] == workout.exercises[0].orderedSets[0])
        #expect(result.exercises[0].orderedSets[1].updatedAt == SessionKit.evenLater)
        #expect(result.exercises[0].suggestionAccepted == true)
    }

    @Test("taking a keep-the-weight suggestion sets the weight and leaves the reps")
    func applyHold() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.holdHistory)
        let second = workout.exercises[0].orderedSets[1]
        workout = WorkoutEditor.updateSet(second.id, in: workout, now: SessionKit.later) {
            $0.weightKg = 37.5
            $0.reps = 9
        }
        let result = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.evenLater)
        #expect(SessionKit.values(result.exercises[0]) == [SetValues(40, 12), SetValues(40, 9), SetValues(40, 10)])
        #expect(result.exercises[0].suggestionAccepted == true)
    }

    @Test("taking the lighter weight of a lighter week sets weight and bottom of the range")
    func applyDeload() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.holdHistory, isDeload: true)
        let first = workout.exercises[0].orderedSets[0]
        workout = WorkoutEditor.updateSet(first.id, in: workout, now: SessionKit.later) {
            $0.weightKg = 40
            $0.reps = 12
        }
        let result = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.evenLater)
        #expect(SessionKit.values(result.exercises[0]) == [SetValues(35, 10), SetValues(35, 10), SetValues(35, 10)])
    }

    @Test("a first-time suggestion has no weight: only the decision is recorded")
    func applyFirstTime() {
        let workout = SessionKit.start(SessionKit.chestDay)
        let result = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        #expect(result.exercises[0].suggestionAccepted == true)
        #expect(result.exercises[0].sets == workout.exercises[0].sets)
    }

    @Test("warm-up, drop and failure sets are never changed")
    func applyLeavesOtherSetTypes() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let entryID = workout.exercises[0].id
        let sets = workout.exercises[0].orderedSets
        workout = WorkoutEditor.updateSet(sets[0].id, in: workout, now: SessionKit.later) {
            $0.type = .warmup
            $0.weightKg = 20
        }
        workout = WorkoutEditor.updateSet(sets[2].id, in: workout, now: SessionKit.later) {
            $0.type = .drop
            $0.weightKg = 30
        }
        let result = WorkoutEditor.applySuggestion(toExercise: entryID, in: workout, now: SessionKit.evenLater)
        #expect(result.exercises[0].orderedSets.map(\.weightKg) == [20, 42.5, 30])
    }

    @Test("taking a suggestion twice changes nothing the second time")
    func applyTwice() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let once = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        let twice = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: once, now: SessionKit.evenLater)
        #expect(twice == once)
    }

    @Test("no suggestion, or an unknown exercise, returns the workout as given")
    func applyNoOp() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        #expect(WorkoutEditor.applySuggestion(toExercise: Fixed.uuid(1), in: workout, now: SessionKit.later) == workout)
        workout.exercises[0].suggestion = nil
        #expect(WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later) == workout)
    }

    @Test("after an increase that was too hard, the previous weight is offered and can be taken")
    func acceptAlternative() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.tooHardHistory)
        let entry = workout.exercises[0]
        #expect(entry.suggestion?.reason == .increaseTooHard(lowestRIR: 1))
        #expect(entry.suggestion?.weightKg == 42.5)
        #expect(entry.suggestion?.alternativeWeightKg == 40)
        #expect(SessionKit.values(entry) == [SetValues(42.5, 10), SetValues(42.5, 10), SetValues(42.5, 10)])

        let result = WorkoutEditor.acceptAlternative(forExercise: entry.id, in: workout, now: SessionKit.later)
        #expect(SessionKit.values(result.exercises[0]) == [SetValues(40, 10), SetValues(40, 10), SetValues(40, 10)])
        #expect(result.exercises[0].suggestionAccepted == false)
        #expect(result.exercises[0].updatedAt == SessionKit.later)
        #expect(result.exercises[0].sets.allSatisfy { $0.updatedAt == SessionKit.later })
        #expect(result.exercises[0].suggestion == entry.suggestion)
    }

    @Test("the alternative leaves done sets alone")
    func acceptAlternativeLeavesDoneSets() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.tooHardHistory)
        workout = WorkoutEditor.markSetDone(workout.exercises[0].orderedSets[0].id, in: workout, now: SessionKit.later).workout
        let result = WorkoutEditor.acceptAlternative(forExercise: workout.exercises[0].id, in: workout, now: SessionKit.evenLater)
        #expect(result.exercises[0].orderedSets.map(\.weightKg) == [42.5, 40, 40])
    }

    @Test("the suggestion itself can still be taken after the alternative")
    func applyAfterAlternative() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.tooHardHistory)
        let entryID = workout.exercises[0].id
        let alternative = WorkoutEditor.acceptAlternative(forExercise: entryID, in: workout, now: SessionKit.later)
        let result = WorkoutEditor.applySuggestion(toExercise: entryID, in: alternative, now: SessionKit.evenLater)
        #expect(result.exercises[0].orderedSets.map(\.weightKg) == [42.5, 42.5, 42.5])
        #expect(result.exercises[0].suggestionAccepted == true)
    }

    @Test("a suggestion without an alternative, or an unknown exercise, returns the workout as given")
    func acceptAlternativeNoOp() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        #expect(WorkoutEditor.acceptAlternative(forExercise: workout.exercises[0].id, in: workout, now: SessionKit.later) == workout)
        #expect(WorkoutEditor.acceptAlternative(forExercise: Fixed.uuid(1), in: workout, now: SessionKit.later) == workout)
    }
}

// MARK: - Not feeling well and lighter week

@Suite("Session: switching not feeling well and the lighter week")
struct SessionConditionTests {
    static let increaseHistory = SessionSuggestionTests.increaseHistory
    static let holdHistory = SessionSuggestionTests.holdHistory

    static func unwell(_ isOn: Bool, _ workout: WorkoutRecord, history: [WorkoutRecord], now: Date = SessionKit.later) -> WorkoutRecord {
        WorkoutEditor.setNotFeelingWell(isOn, in: workout, exercises: SessionKit.library, history: history, now: now)
    }

    @Test("switching on hides the increase and puts last time's numbers back into the untouched sets")
    func switchOn() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let result = Self.unwell(true, workout, history: Self.increaseHistory)
        #expect(result.notFeelingWell)
        #expect(result.updatedAt == SessionKit.later)
        let entry = result.exercises[0]
        #expect(entry.suggestion?.kind == .hold)
        #expect(entry.suggestion?.reason == .notFeelingWell)
        #expect(entry.updatedAt == SessionKit.later)
        #expect(SessionKit.values(entry) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])
        #expect(entry.sets.allSatisfy { $0.updatedAt == SessionKit.later })
        #expect(entry.sets.map(\.id) == workout.exercises[0].sets.map(\.id))
    }

    @Test("switching off brings the increase back as a suggestion; the sets stay at last time's numbers")
    func switchOff() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let on = Self.unwell(true, workout, history: Self.increaseHistory)
        let off = Self.unwell(false, on, history: Self.increaseHistory, now: SessionKit.evenLater)
        #expect(off.notFeelingWell == false)
        #expect(off.exercises[0].suggestion == workout.exercises[0].suggestion)
        // A switch never writes an increase into a set: values equal to last time's may be the
        // lifter's own choice. The increase is one tap away.
        #expect(SessionKit.values(off.exercises[0]) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])
        #expect(off.exercises[0].sets == on.exercises[0].sets)
        let taken = WorkoutEditor.applySuggestion(toExercise: off.exercises[0].id, in: off, now: SessionKit.evenLater)
        #expect(SessionKit.values(taken.exercises[0]) == [SetValues(42.5, 10), SetValues(42.5, 10), SetValues(42.5, 10)])
    }

    @Test("an untouched workout ends up as if it had been started with the switch on")
    func sameAsStartingWithTheSwitch() {
        let history = SessionKit.increaseHistory
        let switched = Self.unwell(true, SessionKit.start(SessionKit.increaseDay, history: history), history: history)
        let started = SessionKit.start(SessionKit.increaseDay, history: history, notFeelingWell: true)
        #expect(switched.exercises.map(\.suggestion) == started.exercises.map(\.suggestion))
        #expect(switched.exercises.map(SessionKit.values) == started.exercises.map(SessionKit.values))
    }

    @Test("sets that are done or that the lifter changed are never touched")
    func touchedSetsStay() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let sets = workout.exercises[0].orderedSets
        workout = WorkoutEditor.markSetDone(sets[0].id, in: workout, now: SessionKit.later).workout
        workout = WorkoutEditor.updateSet(sets[1].id, in: workout, now: SessionKit.later) {
            $0.weightKg = 45
            $0.reps = 8
        }
        let result = Self.unwell(true, workout, history: Self.increaseHistory, now: SessionKit.evenLater)
        #expect(SessionKit.values(result.exercises[0]) == [SetValues(42.5, 10), SetValues(45, 8), SetValues(40, 12)])
        #expect(result.exercises[0].orderedSets[0] == workout.exercises[0].orderedSets[0])
        #expect(result.exercises[0].orderedSets[1] == workout.exercises[0].orderedSets[1])
        #expect(result.exercises[0].orderedSets[2].updatedAt == SessionKit.evenLater)
    }

    @Test("a recorded decision is cleared when the suggestion changes")
    func decisionIsCleared() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        workout = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        #expect(workout.exercises[0].suggestionAccepted == true)
        let result = Self.unwell(true, workout, history: Self.increaseHistory, now: SessionKit.evenLater)
        #expect(result.exercises[0].suggestionAccepted == nil)
    }

    @Test("an exercise whose suggestion stays the same is not touched")
    func unchangedSuggestionIsNotTouched() {
        var workout = SessionKit.start(SessionKit.chestDay, history: Self.holdHistory)
        workout = WorkoutEditor.applySuggestion(toExercise: workout.exercises[0].id, in: workout, now: SessionKit.later)
        let result = Self.unwell(true, workout, history: Self.holdHistory, now: SessionKit.evenLater)
        // Reps below the top keep the weight with or without the switch.
        #expect(result.notFeelingWell)
        #expect(result.updatedAt == SessionKit.evenLater)
        #expect(result.exercises == workout.exercises)
    }

    @Test("the same value again returns the workout as given")
    func sameValue() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        #expect(Self.unwell(false, workout, history: Self.increaseHistory) == workout)
        let on = Self.unwell(true, workout, history: Self.increaseHistory)
        #expect(Self.unwell(true, on, history: Self.increaseHistory, now: SessionKit.evenLater) == on)
    }

    @Test("an exercise that is not in the library is switched too, read as a total-load exercise")
    func exerciseNotInLibrary() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        let library = SessionKit.library.filter { $0.id != SessionKit.chestPress }
        let result = WorkoutEditor.setNotFeelingWell(
            true, in: workout, exercises: library, history: Self.increaseHistory, now: SessionKit.later
        )
        #expect(result.notFeelingWell)
        // SPEC rule 9: "A "not feeling well" switch hides increases and offers alternatives that
        // need no lying on the floor." That holds also when the library passed in is incomplete
        // (an exercise deleted on another device, a partial fetch).
        #expect(result.exercises[0].suggestion?.kind == .hold)
        #expect(result.exercises[0].suggestion?.reason == .notFeelingWell)
        #expect(SessionKit.values(result.exercises[0]) == [SetValues(40, 12), SetValues(40, 12), SetValues(40, 12)])
    }

    @Test("switching off applies rule 7 to the increases that come back")
    func switchOffAppliesRuleSeven() {
        let history = SessionKit.increaseHistory
        let workout = SessionKit.start(SessionKit.increaseDay, history: history, notFeelingWell: true)
        #expect(workout.exercises.allSatisfy { $0.suggestion?.kind == .hold })
        let result = Self.unwell(false, workout, history: history)
        #expect(result.exercises.map { $0.suggestion?.kind } == [.increase, .increase, .increase])
        #expect(result.exercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true])
    }

    @Test("history is read up to the start of the workout")
    func historyBeforeTheWorkoutStart() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.increaseHistory)
        var between = SessionKit.chestHistory(day: 0, weight: 60, reps: [12, 12, 12])
        between.startedAt = Fixed.time(300)
        between.endedAt = Fixed.time(400)
        let result = Self.unwell(true, workout, history: Self.increaseHistory + [between])
        #expect(result.exercises[0].suggestion?.weightKg == 40)
    }

    @Test("marking a lighter week prefills the lighter weight; taking the mark off restores last time")
    func deloadOnAndOff() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.holdHistory)
        let on = WorkoutEditor.setDeload(
            true, in: workout, exercises: SessionKit.library, history: Self.holdHistory, now: SessionKit.later
        )
        #expect(on.isDeload)
        #expect(on.updatedAt == SessionKit.later)
        #expect(on.exercises[0].suggestion?.reason == .deloadWeek)
        #expect(SessionKit.values(on.exercises[0]) == [SetValues(35, 10), SetValues(35, 10), SetValues(35, 10)])

        let off = WorkoutEditor.setDeload(
            false, in: on, exercises: SessionKit.library, history: Self.holdHistory, now: SessionKit.evenLater
        )
        #expect(off.isDeload == false)
        #expect(off.exercises[0].suggestion == workout.exercises[0].suggestion)
        #expect(SessionKit.values(off.exercises[0]) == [SetValues(40, 12), SetValues(40, 11), SetValues(40, 10)])
    }

    @Test("the same lighter-week value again returns the workout as given")
    func deloadSameValue() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.holdHistory)
        let result = WorkoutEditor.setDeload(
            false, in: workout, exercises: SessionKit.library, history: Self.holdHistory, now: SessionKit.later
        )
        #expect(result == workout)
    }

    @Test("the two switches are independent")
    func switchesAreIndependent() {
        let workout = SessionKit.start(SessionKit.chestDay, history: Self.holdHistory, notFeelingWell: true)
        let result = WorkoutEditor.setDeload(
            true, in: workout, exercises: SessionKit.library, history: Self.holdHistory, now: SessionKit.later
        )
        #expect(result.notFeelingWell)
        #expect(result.isDeload)
    }
}
