import Foundation
import Testing
@testable import LiftCore

/// Regression tests for the findings of the third LiftCore review (seed, backup, merge, swap,
/// undo). Each test failed before its fix.
@Suite("Review regressions: restore over a seeded install")
struct ReviewSeedRestoreRegressionTests {
    private func doc(_ c: BackupContents, at s: TimeInterval = 9_000) -> BackupDocument {
        BackupDocument(exportedAt: Fixed.time(s), appVersion: "1.0", contents: c)
    }

    // The finding: seed records took whatever `updatedAt` the app passed, and the natural choice,
    // "now", made a fresh install newer than the backup it was about to restore. The fix takes the
    // choice away: seed records carry `SeedData.seedUpdatedAt` unless the caller insists, so a
    // reinstall seeds exactly as the first install did, whenever it happens.

    @Test("seed records carry one fixed time stamp that is older than any edit")
    func seedRecordsCarryOneFixedTimeStamp() {
        #expect(SeedData.seedUpdatedAt == Date(timeIntervalSince1970: 0))
        #expect(SeedData.seedUpdatedAt < Fixed.time(-10 * 365 * 86_400))
        #expect(SeedData.exerciseLibrary().allSatisfy { $0.updatedAt == SeedData.seedUpdatedAt })
        #expect(SeedData.exercisesMissing(from: []).allSatisfy { $0.updatedAt == SeedData.seedUpdatedAt })
        #expect(SeedData.exercise(id: SeedData.ExerciseID.chestPressMachine)?.updatedAt == SeedData.seedUpdatedAt)
        #expect(SeedData.exercise(named: "Chest Press")?.updatedAt == SeedData.seedUpdatedAt)
        let plan = SeedData.examplePlan()
        #expect(plan.updatedAt == SeedData.seedUpdatedAt)
        #expect(plan.days.allSatisfy { $0.updatedAt == SeedData.seedUpdatedAt })
        #expect(plan.days.flatMap(\.items).allSatisfy { $0.updatedAt == SeedData.seedUpdatedAt })
    }

    @Test("restore over a freshly seeded install gives back the edited exercise")
    func restoreOverAFreshlySeededInstallGivesBackTheEditedExercise() throws {
        // First install: seeded, then one exercise edited.
        var library = SeedData.exerciseLibrary()
        let index = try #require(library.firstIndex { $0.id == SeedData.ExerciseID.chestPressMachine })
        library[index].machineSetting = "Seat 4"
        library[index].stepKg = 5
        library[index].updatedAt = Fixed.time(1_000)
        let backup = doc(BackupContents(exercises: library)).canonicalized()
        let file = try BackupCoder.encode(backup)
        // Delete, reinstall (later than the edit): the app seeds again.
        let fresh = BackupContents(exercises: SeedData.exerciseLibrary()).canonicalized()
        let plan = MergePlan.make(document: try BackupCoder.decode(file), existing: fresh)
        let restored = plan.applying(to: fresh)
        let chestPress = restored.exercises.first { $0.id == SeedData.ExerciseID.chestPressMachine }
        #expect(chestPress?.machineSetting == "Seat 4")
        #expect(chestPress?.stepKg == 5)
        #expect(plan.summary[.exercise].skippedLocalNewer == 0)
        #expect(plan.summary[.exercise].updated == 1)
        #expect(plan.summary[.exercise].unchanged == 35)
        #expect(restored.exercises == backup.contents.exercises)
    }

    @Test("restore over a freshly seeded install gives back the edited plan")
    func restoreOverAFreshlySeededInstallGivesBackTheEditedPlan() throws {
        var plan = SeedData.examplePlan()
        plan.name = "My plan"; plan.updatedAt = Fixed.time(1_000)
        plan.days[0].items.removeLast(); plan.days[0].updatedAt = Fixed.time(1_000)
        plan.days[1].items[0].plannedSets = 5; plan.days[1].items[0].updatedAt = Fixed.time(1_000)
        let backup = doc(BackupContents(plans: [plan])).canonicalized()
        let fresh = BackupContents(plans: [SeedData.examplePlan()]).canonicalized()
        let merge = MergePlan.make(document: backup, existing: fresh)
        let restored = merge.applying(to: fresh)
        #expect(restored.plans == backup.contents.plans)
        #expect(merge.summary.total.skippedLocalNewer == 0)
    }

