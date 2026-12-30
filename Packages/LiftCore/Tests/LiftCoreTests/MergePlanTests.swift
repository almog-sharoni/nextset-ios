import Foundation
import Testing
@testable import LiftCore

// MARK: - Small builders

/// Short constructors for the hand-made cases. Numbers become UUIDs through `Fixed.uuid`, times are
/// seconds after `Fixed.now`.
private enum Build {
    static func set(_ number: Int, order: Int = 0, reps: Int = 10, at seconds: TimeInterval = 0) -> SetRecord {
        SetRecord(id: Fixed.uuid(number), order: order, weightKg: 40, reps: reps, rir: 2, updatedAt: Fixed.time(seconds))
    }

    static func exercise(
        _ number: Int,
        order: Int = 0,
        notes: String = "",
        sets: [SetRecord] = [],
        at seconds: TimeInterval = 0
    ) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: Fixed.uuid(number), exerciseID: Fixed.uuid(900), order: order, notes: notes, plannedSets: 3,
            repMin: 8, repMax: 12, restSeconds: 120, stepKg: 2.5, isFromPlan: false, sets: sets,
            updatedAt: Fixed.time(seconds)
        )
    }

    static func workout(
        _ number: Int,
        notes: String = "",
        exercises: [WorkoutExerciseRecord] = [],
        cardio: [CardioRecord] = [],
        at seconds: TimeInterval = 0
    ) -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(number), name: "W\(number)", colorHex: "#000000", startedAt: Fixed.time(Double(number)),
            status: .done, notes: notes, exercises: exercises, cardio: cardio, updatedAt: Fixed.time(seconds)
        )
    }

    static func cardio(_ number: Int, workoutID: UUID? = nil, minutes: Double = 10, at seconds: TimeInterval = 0) -> CardioRecord {
        CardioRecord(
            id: Fixed.uuid(number), workoutID: workoutID, date: Fixed.time(Double(number)), type: CardioType.walk,
            minutes: minutes, updatedAt: Fixed.time(seconds)
        )
    }

    static func item(_ number: Int, order: Int = 0, plannedSets: Int = 3, at seconds: TimeInterval = 0) -> PlanItemRecord {
        PlanItemRecord(id: Fixed.uuid(number), exerciseID: Fixed.uuid(900), order: order, plannedSets: plannedSets, updatedAt: Fixed.time(seconds))
    }

    static func day(_ number: Int, sortOrder: Int = 0, name: String = "Day", items: [PlanItemRecord] = [], at seconds: TimeInterval = 0) -> PlanDayRecord {
        PlanDayRecord(id: Fixed.uuid(number), name: name, colorHex: "#000000", sortOrder: sortOrder, items: items, updatedAt: Fixed.time(seconds))
    }

    static func plan(
        _ number: Int, name: String = "Plan", isActive: Bool = true, days: [PlanDayRecord] = [], at seconds: TimeInterval = 0
    ) -> PlanRecord {
        PlanRecord(id: Fixed.uuid(number), name: name, isActive: isActive, sortOrder: number, days: days, updatedAt: Fixed.time(seconds))
    }

    static func food(_ number: Int, name: String = "Food", at seconds: TimeInterval = 0) -> SavedFoodRecord {
        SavedFoodRecord(id: Fixed.uuid(number), name: name, updatedAt: Fixed.time(seconds))
    }

    static func nutritionItem(_ number: Int, name: String = "Item", at seconds: TimeInterval = 0) -> NutritionItemRecord {
        NutritionItemRecord(id: Fixed.uuid(number), name: name, loggedAt: Fixed.time(Double(number)), updatedAt: Fixed.time(seconds))
    }

    static func nutritionDay(_ number: Int, steps: Int? = nil, items: [NutritionItemRecord] = [], at seconds: TimeInterval = 0) -> DailyNutritionRecord {
        DailyNutritionRecord(id: Fixed.uuid(number), dayKey: "2026-05-28", steps: steps, items: items, updatedAt: Fixed.time(seconds))
    }

    static func measurement(_ number: Int, value: Double = 90, at seconds: TimeInterval = 0) -> BodyMeasurementRecord {
        BodyMeasurementRecord(id: Fixed.uuid(number), date: Fixed.time(Double(number)), kind: .weight, value: value, updatedAt: Fixed.time(seconds))
    }
}

private func counts(new: Int = 0, updated: Int = 0, unchanged: Int = 0, skipped: Int = 0, removed: Int = 0) -> MergeCounts {
    MergeCounts(new: new, updated: updated, unchanged: unchanged, skippedLocalNewer: skipped, removed: removed)
}

private func plan(incoming: BackupContents, existing: BackupContents) -> MergePlan {
    MergePlan.make(incoming: incoming, existing: existing)
}

// MARK: - Restore

@Suite("Backup: restore")
struct BackupRestoreTests {
    @Test func restoreIntoAnEmptyStoreReproducesTheDocument() throws {
        let document = BackupFixtures.largeDocument()
        let merge = MergePlan.make(document: document, existing: BackupContents())
        let restored = merge.applying(to: BackupContents())
        #expect(restored == document.contents.canonicalized())
        #expect(merge.upserts == document.contents.canonicalized())
        #expect(merge.deletedStandaloneCardioIDs.isEmpty)
        #expect(merge.hasChanges)
        for entity in MergeEntity.allCases {
            #expect(merge.summary[entity] == counts(new: document.contents.count(of: entity)), "\(entity)")
        }
        #expect(merge.summary.total.new == 4310)
    }

    @Test func exportRestoreExportIsByteIdenticalApartFromExportedAt() throws {
        let document = BackupFixtures.largeDocument()
        let firstExport = try BackupCoder.encode(document)

        let read = try BackupCoder.decode(firstExport)
        let restored = MergePlan.make(document: read, existing: BackupContents()).applying(to: BackupContents())

        // Same header: the same bytes.
        let sameMoment = BackupDocument(exportedAt: document.exportedAt, appVersion: document.appVersion, contents: restored)
        #expect(try BackupCoder.encode(sameMoment) == firstExport)

        // A later export: only the exportedAt line differs.
        let later = BackupDocument(exportedAt: document.exportedAt.addingTimeInterval(3600), appVersion: document.appVersion, contents: restored)
        let firstLines = String(decoding: firstExport, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false)
        let laterLines = try BackupCoder.encodeToString(later).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(firstLines.count == laterLines.count)
        let different = zip(firstLines, laterLines).filter { $0 != $1 }
        #expect(different.count == 1)
        #expect(different.first?.0 == "  \"exportedAt\": \"2026-05-28T20:26:40.250Z\",")
        #expect(different.first?.1 == "  \"exportedAt\": \"2026-05-28T21:26:40.250Z\",")
    }

    @Test func exportRestoreExportIsStableWhenTheStoreReturnsRecordsInAnotherOrder() throws {
        let document = BackupFixtures.largeDocument(workoutCount: 40)
        let firstExport = try BackupCoder.encode(document)
        let restored = MergePlan.make(document: try BackupCoder.decode(firstExport), existing: BackupContents())
            .applying(to: BackupContents())
        var random = SyntheticRandom(seed: 51)
        let fromStore = restored.shuffled(using: &random)
        let secondExport = try BackupCoder.encode(
            BackupDocument(exportedAt: document.exportedAt, appVersion: document.appVersion, contents: fromStore)
        )
        #expect(secondExport == firstExport)
    }

    @Test func everySetIsTheSameAfterARestoreFromAFile() throws {
        let document = BackupFixtures.largeDocument()
        let read = try BackupCoder.decode(try BackupCoder.encode(document))
        let restored = MergePlan.make(document: read, existing: BackupContents()).applying(to: BackupContents())

        struct Placed: Equatable {
            var set: SetRecord
            var workout: UUID
            var workoutExercise: UUID
            var exercise: UUID
            var position: Int
        }
        func placed(_ contents: BackupContents) -> [UUID: Placed] {
            var result: [UUID: Placed] = [:]
            for workout in contents.workouts {
                for exercise in workout.exercises {
                    for (position, set) in exercise.orderedSets.enumerated() {
                        result[set.id] = Placed(set: set, workout: workout.id, workoutExercise: exercise.id, exercise: exercise.exerciseID, position: position)
                    }
                }
            }
            return result
        }
        let before = placed(document.contents)
        let after = placed(restored)
        #expect(before.count == 2676)
        #expect(after.count == before.count)
        var mismatches = 0
        for (id, original) in before where after[id] != original {
            mismatches += 1
        }
        #expect(mismatches == 0)
        #expect(after.values.filter { $0.set.rir == nil }.count == before.values.filter { $0.set.rir == nil }.count)
    }

