import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

@MainActor
@Suite("LiftData BackupStore")
struct LiftDataBackupStoreTests {
    /// A document that holds `contents`.
    private func document(_ contents: BackupContents) -> BackupDocument {
        BackupDocument(exportedAt: Sample.time(500_000), appVersion: "test", contents: contents)
    }

    /// Writes `existing` into a new store, restores `incoming` over it and checks what must hold
    /// for every restore: making the plan changes nothing, the store afterwards equals the
    /// reference `MergePlan.applying(to:)`, and a second restore of the same backup has no changes.
    @discardableResult
    private func restore(
        _ incoming: BackupContents,
        over existing: BackupContents,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> (plan: MergePlan, after: BackupContents, store: TestStore) {
        let store = try TestStore()
        try store.write(existing)
        let backup = BackupStore(context: store.context)
        let before = try backup.contents()
        #expect(before == existing.canonicalized(), sourceLocation: sourceLocation)

        let plan = try backup.mergePlan(for: document(incoming))
        #expect(!store.context.hasChanges, sourceLocation: sourceLocation)
        #expect(try store.saved.contents() == before, sourceLocation: sourceLocation)

        try backup.apply(plan)
        #expect(!store.context.hasChanges, sourceLocation: sourceLocation)
        let after = try store.saved.contents()
        #expect(after == plan.applying(to: before), sourceLocation: sourceLocation)
        #expect(try backup.contents() == after, sourceLocation: sourceLocation)

        let second = try backup.mergePlan(for: document(incoming))
        #expect(!second.hasChanges, sourceLocation: sourceLocation)
        try backup.apply(second)
        #expect(try store.saved.contents() == after, sourceLocation: sourceLocation)
        return (plan, after, store)
    }

    // MARK: Export

    @Test("An empty store exports an empty document with the current schema version")
    func exportEmpty() throws {
        let store = try TestStore()
        let document = try BackupStore(context: store.context).exportDocument(now: Sample.time(7), appVersion: "9.9 (9)")
        #expect(document.schemaVersion == BackupDocument.currentSchemaVersion)
        #expect(document.exportedAt == Sample.time(7))
        #expect(document.appVersion == "9.9 (9)")
        #expect(document.contents.isEmpty)
    }

    @Test("The export holds every record of the store, in normal form")
    func exportEverything() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let backup = BackupStore(context: store.context)
        #expect(try backup.contents() == Sample.everything)
        let document = try backup.exportDocument(now: Sample.time(7), appVersion: "1.0 (1)")
        #expect(document.contents == Sample.everything)
        #expect(document.canonicalized() == document)
        for entity in MergeEntity.allCases {
            #expect(document.contents.count(of: entity) == Sample.everything.count(of: entity))
        }
    }

    @Test("Export, wipe, restore, export: the second document is identical except for exportedAt")
    func exportRestoreExport() throws {
        let first = try TestStore()
        try first.write(Sample.everything)
        let exported = try BackupStore(context: first.context).exportDocument(now: Sample.time(1), appVersion: "1.0 (1)")

        let second = try TestStore()
        #expect(try second.saved.contents().isEmpty)
        let backup = BackupStore(context: second.context)
        let plan = try backup.restore(exported)
        #expect(plan.hasChanges)
        for entity in MergeEntity.allCases where entity != .setting {
            #expect(plan.summary[entity].new == Sample.everything.count(of: entity))
            #expect(plan.summary[entity].updated == 0 && plan.summary[entity].removed == 0)
        }
        #expect(try second.savedCounts() == Sample.everythingCounts)

        let again = try BackupStore(context: second.saved.context).exportDocument(now: Sample.time(2), appVersion: "1.0 (1)")
        #expect(again.exportedAt != exported.exportedAt)
        #expect(again.contents == exported.contents)
        var sameTime = again
        sameTime.exportedAt = exported.exportedAt
        #expect(sameTime == exported)
    }

    @Test("The same round trip through the JSON of a backup file gives the same bytes")
    func exportRestoreExportThroughJSON() throws {
        let first = try TestStore()
        try first.write(Sample.everything)
        let data = try BackupStore(context: first.context).exportData(now: Sample.time(1), appVersion: "1.0 (1)")

        let second = try TestStore()
        let backup = BackupStore(context: second.context)
        try backup.restore(BackupCoder.decode(data))
        #expect(try second.saved.contents() == Sample.everything)
        #expect(try backup.exportData(now: Sample.time(1), appVersion: "1.0 (1)") == data)

        let later = try backup.exportData(now: Sample.time(2), appVersion: "1.0 (1)")
        #expect(later != data)
        var decoded = try BackupCoder.decode(later)
        #expect(decoded.exportedAt == Sample.time(2))
        decoded.exportedAt = Sample.time(1)
        #expect(try BackupCoder.encode(decoded) == data)
    }