    @Test("a whole first install (library, plan, workout) survives delete, reinstall, restore")
    func aWholeInstallSurvivesReinstallAndRestore() throws {
        var library = SeedData.exerciseLibrary()
        library[3].formNotes = "Elbows in"; library[3].updatedAt = Fixed.time(500)
        var plan = SeedData.examplePlan()
        plan.days[2].name = "Upper B (short)"; plan.days[2].updatedAt = Fixed.time(600)
        let ids = SessionKit.IDs(start: 97_000)
        var workout = WorkoutBuilder.start(
            planDay: plan.days[0], exercises: library, history: [], now: Fixed.time(700), idGenerator: ids.next
        )
        let first = workout.exercises[0].sets[0].id
        workout = WorkoutEditor.updateSet(first, in: workout, now: Fixed.time(710)) { $0.weightKg = 40; $0.reps = 10 }
        workout = WorkoutEditor.markSetDone(first, in: workout, now: Fixed.time(720)).workout
        workout = WorkoutFinisher.finish(workout, now: Fixed.time(800)).workout
        let before = BackupContents(exercises: library, plans: [plan], workouts: [workout]).canonicalized()
        let file = try BackupCoder.encode(doc(before))

        let fresh = BackupContents(exercises: SeedData.exerciseLibrary(), plans: [SeedData.examplePlan()]).canonicalized()
        let merge = MergePlan.make(document: try BackupCoder.decode(file), existing: fresh)
        #expect(merge.applying(to: fresh) == before)
        #expect(merge.deactivatedPlanIDs.isEmpty)
        #expect(merge.closedWorkoutIDs.isEmpty)
    }
}

@Suite("Review regressions: never suggest")
struct ReviewNeverSuggestRegressionTests {
    @Test("a deadlift or hip machine without the flag is never offered as a swap")
    func aDeadliftWithoutTheFlagIsNeverOfferedAsASwap() {
        var library = SessionKit.library
        library.append(SessionKit.exercise(Fixed.uuid(8500), "Romanian Deadlift", .back))
        library.append(SessionKit.exercise(Fixed.uuid(8501), "Hip Abduction Machine", .back))
        library.append(SessionKit.exercise(Fixed.uuid(8502), "Hip Adduction Machine", .back))
        let workout = SessionKit.start(
            SessionKit.planDay([SessionKit.item(SessionKit.latPulldown, order: 0, sets: 2)]), library: library
        )
        let entry = SessionKit.entry(SessionKit.latPulldown, in: workout)
        let names = SwapCandidates.candidates(forExercise: entry.id, in: workout, exercises: library, history: [])
            .map(\.exercise.name)
        #expect(!names.contains("Romanian Deadlift"))
        #expect(!names.contains("Hip Abduction Machine"))
        #expect(!names.contains("Hip Adduction Machine"))
    }

    @Test("an exercise decoded without the neverSuggest key keeps the rule")
    func anExerciseDecodedWithoutTheKeyKeepsTheRule() throws {
        func decode(name: String) throws -> ExerciseRecord {
            let json = """
            {"id":"00000000-0000-0000-0000-000000008500","name":"\(name)","muscleGroup":"back","equipment":"barbell",
            "loadType":"total","repMin":5,"repMax":8,"stepKg":5,"restSeconds":180,"updatedAt":"2026-05-28T20:26:40Z"}
            """
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = BackupDate.decodingStrategy
            return try decoder.decode(ExerciseRecord.self, from: Data(json.utf8))
        }
        #expect(try decode(name: "Deadlift").neverSuggest == true)
        #expect(try decode(name: "Hip Adduction Machine").neverSuggest == true)
        #expect(try decode(name: "Barbell Row").neverSuggest == false)
    }
}

@Suite("Review regressions: one active plan, one open workout")
struct ReviewSingletonRegressionTests {
    @Test("a restore never leaves two active plans")
    func restoreNeverLeavesTwoActivePlans() {
        let mine = SeedData.emptyPlan(id: Fixed.uuid(1), name: "Mine", updatedAt: Fixed.time(100))
        let store = BackupContents(plans: [mine]).canonicalized()
        let backup = BackupContents(plans: [SeedData.examplePlan(updatedAt: Fixed.time(0))]).canonicalized()
        let restored = MergePlan.make(incoming: backup, existing: store).applying(to: store)
        #expect(restored.plans.filter(\.isActive).count == 1)
    }

    @Test("a restore never leaves two open workouts")
    func restoreNeverLeavesTwoOpenWorkouts() {
        let ids = SessionKit.IDs(start: 90_000)
        let old = WorkoutBuilder.start(
            planDay: SessionKit.standardDay, exercises: SessionKit.library, history: [], now: Fixed.time(-5000),
            idGenerator: ids.next
        )
        let backup = BackupContents(workouts: [old]).canonicalized()
        let store = BackupContents(workouts: [SessionKit.start(SessionKit.chestDay)]).canonicalized()
        let restored = MergePlan.make(incoming: backup, existing: store).applying(to: store)
        #expect(restored.workouts.filter { $0.status == .open }.count == 1)
    }
}