    @Test func restoringTheSameDocumentTwiceChangesNothingTheSecondTime() throws {
        let document = BackupFixtures.largeDocument()
        let restored = MergePlan.make(document: document, existing: BackupContents()).applying(to: BackupContents())

        let second = MergePlan.make(document: document, existing: restored)
        #expect(!second.hasChanges)
        #expect(second.upserts.isEmpty)
        #expect(second.deletedStandaloneCardioIDs.isEmpty)
        #expect(second.summary.entitiesWithChanges.isEmpty)
        for entity in MergeEntity.allCases {
            #expect(second.summary[entity] == counts(unchanged: document.contents.count(of: entity)), "\(entity)")
        }
        #expect(second.applying(to: restored) == restored)
        // Nothing was added: the same number of records of every kind.
        for entity in MergeEntity.allCases {
            #expect(second.applying(to: restored).count(of: entity) == document.contents.count(of: entity))
        }
    }

    @Test func restoringTwiceFromTheFileChangesNothingTheSecondTime() throws {
        let data = try BackupCoder.encode(BackupFixtures.largeDocument(workoutCount: 40))
        var store = BackupContents()
        store = MergePlan.make(document: try BackupCoder.decode(data), existing: store).applying(to: store)
        let once = store
        var random = SyntheticRandom(seed: 52)
        // The store hands its records back in whatever order it likes.
        let second = MergePlan.make(document: try BackupCoder.decode(data), existing: store.shuffled(using: &random))
        #expect(!second.hasChanges)
        #expect(second.summary.total.new == 0)
        #expect(second.summary.total.updated == 0)
        #expect(second.summary.total.removed == 0)
        #expect(second.summary.total.skippedLocalNewer == 0)
        store = second.applying(to: store)
        #expect(store == once)
    }

    @Test func restoreKeepsWhatOnlyTheStoreHas() {
        let document = BackupFixtures.largeDocument(seed: 1, workoutCount: 20)
        let store = BackupFixtures.largeDocument(seed: 2, workoutCount: 15).contents
        let merge = MergePlan.make(document: document, existing: store)
        let result = merge.applying(to: store)
        for entity in MergeEntity.allCases where entity != .setting {
            #expect(Set(result.allIDs(of: entity)) == Set(store.allIDs(of: entity)).union(document.contents.allIDs(of: entity)), "\(entity)")
            // Each side has its own active plan; the store's was changed earlier, so it is switched
            // off (one plan stays active) and counts as updated. Nothing else of the store changes.
            let updated = entity == .plan ? 1 : 0
            #expect(
                merge.summary[entity] == counts(new: document.contents.count(of: entity), updated: updated),
                "\(entity)"
            )
        }
        let storeActive = store.plans.filter(\.isActive).map(\.id)
        #expect(merge.deactivatedPlanIDs == storeActive)
        #expect(result.plans.filter(\.isActive).map(\.id) == document.contents.plans.filter(\.isActive).map(\.id))
        // Each side also has an open workout: the store's stays open, the backup's comes in closed.
        let storeOpen = store.workouts.filter(\.isOpen).map(\.id)
        #expect(storeOpen.count == 1)
        #expect(result.workouts.filter(\.isOpen).map(\.id) == storeOpen)
        #expect(merge.closedWorkoutIDs == document.contents.workouts.filter(\.isOpen).map(\.id))
        // Both write the same five setting keys with the same values.
        #expect(merge.summary[.setting] == counts(unchanged: 5))
        #expect(merge.upserts.settings.isEmpty)
    }

    @Test func restoringAnOlderBackupOverNewerDataChangesNothing() {
        let old = BackupFixtures.largeDocument(workoutCount: 20)
        // The store has the same records, every one touched later.
        var newer = old.contents
        func later(_ date: Date) -> Date { date.addingTimeInterval(1000) }
        newer.exercises = newer.exercises.map { var copy = $0; copy.updatedAt = later($0.updatedAt); copy.name += " (renamed)"; return copy }
        newer.workouts = newer.workouts.map { workout in
            var workout = workout
            workout.updatedAt = later(workout.updatedAt)
            workout.notes += " edited"
            workout.exercises = workout.exercises.map { exercise in
                var exercise = exercise
                exercise.updatedAt = later(exercise.updatedAt)
                exercise.sets = exercise.sets.map { var copy = $0; copy.updatedAt = later($0.updatedAt); copy.reps = 99; return copy }
                return exercise
            }
            workout.cardio = workout.cardio.map { var copy = $0; copy.updatedAt = later($0.updatedAt); return copy }
            return workout
        }
        let merge = MergePlan.make(document: old, existing: newer)
        #expect(!merge.hasChanges)
        #expect(merge.upserts.isEmpty)
        #expect(merge.applying(to: newer) == newer.canonicalized())
        #expect(merge.summary[.set] == counts(skipped: old.contents.count(of: .set)))
        #expect(merge.summary[.workout] == counts(skipped: 20))
        #expect(merge.summary[.workoutExercise] == counts(skipped: old.contents.count(of: .workoutExercise)))
        #expect(merge.summary[.exercise] == counts(skipped: 30))
        #expect(merge.summary[.cardio].skippedLocalNewer == old.contents.workouts.reduce(0) { $0 + $1.cardio.count })
        #expect(merge.summary[.plan] == counts(unchanged: 2))
        #expect(merge.applying(to: newer).allSets.allSatisfy { $0.reps == 99 })
    }

    @Test func aWorkoutDeletedAfterTheBackupComesBackAsNew() {
        let document = BackupFixtures.largeDocument(workoutCount: 20)
        var store = document.contents.canonicalized()
        let deleted = store.workouts.remove(at: 7)
        let merge = MergePlan.make(document: document, existing: store)
        #expect(merge.summary[.workout] == counts(new: 1, unchanged: 19))
        #expect(merge.summary[.workoutExercise].new == deleted.exercises.count)
        #expect(merge.summary[.set].new == deleted.exercises.reduce(0) { $0 + $1.sets.count })
        #expect(merge.upserts.workouts == [deleted])
        #expect(merge.applying(to: store) == document.contents.canonicalized())
    }

    @Test func restoreAddsOnlyTheMissingHalf() {
        let document = BackupFixtures.largeDocument(workoutCount: 30).canonicalized()
        var store = document.contents
        store.workouts = Array(store.workouts.prefix(15))
        store.bodyMeasurements = Array(store.bodyMeasurements.prefix(50))
        let merge = MergePlan.make(document: document, existing: store)
        #expect(merge.summary[.workout] == counts(new: 15, unchanged: 15))
        #expect(merge.summary[.bodyMeasurement] == counts(new: 150, unchanged: 50))
        #expect(merge.upserts.workouts == Array(document.workouts.suffix(15)))
        #expect(merge.upserts.bodyMeasurements.count == 150)
        #expect(merge.upserts.exercises.isEmpty)
        #expect(merge.applying(to: store) == document.contents)
    }

    @Test func makingAPlanChangesNeitherSide() {
        let document = BackupFixtures.largeDocument(seed: 3, workoutCount: 10)
        let store = BackupFixtures.largeDocument(seed: 4, workoutCount: 10).contents
        let documentBefore = document
        let storeBefore = store
        _ = MergePlan.make(document: document, existing: store)
        #expect(document == documentBefore)
        #expect(store == storeBefore)
    }
}

// MARK: - The rule, case by case

@Suite("Backup: merge plan")
struct MergePlanTests {
    // MARK: Records without children

    @Test func aRecordTheStoreDoesNotHaveIsNew() {
        let merge = plan(incoming: BackupContents(savedFoods: [Build.food(1)]), existing: BackupContents(savedFoods: [Build.food(2)]))
        #expect(merge.summary[.savedFood] == counts(new: 1))
        #expect(merge.upserts.savedFoods == [Build.food(1)])
        #expect(Set(merge.applying(to: BackupContents(savedFoods: [Build.food(2)])).savedFoods.map(\.id)) == [Fixed.uuid(1), Fixed.uuid(2)])
    }

    @Test func aNewerIncomingRecordReplacesTheStored() {
        let stored = Build.food(1, name: "Old name", at: 10)
        let incoming = Build.food(1, name: "New name", at: 20)
        let merge = plan(incoming: BackupContents(savedFoods: [incoming]), existing: BackupContents(savedFoods: [stored]))
        #expect(merge.summary[.savedFood] == counts(updated: 1))
        #expect(merge.upserts.savedFoods == [incoming])
        #expect(merge.applying(to: BackupContents(savedFoods: [stored])).savedFoods == [incoming])
        #expect(merge.hasChanges)
    }

    @Test func aNewerStoredRecordWins() {
        let stored = Build.food(1, name: "Edited on the phone", at: 30)
        let incoming = Build.food(1, name: "From the backup", at: 20)
        let merge = plan(incoming: BackupContents(savedFoods: [incoming]), existing: BackupContents(savedFoods: [stored]))
        #expect(merge.summary[.savedFood] == counts(skipped: 1))
        #expect(merge.upserts.isEmpty)
        #expect(!merge.hasChanges)
        #expect(merge.applying(to: BackupContents(savedFoods: [stored])).savedFoods == [stored])
    }