    @Test("The seeded library and example plan survive export and restore")
    func seededDataRoundTrip() throws {
        let first = try TestStore()
        try SeedStore(context: first.context).install(examplePlan: true)
        let exported = try BackupStore(context: first.context).exportDocument(now: Sample.time(1), appVersion: "1.0 (1)")
        #expect(exported.exercises.count == SeedData.exerciseIDs.count)
        #expect(exported.plans.count == 1)

        let second = try TestStore()
        try BackupStore(context: second.context).restore(exported)
        #expect(try second.saved.contents() == exported.contents)
        let plan = try #require(try second.saved.models(Plan.self).first)
        for day in plan.orderedDays {
            #expect(!day.orderedItems.isEmpty)
            #expect(day.orderedItems.allSatisfy { $0.exercise?.uuid == $0.exerciseID })
        }
    }

    @Test("The app version in the header is \"version (build)\" of the bundle")
    func appVersion() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let version = try #require(info["CFBundleShortVersionString"] as? String)
        let build = try #require(info["CFBundleVersion"] as? String)
        #expect(BackupStore.appVersion() == "\(version) (\(build))")
        let store = try TestStore()
        #expect(try BackupStore(context: store.context).exportDocument().appVersion == "\(version) (\(build))")

        let both = try ScratchBundle(info: ["CFBundleShortVersionString": "2.5", "CFBundleVersion": "41"])
        let versionOnly = try ScratchBundle(info: ["CFBundleShortVersionString": "2.5"])
        let buildOnly = try ScratchBundle(info: ["CFBundleVersion": "41"])
        let neither = try ScratchBundle(info: ["CFBundleName": "Nothing"])
        defer {
            both.remove()
            versionOnly.remove()
            buildOnly.remove()
            neither.remove()
        }
        #expect(BackupStore.appVersion(bundle: both.bundle) == "2.5 (41)")
        #expect(BackupStore.appVersion(bundle: versionOnly.bundle) == "2.5")
        #expect(BackupStore.appVersion(bundle: buildOnly.bundle) == "(41)")
        #expect(BackupStore.appVersion(bundle: neither.bundle) == "")
    }

    // MARK: Restore

    @Test("Restoring into an empty store adds everything")
    func restoreIntoEmpty() throws {
        let result = try restore(Sample.everything, over: BackupContents())
        #expect(result.after == Sample.everything)
        #expect(result.plan.summary.total.new > 0)
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
    }

    @Test("A backup file from before the figures restores; an id nobody knows is kept")
    func restoreMovementIDs() throws {
        let old = """
        {"schemaVersion": 1, "exportedAt": "2026-05-28T20:26:40.000Z", "exercises": [
         {"id": "\(Sample.id(1))", "updatedAt": "2026-05-28T20:26:40.000Z", "name": "Sample Row",
          "repMin": 8, "repMax": 12, "stepKg": 2.5, "restSeconds": 90},
         {"id": "\(Sample.id(2))", "updatedAt": "2026-05-28T20:26:40.000Z", "name": "Sample Curl",
          "repMin": 8, "repMax": 12, "stepKg": 2.5, "restSeconds": 90, "movementID": "from-a-later-version"}]}
        """
        let store = try TestStore()
        try BackupStore(context: store.context).restore(BackupCoder.decode(Data(old.utf8)))
        #expect(try store.saved.record(Exercise.self, uuid: Sample.id(1))?.movementID == nil)
        #expect(try store.saved.record(Exercise.self, uuid: Sample.id(1))?.name == "Sample Row")
        #expect(try store.saved.record(Exercise.self, uuid: Sample.id(2))?.movementID == "from-a-later-version")
    }

    @Test("Restoring what the store already has changes nothing")
    func restoreSame() throws {
        let result = try restore(Sample.everything, over: Sample.everything)
        #expect(!result.plan.hasChanges)
        #expect(result.plan.upserts.isEmpty)
        #expect(result.after == Sample.everything)
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
    }

    @Test("A newer record of the backup replaces the store's, an older one is skipped")
    func newerWins() throws {
        var newerExercise = Sample.fullExercise
        newerExercise.name = "Lat Pulldown (wide)"
        newerExercise.machineSetting = nil
        newerExercise.updatedAt = Sample.time(700_000)
        var olderExercise = Sample.bareExercise
        olderExercise.name = "Old name"
        olderExercise.updatedAt = Sample.time(-700_000)
        var newerGoal = Sample.fullGoal
        newerGoal.dailySteps = nil
        newerGoal.targetMinKg = 75
        newerGoal.updatedAt = Sample.time(700_000)
        let newFood = SavedFoodRecord(id: Sample.id(650), name: "Banana", proteinGrams: 1.3, calories: 105, updatedAt: Sample.time(1))
        var olderMeasurement = Sample.fullMeasurement
        olderMeasurement.value = 99
        olderMeasurement.updatedAt = Sample.time(-1)

        let incoming = BackupContents(
            exercises: [newerExercise, olderExercise],
            bodyMeasurements: [olderMeasurement],
            savedFoods: [newFood],
            goals: [newerGoal]
        )
        let result = try restore(incoming, over: Sample.everything)
        #expect(result.plan.summary[.exercise] == MergeCounts(updated: 1, skippedLocalNewer: 1))
        #expect(result.plan.summary[.goal] == MergeCounts(updated: 1))
        #expect(result.plan.summary[.savedFood] == MergeCounts(new: 1))
        #expect(result.plan.summary[.bodyMeasurement] == MergeCounts(skippedLocalNewer: 1))

        #expect(result.after.exercises.contains(newerExercise))
        #expect(result.after.exercises.contains(Sample.bareExercise))
        #expect(result.after.goals.contains(newerGoal) && result.after.goals.contains(Sample.bareGoal))
        #expect(result.after.savedFoods.count == 3)
        #expect(result.after.bodyMeasurements == Sample.everything.bodyMeasurements)
        // Records the backup does not mention stay.
        #expect(result.after.plans == Sample.everything.plans)
        #expect(result.after.workouts == Sample.everything.workouts)
    }

    @Test("Children that a newer parent of the backup no longer lists are deleted")
    func newerParentRemovesChildren() throws {
        var entry = Sample.fullWorkoutExercise
        entry.sets = [Sample.bareSet]
        entry.updatedAt = Sample.time(800_000)
        var workout = Sample.fullWorkout
        workout.exercises = [entry]
        workout.cardio = []
        workout.updatedAt = Sample.time(800_000)
        var day = Sample.fullPlanDay
        day.items = [Sample.barePlanItem]
        day.updatedAt = Sample.time(800_000)
        var plan = Sample.fullPlan
        plan.days = [day]
        plan.updatedAt = Sample.time(800_000)
        var nutrition = Sample.fullNutritionDay
        nutrition.items = []
        nutrition.updatedAt = Sample.time(800_000)

        let result = try restore(
            BackupContents(plans: [plan], workouts: [workout], dailyNutrition: [nutrition]),
            over: Sample.everything
        )
        #expect(result.plan.summary[.workoutExercise].removed == 1)
        #expect(result.plan.summary[.set].removed == 1)
        #expect(result.plan.summary[.cardio].removed == 1)
        #expect(result.plan.summary[.planDay].removed == 1)
        #expect(result.plan.summary[.planItem].removed == 1)
        #expect(result.plan.summary[.nutritionItem].removed == 2)

        var expected = Sample.everythingCounts
        expected["PlanDay"] = 1
        expected["PlanItem"] = 1
        expected["WorkoutExercise"] = 1
        expected["WorkoutSet"] = 1
        expected["CardioEntry"] = 2
        expected["NutritionItem"] = 0
        #expect(try result.store.savedCounts() == expected)
        #expect(result.after.workouts.first { $0.id == workout.id } == workout)
        #expect(result.after.plans.first { $0.id == plan.id } == plan)
    }

    @Test("A newer parent in the store keeps its own list of children")
    func localNewerParentKeepsChildren() throws {
        var entry = Sample.fullWorkoutExercise
        entry.sets = [Sample.fullSet, Sample.bareSet, SetRecord(id: Sample.id(215), order: 2, weightKg: 30, reps: 20, updatedAt: Sample.time(1))]
        entry.updatedAt = Sample.time(-800_000)
        var workout = Sample.fullWorkout
        workout.exercises = [entry]
        workout.cardio = []
        workout.notes = "From an old backup"
        workout.updatedAt = Sample.time(-800_000)

        let result = try restore(BackupContents(workouts: [workout]), over: Sample.everything)
        #expect(!result.plan.hasChanges)
        #expect(result.after == Sample.everything)
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
    }

    @Test("Cardio that stood on its own moves into the workout a newer backup puts it in")
    func standaloneCardioMovesIntoWorkout() throws {
        var moved = Sample.fullCardio
        moved.workoutID = Sample.bareWorkout.id
        moved.updatedAt = Sample.time(900_000)
        var workout = Sample.bareWorkout
        workout.cardio = [moved]
        workout.updatedAt = Sample.time(900_000)

        let result = try restore(BackupContents(workouts: [workout]), over: Sample.everything)
        #expect(result.plan.deletedStandaloneCardioIDs == [Sample.fullCardio.id])
        #expect(result.after.cardio == [Sample.bareCardio])
        #expect(result.after.workouts.first { $0.id == workout.id }?.cardio == [moved])
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
    }

    @Test("Cardio inside a workout moves out when a newer backup has it on its own")
    func workoutCardioMovesOut() throws {
        var alone = Sample.workoutCardio
        alone.workoutID = nil
        alone.updatedAt = Sample.time(900_000)
        var workout = Sample.fullWorkout
        workout.cardio = []
        workout.updatedAt = Sample.time(900_000)

        let result = try restore(BackupContents(workouts: [workout], cardio: [alone]), over: Sample.everything)
        #expect(result.after.cardio.contains(alone))
        #expect(result.after.workouts.first { $0.id == workout.id }?.cardio == [])
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
    }

    @Test("A set that a newer backup lists under another exercise of the workout moves there")
    func setMovesBetweenExercises() throws {
        var movedSet = Sample.fullSet
        movedSet.updatedAt = Sample.time(900_000)
        var from = Sample.fullWorkoutExercise
        from.sets = [Sample.bareSet]
        from.updatedAt = Sample.time(900_000)
        var to = Sample.bareWorkoutExercise
        to.sets = [movedSet]
        to.updatedAt = Sample.time(900_000)
        var workout = Sample.fullWorkout
        workout.exercises = [from, to]
        workout.updatedAt = Sample.time(900_000)

        let result = try restore(BackupContents(workouts: [workout]), over: Sample.everything)
        #expect(result.after.workouts.first { $0.id == workout.id } == workout)
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
    }

    @Test("A plan day that a newer backup lists under another plan moves there")
    func dayMovesBetweenPlans() throws {
        var source = Sample.fullPlan
        source.days = [Sample.barePlanDay]
        source.updatedAt = Sample.time(900_000)
        var movedDay = Sample.fullPlanDay
        movedDay.updatedAt = Sample.time(900_000)
        var target = Sample.barePlan
        target.days = [movedDay]
        target.updatedAt = Sample.time(900_000)

        let result = try restore(BackupContents(plans: [source, target]), over: Sample.everything)
        #expect(result.after.plans.first { $0.id == source.id } == source)
        #expect(result.after.plans.first { $0.id == target.id } == target)
        #expect(try result.store.savedCounts() == Sample.everythingCounts)
        // The workout that was started from the moved day is still linked to it.
        let workout = try #require(try result.store.records.model(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(workout.planDay?.uuid == Sample.fullPlanDay.id)
    }

    @Test("A restore links plan items, history and workouts to the exercises and days it brings")
    func restoreLinksReferences() throws {
        // The workout and the plan arrive in one backup with the exercises they name.
        let result = try restore(Sample.everything, over: BackupContents())
        let records = result.store.records
        let item = try #require(try records.model(PlanItem.self, uuid: Sample.fullPlanItem.id))
        #expect(item.exercise?.uuid == Sample.fullExercise.id)
        let entry = try #require(try records.model(WorkoutExercise.self, uuid: Sample.bareWorkoutExercise.id))
        #expect(entry.exercise?.uuid == Sample.bareExercise.id)
        let workout = try #require(try records.model(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(workout.planDay?.uuid == Sample.fullPlanDay.id)
    }

    @Test("History restored before its exercise is linked when the exercise arrives in a later restore")
    func restoreLinksLater() throws {
        let store = try TestStore()
        let backup = BackupStore(context: store.context)
        try backup.restore(document(BackupContents(workouts: [Sample.fullWorkout])))
        let entry = try #require(try store.records.model(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id))
        let workout = try #require(try store.records.model(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(entry.exercise == nil && workout.planDay == nil)

        try backup.restore(document(BackupContents(exercises: [Sample.fullExercise], plans: [Sample.fullPlan])))
        #expect(entry.exercise?.uuid == Sample.fullExercise.id)
        #expect(workout.planDay?.uuid == Sample.fullPlanDay.id)
    }

    @Test("A backup that is not in normal form is restored like its normal form")
    func restoreUnordered() throws {
        var cardioInList = Sample.workoutCardio
        cardioInList.workoutID = Sample.fullWorkout.id
        var workout = Sample.fullWorkout
        workout.cardio = []
        workout.exercises.reverse()
        let messy = BackupContents(
            exercises: Sample.everything.exercises.reversed(),
            plans: Sample.everything.plans.reversed(),
            workouts: [Sample.bareWorkout, workout],
            cardio: [Sample.bareCardio, cardioInList, Sample.fullCardio],
            bodyMeasurements: Sample.everything.bodyMeasurements.reversed(),
            dailyNutrition: Sample.everything.dailyNutrition.reversed(),
            savedFoods: Sample.everything.savedFoods + Sample.everything.savedFoods,
            goals: Sample.everything.goals.reversed()
        )
        #expect(messy.canonicalized() == Sample.everything)
        let store = try TestStore()
        try BackupStore(context: store.context).restore(document(messy))
        #expect(try store.saved.contents() == Sample.everything)
        #expect(try store.savedCounts() == Sample.everythingCounts)
    }

    @Test("A restore that brings a second active plan and a second open workout leaves one of each")
    func restoreKeepsOneActivePlanAndOneOpenWorkout() throws {
        var storePlan = Sample.barePlan
        storePlan.isActive = true
        let storeOpen = WorkoutRecord(
            id: Sample.id(990),
            name: "On this phone",
            colorHex: "",
            startedAt: Sample.time(100_000),
            updatedAt: Sample.time(100_001)
        )
        let backupPlan = PlanRecord(id: Sample.id(991), name: "From the backup", isActive: true, sortOrder: 1, updatedAt: Sample.time(700_000))
        let backupOpen = WorkoutRecord(
            id: Sample.id(992),
            name: "Left open elsewhere",
            colorHex: "",
            startedAt: Sample.time(200_000),
            updatedAt: Sample.time(200_001)
        )
        #expect(storePlan.updatedAt < backupPlan.updatedAt)
        #expect(storeOpen.status == .open && backupOpen.status == .open)

        let result = try restore(
            BackupContents(plans: [backupPlan], workouts: [backupOpen]),
            over: BackupContents(plans: [storePlan], workouts: [storeOpen])
        )

        // The plan changed last stays active; the store's own plan is switched off by the restore.
        #expect(result.plan.deactivatedPlanIDs == [storePlan.id])
        #expect(result.after.plans.count == 2)
        #expect(result.after.plans.filter(\.isActive).map(\.id) == [backupPlan.id])
        var switchedOff = storePlan
        switchedOff.isActive = false
        #expect(result.after.plans.contains(switchedOff))

        // The workout that is open in the store stays open; the backup's is taken as done.
        #expect(result.plan.closedWorkoutIDs == [backupOpen.id])
        #expect(result.after.workouts.count == 2)
        #expect(result.after.workouts.filter { $0.status == .open }.map(\.id) == [storeOpen.id])
        let closed = try #require(result.after.workouts.first { $0.id == backupOpen.id })
        #expect(closed.status == .done)
        #expect(closed.endedAt == backupOpen.startedAt)
        #expect(closed.updatedAt == backupOpen.updatedAt)

        // The models agree with the records.
        let models = try result.store.saved.models(Workout.self)
        #expect(models.filter { $0.status == .open }.map(\.uuid) == [storeOpen.id])
        #expect(try result.store.saved.workoutRecords(status: .open).map(\.id) == [storeOpen.id])
        #expect(try result.store.saved.models(Plan.self).filter(\.isActive).map(\.uuid) == [backupPlan.id])
    }

    @Test("apply saves once: nothing is left unsaved and other contexts see the result")
    func applySaves() throws {
        let store = try TestStore()
        let backup = BackupStore(context: store.context)
        let plan = try backup.mergePlan(for: document(Sample.everything))
        #expect(try store.saved.contents().isEmpty)
        try backup.apply(plan)
        #expect(!store.context.hasChanges)
        #expect(try store.saved.contents() == Sample.everything)
    }

    @Test("Edits that were not saved yet are saved by apply and are not part of the plan")
    func applyKeepsUnsavedEdits() throws {
        let store = try TestStore()
        let backup = BackupStore(context: store.context)
        try store.records.upsert(Sample.fullGoal)
        let plan = try backup.mergePlan(for: document(BackupContents(savedFoods: [Sample.fullSavedFood])))

        // An edit made after the plan, not saved: a measurement the plan knows nothing about.
        try store.records.upsert(Sample.fullMeasurement, save: false)
        #expect(try store.saved.count(BodyMeasurement.self) == 0)
        try backup.apply(plan)

        #expect(!store.context.hasChanges)
        let after = try store.saved.contents()
        #expect(after.goals == [Sample.fullGoal])
        #expect(after.bodyMeasurements == [Sample.fullMeasurement])
        #expect(after.savedFoods == [Sample.fullSavedFood])
    }

    // MARK: Settings

    @Test("Settings are exported with the records and set by a restore")
    func settingsRoundTrip() throws {
        let firstDefaults = try ScratchDefaults()
        let secondDefaults = try ScratchDefaults()
        defer {
            firstDefaults.remove()
            secondDefaults.remove()
        }
        let firstSettings = SharedSettings(defaults: firstDefaults.defaults)
        firstSettings.weightUnit = .lb
        firstSettings.firstWeekday = 2
        firstSettings.timerSoundOn = false
        firstSettings.barWeightKg = 15
        firstSettings.platesLb = [PlateStock(weight: 45, pairs: 2), PlateStock(weight: 10)]
        firstSettings.onboardingCompleted = true
        firstSettings.easyDay = DayKey(year: 2026, month: 3, day: 15)

        let first = try TestStore()
        try first.write(Sample.everything)
        let exported = try BackupStore(context: first.context, settings: firstSettings)
            .exportDocument(now: Sample.time(1), appVersion: "1.0 (1)")
        #expect(exported.settings == firstSettings.snapshot())
        #expect(exported.settings["weightUnit"] == "lb")
        #expect(exported.settings["onboardingCompleted"] == nil)
        #expect(exported.settings["easyDay"] == nil)

        let secondSettings = SharedSettings(defaults: secondDefaults.defaults)
        let second = try TestStore()
        let backup = BackupStore(context: second.context, settings: secondSettings)
        let plan = try backup.restore(exported)
        #expect(plan.summary[.setting].changes > 0)
        #expect(secondSettings.weightUnit == .lb)
        #expect(secondSettings.firstWeekday == 2)
        #expect(!secondSettings.timerSoundOn)
        #expect(secondSettings.barWeightKg == 15)
        #expect(secondSettings.barWeightLb == 45)
        #expect(secondSettings.platesLb == [PlateStock(weight: 45, pairs: 2), PlateStock(weight: 10)])
        #expect(secondSettings.platesKg == PlateCalculator.standardPlates(for: .kg))
        // The state of the device is not part of a backup.
        #expect(!secondSettings.onboardingCompleted)
        #expect(secondSettings.easyDay == nil)

        let again = try backup.exportDocument(now: Sample.time(1), appVersion: "1.0 (1)")
        #expect(again == exported)
        #expect(try !backup.mergePlan(for: exported).hasChanges)
    }

    @Test("Without settings, the export has none and a restore sets none")
    func noSettings() throws {
        let store = try TestStore()
        let backup = BackupStore(context: store.context)
        #expect(backup.settings == nil)
        #expect(try backup.exportDocument(now: Sample.time(1), appVersion: "x").settings.isEmpty)
        try backup.restore(document(BackupContents(goals: [Sample.fullGoal], settings: ["weightUnit": "lb"])))
        #expect(try backup.contents() == BackupContents(goals: [Sample.fullGoal]))
    }

    @Test("A restore changes only the settings the backup names and ignores keys it does not know")
    func partialSettings() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        settings.firstWeekday = 2
        settings.timerSoundOn = false
        let store = try TestStore()
        let backup = BackupStore(context: store.context, settings: settings)
        try backup.restore(document(BackupContents(settings: ["weightUnit": "lb", "futureSetting": "42"])))
        #expect(settings.weightUnit == .lb)
        #expect(settings.firstWeekday == 2)
        #expect(!settings.timerSoundOn)
        #expect(scratch.defaults.object(forKey: "futureSetting") == nil)
        #expect(try backup.contents().settings == ["weightUnit": "lb", "firstWeekday": "2", "timerSoundOn": "false", "hapticsOn": "true"])
    }
}