@Suite("Review regressions: order after undo")
struct ReviewUndoOrderRegressionTests {
    @Test("set orders stay unique after remove, add, undo")
    func setOrdersStayUniqueAfterRemoveAddUndo() {
        var workout = SessionKit.start(SessionKit.chestDay)
        let entry = workout.exercises[0]; let last = entry.orderedSets.last!
        workout = WorkoutEditor.removeSet(last.id, in: workout, now: SessionKit.later)
        workout = WorkoutEditor.addSet(toExercise: entry.id, in: workout, now: SessionKit.later)
        workout = WorkoutEditor.restoreSet(last, toExercise: entry.id, in: workout, now: SessionKit.evenLater)
        let orders = workout.exercises[0].sets.map(\.order)
        #expect(Set(orders).count == orders.count, "orders: \(orders)")
    }

    @Test("exercise orders stay unique after remove, move, undo")
    func exerciseOrdersStayUniqueAfterRemoveMoveUndo() {
        var workout = SessionKit.start(SessionKit.standardDay)
        let first = workout.orderedExercises.first!; let lastID = workout.orderedExercises.last!.id
        workout = WorkoutEditor.removeExercise(first.id, from: workout, now: SessionKit.later)
        workout = WorkoutEditor.moveExercise(lastID, toIndex: 0, in: workout, now: SessionKit.later)
        workout = WorkoutEditor.restoreExercise(first, to: workout, now: SessionKit.evenLater)
        let orders = workout.exercises.map(\.order)
        #expect(Set(orders).count == orders.count, "orders: \(orders)")
        #expect(workout.orderedExercises.first?.id == first.id)
    }
}

@Suite("Review regressions: duplicates inside one document")
struct ReviewDuplicateParentRegressionTests {
    @Test("a set deleted in the newer copy of a workout exercise does not come back")
    func aSetDeletedInTheNewerCopyOfAWorkoutDoesNotComeBack() {
        func set(_ n: Int) -> SetRecord {
            SetRecord(
                id: Fixed.uuid(n), order: n, weightKg: 40, reps: 10, rir: 2, completedAt: Fixed.now,
                updatedAt: Fixed.time(0)
            )
        }
        func exercise(sets: [SetRecord], at t: TimeInterval) -> WorkoutExerciseRecord {
            WorkoutExerciseRecord(
                id: Fixed.uuid(50), exerciseID: Fixed.uuid(900), order: 0, plannedSets: 3, repMin: 8, repMax: 12,
                restSeconds: 120, stepKg: 2.5, isFromPlan: false, sets: sets, updatedAt: Fixed.time(t)
            )
        }
        func workout(_ e: WorkoutExerciseRecord, at t: TimeInterval) -> WorkoutRecord {
            WorkoutRecord(
                id: Fixed.uuid(60), name: "W", colorHex: "#000000", startedAt: Fixed.now, status: .done,
                exercises: [e], updatedAt: Fixed.time(t)
            )
        }
        let old = workout(exercise(sets: [set(1), set(2), set(3)], at: 0), at: 0)
        let new = workout(exercise(sets: [set(1), set(2)], at: 10), at: 0)
        let canonical = BackupContents(workouts: [old, new]).canonicalized()
        #expect(canonical.workouts[0].exercises[0].sets.map(\.id) == [Fixed.uuid(1), Fixed.uuid(2)])
    }
}

@Suite("Review regressions: swap reference")
struct ReviewSwapReferenceRegressionTests {
    @Test("the swap list and the prefill after the swap talk about the same session")
    func swapListAndPrefillTalkAboutTheSameSession() {
        let history = [
            ProgressionKit.workout(day: -14, planDay: SessionKit.upperA, [ProgressionKit.entry(
                SessionKit.latPulldown, ProgressionKit.sets(50, [9, 9]), planned: 2, repMin: 8, repMax: 10
            )]),
            ProgressionKit.workout(day: -7, planDay: SessionKit.upperA, isDeload: true, [ProgressionKit.entry(
                SessionKit.latPulldown, ProgressionKit.sets(45, [8, 8]), planned: 2, repMin: 8, repMax: 10
            )]),
        ]
        let workout = SessionKit.start(SessionKit.chestDay, history: history)
        let entry = workout.exercises[0]
        let candidate = SwapCandidates.candidates(
            forExercise: entry.id, in: workout, exercises: SessionKit.library, history: history
        ).first { $0.exercise.id == SessionKit.latPulldown }!
        let swapped = WorkoutEditor.swapExercise(
            entry.id, with: candidate.exercise, in: workout, history: history, now: SessionKit.later
        )!.workout
        #expect(candidate.lastResult?.topWeightKg == SessionKit.values(swapped.exercises[0]).first?.weightKg)
    }
}