    @Test func equalTimesMeanUnchangedWhateverTheContent() {
        // Only updatedAt is compared: with equal times the store's version stays.
        let stored = Build.food(1, name: "Stored", at: 20)
        let incoming = Build.food(1, name: "Different text, same time", at: 20)
        let merge = plan(incoming: BackupContents(savedFoods: [incoming]), existing: BackupContents(savedFoods: [stored]))
        #expect(merge.summary[.savedFood] == counts(unchanged: 1))
        #expect(merge.upserts.isEmpty)
        #expect(merge.applying(to: BackupContents(savedFoods: [stored])).savedFoods == [stored])
    }

    @Test func aDifferenceOfOneMillisecondDecides() {
        let stored = Build.food(1, name: "Stored", at: 20.000)
        let newer = Build.food(1, name: "Newer", at: 20.001)
        let older = Build.food(1, name: "Older", at: 19.999)
        #expect(plan(incoming: BackupContents(savedFoods: [newer]), existing: BackupContents(savedFoods: [stored])).summary[.savedFood] == counts(updated: 1))
        #expect(plan(incoming: BackupContents(savedFoods: [older]), existing: BackupContents(savedFoods: [stored])).summary[.savedFood] == counts(skipped: 1))
    }

    @Test func everyKindWithoutChildrenFollowsTheSameRule() {
        let exercise = { (name: String, at: TimeInterval) in
            ExerciseRecord(id: Fixed.uuid(1), name: name, muscleGroup: .chest, equipment: .machine, loadType: .total, repMin: 8, repMax: 12, stepKg: 2.5, restSeconds: 120, updatedAt: Fixed.time(at))
        }
        let goal = { (protein: Double, at: TimeInterval) in
            GoalRecord(id: Fixed.uuid(2), dailyProteinGrams: protein, updatedAt: Fixed.time(at))
        }
        let existing = BackupContents(
            exercises: [exercise("Old", 10)],
            cardio: [Build.cardio(4, minutes: 10, at: 10)],
            bodyMeasurements: [Build.measurement(3, value: 90, at: 10)],
            goals: [goal(150, 10)]
        )
        let incoming = BackupContents(
            exercises: [exercise("New", 20)],
            cardio: [Build.cardio(4, minutes: 20, at: 20), Build.cardio(5)],
            bodyMeasurements: [Build.measurement(3, value: 89, at: 5)],
            goals: [goal(160, 20)]
        )
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.exercise] == counts(updated: 1))
        #expect(merge.summary[.goal] == counts(updated: 1))
        #expect(merge.summary[.bodyMeasurement] == counts(skipped: 1))
        #expect(merge.summary[.cardio] == counts(new: 1, updated: 1))
        let result = merge.applying(to: existing)
        #expect(result.exercises.map(\.name) == ["New"])
        #expect(result.goals.map(\.dailyProteinGrams) == [160])
        #expect(result.bodyMeasurements.map(\.value) == [90])
        #expect(result.cardio.map(\.minutes) == [20, 10])
    }

    @Test func recordsOnlyTheStoreHasAreNeverDeleted() {
        let existing = BackupFixtures.smallDocument().contents
        let merge = plan(incoming: BackupContents(), existing: existing)
        #expect(!merge.hasChanges)
        #expect(merge.summary == MergeSummary())
        #expect(merge.applying(to: existing) == existing.canonicalized())
    }

    // MARK: Sets inside a workout

    @Test func aNewerSetUpdatesOnlyThatSet() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0, reps: 10), Build.set(101, order: 1, reps: 10)])]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0, reps: 10), Build.set(101, order: 1, reps: 12, at: 50)])]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(updated: 1, unchanged: 1))
        // The parents count as updated because something below them changes.
        #expect(merge.summary[.workoutExercise] == counts(updated: 1))
        #expect(merge.summary[.workout] == counts(updated: 1))
        #expect(merge.upserts.workouts == incoming.workouts)
        #expect(merge.applying(to: existing).allSets.map(\.reps) == [10, 12])
    }

    @Test func aNewerSetInTheStoreIsKept() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, reps: 11, at: 80)])]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, reps: 10, at: 50)])]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(skipped: 1))
        // Nothing changes in the parents, but something below them was skipped.
        #expect(merge.summary[.workoutExercise] == counts(skipped: 1))
        #expect(merge.summary[.workout] == counts(skipped: 1))
        #expect(!merge.hasChanges)
        #expect(merge.upserts.isEmpty)
        #expect(merge.applying(to: existing).allSets.map(\.reps) == [11])
    }

    @Test func eachSetIsJudgedOnItsOwn() {
        // The phone edited set 100 after the backup; the backup has a newer set 101 and a new set 102.
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [
                Build.set(100, order: 0, reps: 11, at: 90),
                Build.set(101, order: 1, reps: 10, at: 10),
            ])]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [
                Build.set(100, order: 0, reps: 10, at: 10),
                Build.set(101, order: 1, reps: 12, at: 50),
                Build.set(102, order: 2, reps: 8, at: 50),
            ])]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(new: 1, updated: 1, skipped: 1))
        #expect(merge.summary[.workoutExercise] == counts(updated: 1))
        #expect(merge.summary[.workout] == counts(updated: 1))
        let result = merge.applying(to: existing)
        #expect(result.allSets.map(\.reps) == [11, 12, 8])
        #expect(merge.upserts.workouts == result.workouts)
    }

    @Test func aNewerWorkoutKeepsNewerSetsOfTheStore() {
        // The backup's workout header is newer, one set of the store is newer still.
        let existing = BackupContents(workouts: [
            Build.workout(1, notes: "old", exercises: [Build.exercise(10, sets: [Build.set(100, reps: 11, at: 90)])], at: 10),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, notes: "new", exercises: [Build.exercise(10, sets: [Build.set(100, reps: 10, at: 20)])], at: 50),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        let result = merge.applying(to: existing)
        #expect(result.workouts.first?.notes == "new")
        #expect(result.allSets.map(\.reps) == [11])
        #expect(merge.summary[.workout] == counts(updated: 1))
        #expect(merge.summary[.set] == counts(skipped: 1))
        #expect(merge.summary[.workoutExercise] == counts(skipped: 1))
    }

    // MARK: Children removed in a newer parent

    @Test func aSetRemovedInANewerExerciseIsDeleted() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0), Build.set(101, order: 1)], at: 10)], at: 10),
        ])
        // The exercise was touched when its second set was deleted.
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0)], at: 50)], at: 10),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(unchanged: 1, removed: 1))
        #expect(merge.summary[.workoutExercise] == counts(updated: 1))
        #expect(merge.summary[.workout] == counts(updated: 1))
        #expect(merge.hasChanges)
        #expect(merge.applying(to: existing).allSets.map(\.id) == [Fixed.uuid(100)])
        // The upsert lists the children that remain; the store deletes the one that is not listed.
        #expect(merge.upserts.workouts.first?.exercises.first?.sets.map(\.id) == [Fixed.uuid(100)])
    }

    @Test func anExerciseRemovedInANewerWorkoutIsDeletedWithItsSets() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [
                Build.exercise(10, order: 0, sets: [Build.set(100)]),
                Build.exercise(11, order: 1, sets: [Build.set(110, order: 0), Build.set(111, order: 1), Build.set(112, order: 2)]),
            ], at: 10),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, order: 0, sets: [Build.set(100)])], at: 50),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.workout] == counts(updated: 1))
        #expect(merge.summary[.workoutExercise] == counts(unchanged: 1, removed: 1))
        #expect(merge.summary[.set] == counts(unchanged: 1, removed: 3))
        let result = merge.applying(to: existing)
        #expect(result.workouts.first?.exercises.map(\.id) == [Fixed.uuid(10)])
        #expect(result.count(of: .set) == 1)
    }

    @Test func aRemovedChildIsDeletedEvenWhenItWasEditedLater() {
        // The parent's newer version decides the list of children: a set that is not listed goes,
        // also when the store's copy of the set carries a later time than the parent.
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0), Build.set(101, order: 1, at: 99)], at: 10)]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0)], at: 50)]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(unchanged: 1, removed: 1))
        #expect(merge.applying(to: existing).allSets.map(\.id) == [Fixed.uuid(100)])
    }

    @Test func aChildOnlyTheBackupHasIsNotAddedUnderANewerStoredParent() {
        // The phone deleted set 101 after the backup was made (and touched the exercise).
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0)], at: 90)]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0), Build.set(101, order: 1)], at: 10)]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(unchanged: 1, skipped: 1))
        #expect(merge.summary[.workoutExercise] == counts(skipped: 1))
        #expect(merge.summary[.workout] == counts(skipped: 1))
        #expect(!merge.hasChanges)
        #expect(merge.upserts.isEmpty)
        #expect(merge.applying(to: existing).allSets.map(\.id) == [Fixed.uuid(100)])
    }

    @Test func whenBothParentsHaveTheSameTimeChildrenAreUnited() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0), Build.set(101, order: 1)])]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, order: 0), Build.set(102, order: 2)])]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.set] == counts(new: 1, unchanged: 1))
        #expect(merge.summary[.workoutExercise] == counts(updated: 1))
        let result = merge.applying(to: existing)
        #expect(result.allSets.map(\.id) == [Fixed.uuid(100), Fixed.uuid(101), Fixed.uuid(102)])
        // The upsert is the whole workout, the store's own set included, so that it is not deleted.
        #expect(merge.upserts.workouts == result.workouts)
    }

    @Test func aPlanDayRemovedInANewerPlanIsDeletedWithItsItems() {
        let existing = BackupContents(plans: [
            Build.plan(1, days: [
                Build.day(10, sortOrder: 0, items: [Build.item(100)]),
                Build.day(11, sortOrder: 1, items: [Build.item(110, order: 0), Build.item(111, order: 1)]),
            ], at: 10),
        ])
        let incoming = BackupContents(plans: [
            Build.plan(1, days: [Build.day(10, sortOrder: 0, items: [Build.item(100)])], at: 50),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.plan] == counts(updated: 1))
        #expect(merge.summary[.planDay] == counts(unchanged: 1, removed: 1))
        #expect(merge.summary[.planItem] == counts(unchanged: 1, removed: 2))
        #expect(merge.applying(to: existing).plans == incoming.plans)
    }

    @Test func aPlanItemRemovedInANewerDayIsDeleted() {
        let existing = BackupContents(plans: [
            Build.plan(1, days: [Build.day(10, items: [Build.item(100, order: 0), Build.item(101, order: 1)], at: 10)]),
        ])
        let incoming = BackupContents(plans: [
            Build.plan(1, days: [Build.day(10, items: [Build.item(101, order: 1, plannedSets: 4, at: 60)], at: 60)]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.planItem] == counts(updated: 1, removed: 1))
        #expect(merge.summary[.planDay] == counts(updated: 1))
        #expect(merge.summary[.plan] == counts(updated: 1))
        #expect(merge.applying(to: existing).plans == incoming.plans)
    }

    @Test func aNutritionItemRemovedInANewerDayIsDeleted() {
        let existing = BackupContents(dailyNutrition: [
            Build.nutritionDay(1, steps: 5000, items: [Build.nutritionItem(10), Build.nutritionItem(11)], at: 10),
        ])
        let incoming = BackupContents(dailyNutrition: [
            Build.nutritionDay(1, steps: 9000, items: [Build.nutritionItem(11), Build.nutritionItem(12)], at: 50),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.dailyNutrition] == counts(updated: 1))
        #expect(merge.summary[.nutritionItem] == counts(new: 1, unchanged: 1, removed: 1))
        #expect(merge.applying(to: existing).dailyNutrition == incoming.dailyNutrition)
    }

    @Test func cardioRemovedInANewerWorkoutIsDeleted() {
        let existing = BackupContents(workouts: [
            Build.workout(1, cardio: [Build.cardio(20), Build.cardio(21)], at: 10),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, cardio: [Build.cardio(21)], at: 50),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.cardio] == counts(unchanged: 1, removed: 1))
        #expect(merge.summary[.workout] == counts(updated: 1))
        #expect(merge.applying(to: existing).workouts.first?.cardio.map(\.id) == [Fixed.uuid(21)])
        #expect(merge.deletedStandaloneCardioIDs.isEmpty)
    }

    @Test func childrenOfAParentOnlyTheStoreHasAreUntouched() {
        let existing = BackupContents(workouts: [Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100)])])])
        let incoming = BackupContents(workouts: [Build.workout(2, exercises: [Build.exercise(20, sets: [Build.set(200)])])])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.workout] == counts(new: 1))
        #expect(merge.summary[.set] == counts(new: 1))
        #expect(merge.summary.total.removed == 0)
        #expect(merge.upserts.workouts == incoming.workouts)
        #expect(merge.applying(to: existing).allSets.map(\.id) == [Fixed.uuid(100), Fixed.uuid(200)])
    }

    // MARK: Records that change their parent

    @Test func aSetMovedToAnotherExerciseEndsUpThereOnce() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [
                Build.exercise(10, order: 0, sets: [Build.set(100, order: 0), Build.set(101, order: 1)], at: 10),
                Build.exercise(11, order: 1, sets: [], at: 10),
            ]),
        ])
        // Set 101 was logged under the wrong exercise and moved; the set and both exercises were touched.
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [
                Build.exercise(10, order: 0, sets: [Build.set(100, order: 0)], at: 50),
                Build.exercise(11, order: 1, sets: [Build.set(101, order: 0, at: 50)], at: 50),
            ]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        let result = merge.applying(to: existing)
        #expect(result.workouts == incoming.workouts)
        #expect(result.allIDs(of: .set).count == 2)
        #expect(merge.summary[.set] == counts(updated: 1, unchanged: 1))
        #expect(merge.summary[.set].removed == 0)
        #expect(merge.summary[.workoutExercise] == counts(updated: 2))
    }

    @Test func aSetMovedInTheBackupButEditedLaterInTheStoreStaysWhereTheStoreHasIt() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [
                Build.exercise(10, order: 0, sets: [Build.set(100, reps: 12, at: 90)]),
                Build.exercise(11, order: 1, sets: []),
            ]),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [
                Build.exercise(10, order: 0, sets: []),
                Build.exercise(11, order: 1, sets: [Build.set(100, reps: 10, at: 50)]),
            ]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(!merge.hasChanges)
        #expect(merge.summary[.set] == counts(skipped: 1))
        #expect(merge.applying(to: existing) == existing.canonicalized())
    }

    @Test func aSetMovedToAnotherWorkoutIsNeverDuplicated() {
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100)])]),
            Build.workout(2, exercises: [Build.exercise(20, sets: [])]),
        ])
        // Only workout 2 is in the backup, with the set under it in a newer version.
        let incoming = BackupContents(workouts: [
            Build.workout(2, exercises: [Build.exercise(20, sets: [Build.set(100, at: 50)], at: 50)]),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        let result = merge.applying(to: existing)
        #expect(result.allIDs(of: .set) == [Fixed.uuid(100)])
        #expect(result.workouts[0].exercises[0].sets.isEmpty)
        #expect(result.workouts[1].exercises[0].sets.map(\.id) == [Fixed.uuid(100)])
        // Workout 1 is not in the backup but loses the set, so it is written too.
        #expect(merge.summary[.workout] == counts(updated: 2))
        #expect(merge.upserts.workouts.map(\.id) == [Fixed.uuid(1), Fixed.uuid(2)])
        #expect(merge.summary[.set] == counts(updated: 1))
    }

    @Test func aPlanDayMovedToAnotherPlanTakesItsItemsAlong() {
        let existing = BackupContents(plans: [
            Build.plan(1, days: [Build.day(10, items: [Build.item(100)])], at: 10),
            Build.plan(2, isActive: false, days: [], at: 10),
        ])
        let incoming = BackupContents(plans: [
            Build.plan(1, days: [], at: 50),
            Build.plan(2, isActive: false, days: [Build.day(10, items: [Build.item(100)], at: 50)], at: 50),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        let result = merge.applying(to: existing)
        #expect(result.plans == incoming.plans)
        #expect(merge.summary[.planDay] == counts(updated: 1))
        #expect(merge.summary[.planItem] == counts(unchanged: 1))
        #expect(merge.summary[.plan] == counts(updated: 2))
    }

    @Test func anIncomingMoveIntoASkippedParentLeavesTheRecordWhereItIs() {
        // The backup moves set 100 into a new exercise 11, but the store's workout is newer, so
        // exercise 11 is not added. The set must not get lost.
        let existing = BackupContents(workouts: [
            Build.workout(1, exercises: [Build.exercise(10, sets: [Build.set(100, reps: 10, at: 10)])], at: 90),
        ])
        let incoming = BackupContents(workouts: [
            Build.workout(1, exercises: [
                Build.exercise(10, order: 0, sets: []),
                Build.exercise(11, order: 1, sets: [Build.set(100, reps: 12, at: 50)], at: 50),
            ], at: 20),
        ])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(!merge.hasChanges)
        #expect(merge.applying(to: existing) == existing.canonicalized())
        #expect(merge.summary[.set] == counts(skipped: 1))
        #expect(merge.summary[.workoutExercise] == counts(unchanged: 1, skipped: 1))
        #expect(merge.summary[.workout] == counts(skipped: 1))
    }

    // MARK: Cardio inside and outside workouts

    @Test func standAloneCardioMovedIntoAWorkoutIsDeletedFromTheTopLevel() {
        let existing = BackupContents(
            workouts: [Build.workout(1, at: 10)],
            cardio: [Build.cardio(20, at: 10), Build.cardio(21, at: 10)]
        )
        let incoming = BackupContents(
            workouts: [Build.workout(1, cardio: [Build.cardio(20, at: 50)], at: 50)],
            cardio: [Build.cardio(21, at: 10)]
        )
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.deletedStandaloneCardioIDs == [Fixed.uuid(20)])
        #expect(merge.summary[.cardio] == counts(updated: 1, unchanged: 1))
        #expect(merge.upserts.cardio.isEmpty)
        #expect(merge.upserts.workouts.first?.cardio.map(\.id) == [Fixed.uuid(20)])
        let result = merge.applying(to: existing)
        #expect(result.cardio.map(\.id) == [Fixed.uuid(21)])
        #expect(result.workouts.first?.cardio.first?.workoutID == Fixed.uuid(1))
        #expect(result.allIDs(of: .cardio).count == 2)
    }

    @Test func cardioTakenOutOfAWorkoutBecomesStandAlone() {
        let existing = BackupContents(workouts: [Build.workout(1, cardio: [Build.cardio(20, at: 10)], at: 10)])
        let incoming = BackupContents(workouts: [Build.workout(1, at: 50)], cardio: [Build.cardio(20, at: 50)])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.deletedStandaloneCardioIDs.isEmpty)
        #expect(merge.summary[.cardio] == counts(updated: 1))
        #expect(merge.upserts.cardio.map(\.id) == [Fixed.uuid(20)])
        #expect(merge.upserts.cardio.first?.workoutID == nil)
        #expect(merge.upserts.workouts.first?.cardio.isEmpty == true)
        let result = merge.applying(to: existing)
        #expect(result.cardio.map(\.id) == [Fixed.uuid(20)])
        #expect(result.workouts.first?.cardio.isEmpty == true)
    }

    @Test func aTopLevelCardioEntryThatNamesAWorkoutOfTheBackupIsMergedIntoIt() {
        let incoming = BackupContents(
            workouts: [Build.workout(1)],
            cardio: [Build.cardio(20, workoutID: Fixed.uuid(1))]
        )
        let merge = plan(incoming: incoming, existing: BackupContents())
        #expect(merge.upserts.cardio.isEmpty)
        #expect(merge.upserts.workouts.first?.cardio.map(\.id) == [Fixed.uuid(20)])
        #expect(merge.summary[.cardio] == counts(new: 1))
    }

    @Test func newerCardioInsideAnUnchangedWorkoutIsUpdated() {
        let existing = BackupContents(workouts: [Build.workout(1, cardio: [Build.cardio(20, minutes: 10, at: 10)])])
        let incoming = BackupContents(workouts: [Build.workout(1, cardio: [Build.cardio(20, minutes: 25, at: 50)])])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.cardio] == counts(updated: 1))
        #expect(merge.summary[.workout] == counts(updated: 1))
        #expect(merge.applying(to: existing).workouts.first?.cardio.map(\.minutes) == [25])
    }

    // MARK: Settings

    @Test func settingsOfTheBackupReplaceDifferentValues() {
        let existing = BackupContents(settings: ["unit": "kg", "sound": "bell", "onlyLocal": "1"])
        let incoming = BackupContents(settings: ["unit": "lb", "sound": "bell", "onlyBackup": "2"])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.setting] == counts(new: 1, updated: 1, unchanged: 1))
        #expect(merge.upserts.settings == ["unit": "lb", "onlyBackup": "2"])
        #expect(merge.hasChanges)
        #expect(merge.summary.entitiesWithChanges == [.setting])
        #expect(merge.applying(to: existing).settings == ["unit": "lb", "sound": "bell", "onlyLocal": "1", "onlyBackup": "2"])
        // The second time nothing is left to do.
        #expect(!plan(incoming: incoming, existing: merge.applying(to: existing)).hasChanges)
    }

    @Test func aBackupWithoutSettingsLeavesTheSettingsAlone() {
        let existing = BackupContents(settings: ["unit": "kg"])
        let merge = plan(incoming: BackupContents(), existing: existing)
        #expect(merge.summary[.setting] == MergeCounts())
        #expect(merge.applying(to: existing).settings == ["unit": "kg"])
    }

    // MARK: Shape of the plan

    @Test func documentAndContentsGiveTheSamePlan() {
        let document = BackupFixtures.smallDocument()
        let existing = BackupFixtures.largeDocument(workoutCount: 5).contents
        #expect(MergePlan.make(document: document, existing: existing) == MergePlan.make(incoming: document.contents, existing: existing))
    }

    @Test func upsertsHoldOnlyWhatChanges() {
        let document = BackupFixtures.largeDocument(workoutCount: 20).canonicalized()
        var incoming = document.contents
        incoming.workouts[3].exercises[1].sets[0].reps = 77
        incoming.workouts[3].exercises[1].sets[0].updatedAt = Fixed.time(1e7)
        incoming.savedFoods[2].name = "Synthetic renamed"
        incoming.savedFoods[2].updatedAt = Fixed.time(1e7)
        let merge = plan(incoming: incoming, existing: document.contents)
        #expect(merge.upserts.workouts.map(\.id) == [document.workouts[3].id])
        #expect(merge.upserts.savedFoods.map(\.name) == ["Synthetic renamed"])
        #expect(merge.upserts.exercises.isEmpty)
        #expect(merge.upserts.plans.isEmpty)
        #expect(merge.upserts.bodyMeasurements.isEmpty)
        #expect(merge.upserts.settings.isEmpty)
        #expect(merge.summary[.set].updated == 1)
        #expect(merge.summary[.workout].updated == 1)
        #expect(merge.summary[.savedFood].updated == 1)
        #expect(merge.summary.total.changes == 4)
        #expect(merge.summary.entitiesWithChanges == [.workout, .workoutExercise, .set, .savedFood])
    }

    @Test func upsertsAreInNormalForm() {
        let document = BackupFixtures.largeDocument(workoutCount: 10)
        var random = SyntheticRandom(seed: 61)
        let merge = plan(incoming: document.contents.shuffled(using: &random), existing: BackupContents())
        #expect(merge.upserts == merge.upserts.canonicalized())
        #expect(merge.upserts == document.contents.canonicalized())
    }

    @Test func duplicatesInTheBackupAreMergedBeforeComparing() {
        let incoming = BackupContents(savedFoods: [Build.food(1, name: "older", at: 10), Build.food(1, name: "newer", at: 20)])
        let merge = plan(incoming: incoming, existing: BackupContents())
        #expect(merge.summary[.savedFood] == counts(new: 1))
        #expect(merge.upserts.savedFoods.map(\.name) == ["newer"])
    }

    @Test func duplicatesInTheStoreAreMergedBeforeComparing() {
        let existing = BackupContents(savedFoods: [Build.food(1, name: "older", at: 10), Build.food(1, name: "newer", at: 20)])
        let incoming = BackupContents(savedFoods: [Build.food(1, name: "between", at: 15)])
        let merge = plan(incoming: incoming, existing: existing)
        #expect(merge.summary[.savedFood] == counts(skipped: 1))
        #expect(merge.applying(to: existing).savedFoods.map(\.name) == ["newer"])
    }

    @Test func theInitializerStoresItsParts() {
        var summary = MergeSummary()
        summary[.set] = counts(new: 2)
        let merge = MergePlan(summary: summary, upserts: BackupContents(savedFoods: [Build.food(1)]), deletedStandaloneCardioIDs: [Fixed.uuid(5)])
        #expect(merge.summary == summary)
        #expect(merge.upserts.savedFoods.count == 1)
        #expect(merge.deletedStandaloneCardioIDs == [Fixed.uuid(5)])
        #expect(merge.hasChanges)
        #expect(!MergePlan(summary: MergeSummary(), upserts: BackupContents()).hasChanges)
        requireSendable(MergePlan.self)
    }

    @Test func applyingInsertsReplacesAndDeletes() {
        let existing = BackupContents(
            cardio: [Build.cardio(20), Build.cardio(21)],
            savedFoods: [Build.food(1, name: "one"), Build.food(2, name: "two")],
            settings: ["a": "1"]
        )
        let merge = MergePlan(
            summary: MergeSummary(),
            upserts: BackupContents(savedFoods: [Build.food(2, name: "two, replaced"), Build.food(3, name: "three")], settings: ["b": "2"]),
            deletedStandaloneCardioIDs: [Fixed.uuid(20)]
        )
        let result = merge.applying(to: existing)
        #expect(result.savedFoods.map(\.name) == ["one", "three", "two, replaced"])
        #expect(result.cardio.map(\.id) == [Fixed.uuid(21)])
        #expect(result.settings == ["a": "1", "b": "2"])
    }
}

// MARK: - Counts

@Suite("Backup: merge counts")
struct MergeSummaryTests {
    @Test func countsStartAtZeroAndAddUp() {
        #expect(MergeCounts() == counts())
        #expect(!MergeCounts().hasChanges)
        let sum = counts(new: 1, updated: 2, unchanged: 3, skipped: 4, removed: 5) + counts(new: 10, updated: 20, unchanged: 30, skipped: 40, removed: 50)
        #expect(sum == counts(new: 11, updated: 22, unchanged: 33, skipped: 44, removed: 55))
        #expect(sum.changes == 88)
        #expect(sum.hasChanges)
    }

    @Test func unchangedAndSkippedAreNotChanges() {
        #expect(!counts(unchanged: 5, skipped: 7).hasChanges)
        #expect(counts(unchanged: 5, skipped: 7).changes == 0)
        #expect(counts(new: 1).hasChanges)
        #expect(counts(updated: 1).hasChanges)
        #expect(counts(removed: 1).hasChanges)
    }

    @Test func summaryReadsZeroForKindsItDoesNotKnow() {
        var summary = MergeSummary()
        #expect(summary[.set] == MergeCounts())
        #expect(!summary.hasChanges)
        #expect(summary.total == MergeCounts())
        #expect(summary.entitiesWithChanges.isEmpty)

        summary[.set] = counts(new: 3)
        summary[.workout] = counts(unchanged: 2, skipped: 1)
        summary[.exercise] = counts(removed: 1)
        #expect(summary.total == counts(new: 3, unchanged: 2, skipped: 1, removed: 1))
        #expect(summary.hasChanges)
        #expect(summary.entitiesWithChanges == [.exercise, .set])
    }