@Suite("Review regressions: the same exercise twice in a day")
struct ReviewExerciseTwiceRegressionTests {
    @Test("an exercise that appears twice in a plan day is prefilled block by block")
    func exerciseTwiceInAPlanDay() {
        let day = SessionKit.planDay([
            SessionKit.item(SessionKit.chestPress, order: 0, sets: 2),
            SessionKit.item(SessionKit.latPulldown, order: 1, sets: 2),
            SessionKit.item(SessionKit.chestPress, order: 2, sets: 2),
        ])
        var first = SessionKit.start(day)
        var t = 10.0
        let weights: [Double] = [40, 40, 50, 50, 30, 30]
        var i = 0
        for exercise in first.orderedExercises {
            for set in exercise.orderedSets {
                first = WorkoutEditor.updateSet(set.id, in: first, now: Fixed.time(t)) {
                    $0.weightKg = weights[i]; $0.reps = 10; $0.rir = 1
                }
                first = WorkoutEditor.markSetDone(set.id, in: first, now: Fixed.time(t)).workout
                i += 1
                t += 1
            }
        }
        first = WorkoutFinisher.finish(first, now: Fixed.time(100)).workout
        let ids = SessionKit.IDs(start: 95_000)
        let second = WorkoutBuilder.start(
            planDay: day, exercises: SessionKit.library, history: [first], now: Fixed.time(700_000),
            idGenerator: ids.next
        )
        let values = second.orderedExercises.map { SessionKit.values($0) }
        #expect(values[0] == [SetValues(40, 10), SetValues(40, 10)])
        #expect(values[2] == [SetValues(30, 10), SetValues(30, 10)])
    }
}

@Suite("Review regressions: a file without order keys")
struct ReviewMissingOrderRegressionTests {
    @Test("a file without order keys keeps the order of its arrays, stored in the records")
    func aFileWithoutOrderKeysKeepsTheOrderOfItsArrays() throws {
        let file = """
        {"schemaVersion":1,"exportedAt":"2026-05-28T21:00:00Z","workouts":[{"id":"00000000-0000-0000-0000-000000000010",
        "startedAt":"2026-05-28T17:00:00Z","status":"done","updatedAt":"2026-05-28T18:00:00Z","exercises":[
        {"id":"00000000-0000-0000-0000-000000000020","exerciseID":"00000000-0000-0000-0000-000000000900","plannedSets":3,
        "repMin":8,"repMax":12,"restSeconds":120,"stepKg":2.5,"updatedAt":"2026-05-28T18:00:00Z","sets":[
        {"id":"00000000-0000-0000-0000-000000000033","weightKg":40,"reps":12,"completedAt":"2026-05-28T17:05:00Z","updatedAt":"2026-05-28T17:05:00Z"},
        {"id":"00000000-0000-0000-0000-000000000032","weightKg":40,"reps":10,"completedAt":"2026-05-28T17:08:00Z","updatedAt":"2026-05-28T17:08:00Z"},
        {"id":"00000000-0000-0000-0000-000000000031","weightKg":40,"reps":8,"completedAt":"2026-05-28T17:11:00Z","updatedAt":"2026-05-28T17:11:00Z"}
        ]}]}]}
        """
        let document = try BackupCoder.decode(file)
        let restored = MergePlan.make(document: document, existing: BackupContents()).applying(to: BackupContents())
        let sets = restored.workouts[0].exercises[0].sets
        #expect(sets.map(\.reps) == [12, 10, 8])
        #expect(Set(sets.map(\.order)).count == 3, "orders: \(sets.map(\.order))")
        var shuffled = restored
        shuffled.workouts[0].exercises[0].sets.reverse()
        #expect(shuffled.canonicalized() == restored)
    }
}

@Suite("Review regressions: unknown measurement kind")
struct ReviewMeasurementKindRegressionTests {
    @Test("a measurement of an unknown kind is not a body weight")
    func anUnknownMeasurementKindIsNotABodyWeight() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","date":"2026-05-28T06:00:00Z","kind":"hips","value":104,"updatedAt":"2026-05-28T06:00:00Z"}"#
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = BackupDate.decodingStrategy
        let measurement = try decoder.decode(BodyMeasurementRecord.self, from: Data(json.utf8))
        #expect(measurement.kind != .weight)
    }
}