    @Test func summariesWithTheSameCountsAreEqual() {
        var first = MergeSummary()
        first[.set] = counts(new: 1)
        first[.workout] = MergeCounts()
        let second = MergeSummary([.set: counts(new: 1), .plan: MergeCounts()])
        #expect(first == second)
        #expect(first.hashValue == second.hashValue)
        first[.set] = MergeCounts()
        #expect(first == MergeSummary())
    }

    @Test func entitiesCoverEveryKindOfRecord() {
        #expect(MergeEntity.allCases.count == 14)
        #expect(Set(MergeEntity.allCases.map(\.rawValue)).count == 14)
        #expect(MergeEntity.allCases.first == .exercise)
        #expect(MergeEntity.allCases.last == .setting)
    }
}

// MARK: - Properties over random edits

/// Makes random edits to a copy of some records, the way two devices drift apart.
private struct Editor {
    var random: SyntheticRandom
    /// Whether a parent is touched when a child is added to it or removed from it (what the app
    /// does), or left alone (what a careless writer might do).
    var touchesParents: Bool
    /// The next free `order` value. Each editor has its own range, so that two children added on
    /// different sides never tie (ties are broken by array position, which a shuffle changes).
    private var nextFreeOrder: Int

    init(seed: UInt64, touchesParents: Bool) {
        random = SyntheticRandom(seed: seed)
        self.touchesParents = touchesParents
        nextFreeOrder = 1000 * Int(seed)
    }

    /// A time after everything in the synthetic history; the two sides get interleaved times.
    private mutating func stamp() -> Date {
        Fixed.time(1e6 + Double(random.int(0...100_000)) / 8)
    }

    private mutating func nextOrder() -> Int {
        nextFreeOrder += 1
        return nextFreeOrder
    }

    mutating func edit(_ original: BackupContents) -> BackupContents {
        var contents = original.canonicalized()

        // Fields of records without children.
        for _ in 0..<6 {
            let index = random.int(0...(contents.exercises.count - 1))
            contents.exercises[index].name += "*"
            contents.exercises[index].updatedAt = stamp()
        }
        for _ in 0..<10 {
            let index = random.int(0...(contents.bodyMeasurements.count - 1))
            contents.bodyMeasurements[index].value += 0.5
            contents.bodyMeasurements[index].updatedAt = stamp()
        }
        if random.chance(0.5) {
            contents.goals[0].dailyProteinGrams = Double(random.int(120...200))
            contents.goals[0].updatedAt = stamp()
        }

        // Workouts: headers, sets, exercises, cardio.
        for _ in 0..<40 {
            let workoutIndex = random.int(0...(contents.workouts.count - 1))
            var workout = contents.workouts[workoutIndex]
            switch random.int(0...9) {
            case 0:
                workout.notes += " edited"
                workout.updatedAt = stamp()
            case 1, 2:
                // Edit a set.
                guard !workout.exercises.isEmpty else { break }
                let exerciseIndex = random.int(0...(workout.exercises.count - 1))
                guard !workout.exercises[exerciseIndex].sets.isEmpty else { break }
                let setIndex = random.int(0...(workout.exercises[exerciseIndex].sets.count - 1))
                workout.exercises[exerciseIndex].sets[setIndex].reps = random.int(1...30)
                workout.exercises[exerciseIndex].sets[setIndex].rir = random.chance(0.3) ? nil : 2.5
                workout.exercises[exerciseIndex].sets[setIndex].updatedAt = stamp()
            case 3:
                // Delete a set.
                guard !workout.exercises.isEmpty else { break }
                let exerciseIndex = random.int(0...(workout.exercises.count - 1))
                guard !workout.exercises[exerciseIndex].sets.isEmpty else { break }
                workout.exercises[exerciseIndex].sets.remove(at: random.int(0...(workout.exercises[exerciseIndex].sets.count - 1)))
                if touchesParents { workout.exercises[exerciseIndex].updatedAt = stamp() }
            case 4:
                // Add a set.
                guard !workout.exercises.isEmpty else { break }
                let exerciseIndex = random.int(0...(workout.exercises.count - 1))
                workout.exercises[exerciseIndex].sets.append(
                    SetRecord(id: random.uuid(), order: nextOrder(), weightKg: 50, reps: 8, rir: nil, updatedAt: stamp())
                )
                if touchesParents { workout.exercises[exerciseIndex].updatedAt = stamp() }
            case 5:
                // Delete an exercise with its sets.
                guard !workout.exercises.isEmpty else { break }
                workout.exercises.remove(at: random.int(0...(workout.exercises.count - 1)))
                if touchesParents { workout.updatedAt = stamp() }
            case 6:
                // Add an exercise with a set.
                workout.exercises.append(WorkoutExerciseRecord(
                    id: random.uuid(), exerciseID: contents.exercises[0].id, order: nextOrder(), plannedSets: 3, repMin: 8,
                    repMax: 12, restSeconds: 120, stepKg: 2.5, isFromPlan: false,
                    sets: [SetRecord(id: random.uuid(), order: 0, weightKg: 20, reps: 15, updatedAt: stamp())],
                    updatedAt: stamp()
                ))
                if touchesParents { workout.updatedAt = stamp() }
            case 7:
                // Move a set to another exercise of the workout.
                guard workout.exercises.count >= 2 else { break }
                let from = random.int(0...(workout.exercises.count - 1))
                let to = (from + 1) % workout.exercises.count
                guard !workout.exercises[from].sets.isEmpty else { break }
                var moved = workout.exercises[from].sets.removeLast()
                moved.order = nextOrder()
                moved.updatedAt = stamp()
                workout.exercises[to].sets.append(moved)
                if touchesParents {
                    workout.exercises[from].updatedAt = stamp()
                    workout.exercises[to].updatedAt = stamp()
                }
            case 8:
                // Take cardio out of the workout, or delete it.
                guard !workout.cardio.isEmpty else { break }
                var entry = workout.cardio.removeLast()
                if touchesParents { workout.updatedAt = stamp() }
                if random.chance(0.5) {
                    entry.workoutID = nil
                    entry.updatedAt = stamp()
                    contents.cardio.append(entry)
                }
            default:
                // Put a stand-alone cardio entry into the workout.
                guard !contents.cardio.isEmpty else { break }
                var entry = contents.cardio.remove(at: random.int(0...(contents.cardio.count - 1)))
                entry.workoutID = workout.id
                entry.updatedAt = stamp()
                workout.cardio.append(entry)
                if touchesParents { workout.updatedAt = stamp() }
            }
            contents.workouts[workoutIndex] = workout
        }

        // Whole records deleted and added.
        for _ in 0..<2 where contents.workouts.count > 3 {
            contents.workouts.remove(at: random.int(0...(contents.workouts.count - 1)))
        }
        // A new workout is started, which the app allows only once the open one is finished: each
        // side has one open workout, and they are different ones.
        for index in contents.workouts.indices where contents.workouts[index].status == .open {
            let finished = stamp()
            contents.workouts[index].status = .done
            contents.workouts[index].endedAt = finished
            contents.workouts[index].updatedAt = finished
        }
        contents.workouts.append(WorkoutRecord(
            id: random.uuid(), name: "Synthetic added", colorHex: "#000000", startedAt: stamp(), status: .open,
            exercises: [WorkoutExerciseRecord(
                id: random.uuid(), exerciseID: contents.exercises[1].id, order: 0, plannedSets: 2, repMin: 8, repMax: 12,
                restSeconds: 90, stepKg: 2.5, isFromPlan: false,
                sets: [SetRecord(id: random.uuid(), order: 0, weightKg: nil, reps: nil, updatedAt: stamp())],
                updatedAt: stamp()
            )],
            updatedAt: stamp()
        ))
        contents.bodyMeasurements.remove(at: random.int(0...(contents.bodyMeasurements.count - 1)))

        // Plans: days and items.
        for _ in 0..<8 {
            let planIndex = random.int(0...(contents.plans.count - 1))
            var plan = contents.plans[planIndex]
            guard !plan.days.isEmpty else { continue }
            let dayIndex = random.int(0...(plan.days.count - 1))
            switch random.int(0...4) {
            case 0:
                plan.name += "*"
                plan.updatedAt = stamp()
            case 1:
                guard !plan.days[dayIndex].items.isEmpty else { break }
                plan.days[dayIndex].items[0].plannedSets = random.int(1...6)
                plan.days[dayIndex].items[0].updatedAt = stamp()
            case 2:
                guard !plan.days[dayIndex].items.isEmpty else { break }
                plan.days[dayIndex].items.removeLast()
                if touchesParents { plan.days[dayIndex].updatedAt = stamp() }
            case 3:
                plan.days[dayIndex].items.append(PlanItemRecord(
                    id: random.uuid(), exerciseID: contents.exercises[2].id, order: nextOrder(), plannedSets: 3, updatedAt: stamp()
                ))
                if touchesParents { plan.days[dayIndex].updatedAt = stamp() }
            default:
                // Move a day to the other plan, or delete it.
                var day = plan.days.remove(at: dayIndex)
                if touchesParents { plan.updatedAt = stamp() }
                if random.chance(0.6) {
                    let other = (planIndex + 1) % contents.plans.count
                    day.sortOrder = nextOrder()
                    day.updatedAt = stamp()
                    contents.plans[planIndex] = plan
                    contents.plans[other].days.append(day)
                    if touchesParents { contents.plans[other].updatedAt = stamp() }
                    continue
                }
            }
            contents.plans[planIndex] = plan
        }

        // Nutrition days and items.
        for _ in 0..<10 {
            let dayIndex = random.int(0...(contents.dailyNutrition.count - 1))
            var day = contents.dailyNutrition[dayIndex]
            switch random.int(0...2) {
            case 0:
                day.steps = random.int(1000...20_000)
                day.updatedAt = stamp()
            case 1:
                guard !day.items.isEmpty else { break }
                day.items.removeLast()
                if touchesParents { day.updatedAt = stamp() }
            default:
                day.items.append(NutritionItemRecord(id: random.uuid(), name: "Synthetic added", proteinGrams: nil, loggedAt: stamp(), updatedAt: stamp()))
                if touchesParents { day.updatedAt = stamp() }
            }
            contents.dailyNutrition[dayIndex] = day
        }

        contents.settings["edited\(random.int(0...3))"] = "value \(random.int(0...3))"
        if random.chance(0.5) { contents.settings["weightUnit"] = "lb" }

        // Another plan is made the active one, the way the app does it: the old one is switched
        // off and the new one on, each with its own time stamp.
        if random.chance(0.5), let active = contents.plans.firstIndex(where: \.isActive), contents.plans.count > 1 {
            let other = (active + 1) % contents.plans.count
            contents.plans[active].isActive = false
            contents.plans[active].updatedAt = stamp()
            contents.plans[other].isActive = true
            contents.plans[other].updatedAt = stamp()
        }
        return contents
    }
}

/// The versions of every record, taken apart: kind and UUID to the record without its children.
private func flatRecords(_ contents: BackupContents) -> [String: Set<AnyHashable>] {
    var result: [String: Set<AnyHashable>] = [:]
    func add<Record: LiftRecord>(_ kind: String, _ record: Record) {
        result[kind + record.id.uuidString, default: []].insert(AnyHashable(record))
    }
    for plan in contents.plans {
        var shell = plan
        shell.days = []
        add("plan", shell)
        for day in plan.days {
            var dayShell = day
            dayShell.items = []
            add("day", dayShell)
            day.items.forEach { add("item", $0) }
        }
    }
    for workout in contents.workouts {
        var shell = workout
        shell.exercises = []
        shell.cardio = []
        add("workout", shell)
        for exercise in workout.exercises {
            var exerciseShell = exercise
            exerciseShell.sets = []
            add("workoutExercise", exerciseShell)
            exercise.sets.forEach { add("set", $0) }
        }
        workout.cardio.forEach { add("cardio", $0) }
    }
    contents.cardio.forEach { add("cardio", $0) }
    contents.exercises.forEach { add("exercise", $0) }
    contents.bodyMeasurements.forEach { add("measurement", $0) }
    for day in contents.dailyNutrition {
        var shell = day
        shell.items = []
        add("nutritionDay", shell)
        day.items.forEach { add("nutritionItem", $0) }
    }
    contents.savedFoods.forEach { add("food", $0) }
    contents.goals.forEach { add("goal", $0) }
    return result
}

@Suite("Backup: merge properties")
struct MergePropertyTests {
    private static let base = BackupFixtures.largeDocument(seed: 77, workoutCount: 25).contents

    private func sides(seed: UInt64, touchesParents: Bool) -> (local: BackupContents, incoming: BackupContents) {
        var localEditor = Editor(seed: seed &* 2 &+ 1, touchesParents: touchesParents)
        var incomingEditor = Editor(seed: seed &* 2 &+ 2, touchesParents: touchesParents)
        return (localEditor.edit(Self.base), incomingEditor.edit(Self.base))
    }

    private static let seeds: [UInt64] = Array(1...30)

    @Test(arguments: seeds, [true, false])
    func mergingASecondTimeChangesNothing(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let first = MergePlan.make(incoming: incoming, existing: local)
        let merged = first.applying(to: local)
        let second = MergePlan.make(incoming: incoming, existing: merged)
        #expect(first.hasChanges)
        #expect(!second.hasChanges, "\(second.summary.entitiesWithChanges)")
        #expect(second.upserts.isEmpty)
        #expect(second.deletedStandaloneCardioIDs.isEmpty)
        #expect(second.summary.total.new == 0)
        #expect(second.summary.total.updated == 0)
        #expect(second.summary.total.removed == 0)
        #expect(second.applying(to: merged) == merged)
    }

    @Test(arguments: seeds, [true, false])
    func noUUIDEverExistsTwice(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merged = MergePlan.make(incoming: incoming, existing: local).applying(to: local)
        for entity in MergeEntity.allCases where entity != .setting {
            let ids = merged.allIDs(of: entity)
            #expect(Set(ids).count == ids.count, "\(entity)")
        }
        #expect(merged == merged.canonicalized())
    }

    @Test(arguments: seeds, [true, false])
    func everyMergedRecordIsOneOfTheTwoVersions(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merge = MergePlan.make(incoming: incoming, existing: local)
        var merged = merge.applying(to: local)
        // The one exception, which the merge names: a second active plan is switched off and a
        // second open workout is closed. Undone here, each must be one of the two versions again.
        let deactivated = Set(merge.deactivatedPlanIDs)
        let closed = Set(merge.closedWorkoutIDs)
        for index in merged.plans.indices where deactivated.contains(merged.plans[index].id) {
            #expect(!merged.plans[index].isActive)
            merged.plans[index].isActive = true
        }
        for index in merged.workouts.indices where closed.contains(merged.workouts[index].id) {
            #expect(merged.workouts[index].status == .done)
            #expect(merged.workouts[index].endedAt != nil)
            merged.workouts[index].status = .open
            merged.workouts[index].endedAt = nil
        }
        let localVersions = flatRecords(local)
        let incomingVersions = flatRecords(incoming)
        var invented = 0
        for (key, versions) in flatRecords(merged) {
            let known = (localVersions[key] ?? []).union(incomingVersions[key] ?? [])
            // Cardio carries its parent in a field, so a version is known in either place.
            if !versions.isSubset(of: known) { invented += 1 }
        }
        #expect(invented == 0)
    }

    @Test(arguments: seeds, [true, false])
    func atMostOnePlanIsActiveAndOneWorkoutOpenAfterAMerge(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        // Each side on its own is a state the app can be in.
        for side in [local, incoming] {
            #expect(side.plans.filter(\.isActive).count == 1)
            #expect(side.workouts.filter { $0.status == .open }.count == 1)
        }
        let merge = MergePlan.make(incoming: incoming, existing: local)
        let merged = merge.applying(to: local)
        // No plan at all is active when the newest version of each says so (one side switched to
        // a plan that the other side edited later); the merge never switches a plan on.
        let active = merged.plans.filter(\.isActive)
        #expect(active.count <= 1)
        let newest = MergePlan.make(incoming: incoming, existing: local, resolvingSingletons: false).applying(to: local)
        let activeByNewestVersion = newest.plans.filter(\.isActive)
        #expect(active.isEmpty == activeByNewestVersion.isEmpty)
        if let stays = active.first {
            #expect(activeByNewestVersion.allSatisfy { $0.updatedAt <= stays.updatedAt })
            #expect(Set(merge.deactivatedPlanIDs) == Set(activeByNewestVersion.map(\.id)).subtracting([stays.id]))
        }
        #expect(merged.workouts.filter { $0.status == .open }.count == 1)
        // The store's own open workout and active plan are the ones that stay.
        let localOpen = local.workouts.first { $0.status == .open }?.id
        #expect(merged.workouts.first { $0.status == .open }?.id == localOpen)
        #expect(!merge.closedWorkoutIDs.contains { $0 == localOpen })
        #expect(Set(merge.closedWorkoutIDs).count == merge.closedWorkoutIDs.count)
        #expect(Set(merge.deactivatedPlanIDs).count == merge.deactivatedPlanIDs.count)
        // Every record the merge names is written by the plan.
        #expect(Set(merge.closedWorkoutIDs).isSubset(of: Set(merge.upserts.workouts.map(\.id))))
        #expect(Set(merge.deactivatedPlanIDs).isSubset(of: Set(merge.upserts.plans.map(\.id))))
        #expect(merge.closedWorkoutIDs.count == 1)
    }

    @Test(arguments: seeds, [true, false])
    func theNewerVersionOfEveryRecordThatSurvivesIsKept(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merged = MergePlan.make(incoming: incoming, existing: local).applying(to: local)

        // Records without a parent: always the newest version.
        let localExercises = Dictionary(uniqueKeysWithValues: local.exercises.map { ($0.id, $0) })
        let incomingExercises = Dictionary(uniqueKeysWithValues: incoming.exercises.map { ($0.id, $0) })
        for exercise in merged.exercises {
            let newest = [localExercises[exercise.id], incomingExercises[exercise.id]].compactMap { $0 }.map(\.updatedAt).max()
            #expect(exercise.updatedAt == newest)
        }
        let localWorkouts = Dictionary(uniqueKeysWithValues: local.workouts.map { ($0.id, $0) })
        let incomingWorkouts = Dictionary(uniqueKeysWithValues: incoming.workouts.map { ($0.id, $0) })
        for workout in merged.workouts {
            let newest = [localWorkouts[workout.id], incomingWorkouts[workout.id]].compactMap { $0 }.map(\.updatedAt).max()
            #expect(workout.updatedAt == newest)
        }

        // Sets: the newest version, whenever the exercises both versions sit under are still there.
        func parents(_ contents: BackupContents) -> [UUID: UUID] {
            var result: [UUID: UUID] = [:]
            for exercise in contents.workouts.flatMap(\.exercises) {
                for set in exercise.sets { result[set.id] = exercise.id }
            }
            return result
        }
        let localSets = Dictionary(uniqueKeysWithValues: local.allSets.map { ($0.id, $0) })
        let incomingSets = Dictionary(uniqueKeysWithValues: incoming.allSets.map { ($0.id, $0) })
        let localParents = parents(local)
        let incomingParents = parents(incoming)
        let mergedExercises = Set(merged.workouts.flatMap(\.exercises).map(\.id))
        var wrong = 0
        var compared = 0
        for set in merged.allSets {
            guard let mine = localSets[set.id], let theirs = incomingSets[set.id],
                  let myParent = localParents[set.id], let theirParent = incomingParents[set.id],
                  mergedExercises.contains(myParent), mergedExercises.contains(theirParent) else { continue }
            compared += 1
            if set.updatedAt != max(mine.updatedAt, theirs.updatedAt) { wrong += 1 }
        }
        #expect(wrong == 0)
        #expect(compared > 300)
    }

    @Test(arguments: seeds, [true, false])
    func topLevelRecordsOfTheStoreAreNeverLost(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merged = MergePlan.make(incoming: incoming, existing: local).applying(to: local)
        for entity in [MergeEntity.exercise, .plan, .workout, .bodyMeasurement, .dailyNutrition, .savedFood, .goal] {
            #expect(Set(merged.allIDs(of: entity)) == Set(local.allIDs(of: entity)).union(incoming.allIDs(of: entity)), "\(entity)")
        }
        for (key, value) in local.settings where incoming.settings[key] == nil {
            #expect(merged.settings[key] == value)
        }
        for (key, value) in incoming.settings {
            #expect(merged.settings[key] == value)
        }
    }

    @Test(arguments: seeds, [true, false])
    func countsAgreeWithTheUpserts(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merge = MergePlan.make(incoming: incoming, existing: local)
        let summary = merge.summary
        #expect(summary[.exercise].new + summary[.exercise].updated == merge.upserts.exercises.count)
        #expect(summary[.plan].new + summary[.plan].updated == merge.upserts.plans.count)
        #expect(summary[.workout].new + summary[.workout].updated == merge.upserts.workouts.count)
        #expect(summary[.bodyMeasurement].new + summary[.bodyMeasurement].updated == merge.upserts.bodyMeasurements.count)
        #expect(summary[.dailyNutrition].new + summary[.dailyNutrition].updated == merge.upserts.dailyNutrition.count)
        #expect(summary[.savedFood].new + summary[.savedFood].updated == merge.upserts.savedFoods.count)
        #expect(summary[.goal].new + summary[.goal].updated == merge.upserts.goals.count)
        #expect(summary[.setting].new + summary[.setting].updated == merge.upserts.settings.count)
        // Every record of the backup is counted exactly once.
        for entity in [MergeEntity.exercise, .planItem, .set, .cardio, .bodyMeasurement, .nutritionItem, .savedFood, .goal, .setting] {
            let counted = summary[entity].new + summary[entity].updated + summary[entity].unchanged + summary[entity].skippedLocalNewer
            #expect(counted == incoming.count(of: entity), "\(entity)")
        }
        // Parents can also be counted when they are not in the backup but lose a child to a move.
        for entity in [MergeEntity.plan, .planDay, .workout, .workoutExercise, .dailyNutrition] {
            let counted = summary[entity].new + summary[entity].updated + summary[entity].unchanged + summary[entity].skippedLocalNewer
            #expect(counted >= incoming.count(of: entity), "\(entity)")
        }
    }

    @Test(arguments: seeds, [true, false])
    func recordCountsFollowFromTheSummary(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merge = MergePlan.make(incoming: incoming, existing: local)
        let merged = merge.applying(to: local)
        for entity in MergeEntity.allCases {
            #expect(
                merged.count(of: entity) == local.count(of: entity) + merge.summary[entity].new - merge.summary[entity].removed,
                "\(entity)"
            )
        }
    }

    @Test(arguments: seeds, [true, false])
    func hasChangesSaysWhetherTheStoreWouldChange(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        let merge = MergePlan.make(incoming: incoming, existing: local)
        #expect(merge.hasChanges == (merge.applying(to: local) != local.canonicalized()))
        // And the other way round, where the store is ahead in other places.
        let back = MergePlan.make(incoming: local, existing: incoming)
        #expect(back.hasChanges == (back.applying(to: incoming) != incoming.canonicalized()))
        // Merging something into itself never changes it.
        let same = MergePlan.make(incoming: local, existing: local)
        #expect(!same.hasChanges)
        #expect(same.summary.total.skippedLocalNewer == 0)
    }

    @Test(arguments: seeds, [true, false])
    func thePlanDoesNotDependOnTheOrderOfEitherSide(seed: UInt64, touchesParents: Bool) {
        let (local, incoming) = sides(seed: seed, touchesParents: touchesParents)
        var random = SyntheticRandom(seed: seed &+ 1000)
        let plain = MergePlan.make(incoming: incoming, existing: local)
        let shuffled = MergePlan.make(incoming: incoming.shuffled(using: &random), existing: local.shuffled(using: &random))
        #expect(plain == shuffled)
    }

    @Test(arguments: seeds)
    func whenParentsAreTouchedTheSurvivingChildrenAreThoseOfTheNewerParent(seed: UInt64) {
        let (local, incoming) = sides(seed: seed, touchesParents: true)
        let merged = MergePlan.make(incoming: incoming, existing: local).applying(to: local)
        let localExercises = Dictionary(uniqueKeysWithValues: local.workouts.flatMap(\.exercises).map { ($0.id, $0) })
        let incomingExercises = Dictionary(uniqueKeysWithValues: incoming.workouts.flatMap(\.exercises).map { ($0.id, $0) })
        var wrong = 0
        for exercise in merged.workouts.flatMap(\.exercises) {
            guard let mine = localExercises[exercise.id], let theirs = incomingExercises[exercise.id] else { continue }
            let ids = Set(exercise.sets.map(\.id))
            if theirs.updatedAt > mine.updatedAt {
                // The backup's list stands: nothing that only the store had under it remains.
                let onlyMine = Set(mine.sets.map(\.id)).subtracting(incoming.allSets.map(\.id))
                if !ids.isDisjoint(with: onlyMine) { wrong += 1 }
            } else if mine.updatedAt > theirs.updatedAt {
                // The store's list stands: nothing that only the backup had under it was added.
                let onlyTheirs = Set(theirs.sets.map(\.id)).subtracting(local.allSets.map(\.id))
                if !ids.isDisjoint(with: onlyTheirs) { wrong += 1 }
            }
        }
        #expect(wrong == 0)
    }
}
