import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

@MainActor
@Suite("LiftData SeedStore")
struct LiftDataSeedStoreTests {
    /// The library as LiftCore seeds it by default (`SeedData.seedUpdatedAt`): what a first launch
    /// must store.
    private var library: [ExerciseRecord] {
        SeedData.exerciseLibrary()
    }

    /// The example plan as LiftCore seeds it by default.
    private var examplePlan: PlanRecord {
        SeedData.examplePlan(isActive: true, sortOrder: 0)
    }

    /// The numbers of items in the example plan and of its days.
    private var examplePlanItemCount: Int {
        examplePlan.days.reduce(0) { $0 + $1.items.count }
    }

    @Test("The library is installed once: the second call inserts nothing")
    func libraryTwice() throws {
        let store = try TestStore()
        let seed = SeedStore(context: store.context)
        #expect(try seed.installExerciseLibrary() == 36)
        #expect(try store.saved.count(Exercise.self) == 36)
        let first = try store.saved.contents()

        #expect(try seed.installExerciseLibrary() == 0)
        #expect(!store.context.hasChanges)
        #expect(try store.saved.count(Exercise.self) == 36)
        #expect(try store.saved.contents() == first)

        // A new SeedStore on another context of the same container finds them as well.
        #expect(try SeedStore(context: store.saved.context).installExerciseLibrary() == 0)
        #expect(try store.saved.count(Exercise.self) == 36)
    }

    @Test("The stored library is exactly SeedData.exerciseLibrary, dated 1970")
    func libraryContents() throws {
        let store = try TestStore()
        try SeedStore(context: store.context).installExerciseLibrary()
        let stored = try store.saved.exerciseRecords()
        #expect(stored == BackupContents(exercises: library).canonicalized().exercises)
        #expect(Set(stored.map(\.id)) == Set(SeedData.exerciseIDs))
        #expect(SeedStore.seedDate == SeedData.seedUpdatedAt)
        #expect(stored.allSatisfy { $0.updatedAt == Date(timeIntervalSince1970: 0) })
        #expect(stored.allSatisfy { !$0.isCustom && !$0.isArchived && !$0.neverSuggest && !$0.isNeverSuggested })
        #expect(try store.savedCounts()["Plan"] == 0)
    }

    @Test("Seeding again never overwrites an exercise the user edited or archived")
    func userEditsAreKept() throws {
        let store = try TestStore()
        let seed = SeedStore(context: store.context)
        try seed.installExerciseLibrary()

        var edited = try #require(library.first)
        edited.name = "My own name"
        edited.repMin = 5
        edited.repMax = 7
        edited.formNotes = "Slow on the way down"
        edited.updatedAt = Sample.time(0)
        try store.records.upsert(edited)
        var archived = try #require(library.last)
        archived.isArchived = true
        archived.updatedAt = Sample.time(1)
        try store.records.upsert(archived)

        #expect(try seed.installExerciseLibrary() == 0)
        #expect(try seed.install(examplePlan: true).insertedExercises == 0)
        #expect(try store.saved.record(Exercise.self, uuid: edited.id) == edited)
        #expect(try store.saved.record(Exercise.self, uuid: archived.id) == archived)
        #expect(try store.saved.count(Exercise.self) == 36)
    }

    @Test("Only the exercises that are missing are added; custom exercises are left alone")
    func missingOnesAreAdded() throws {
        let store = try TestStore()
        let seed = SeedStore(context: store.context)
        try seed.installExerciseLibrary()
        try store.records.upsert(Sample.bareExercise)
        let removed = [SeedData.exerciseIDs[0], SeedData.exerciseIDs[7], SeedData.exerciseIDs[35]]
        for uuid in removed {
            #expect(try store.records.delete(Exercise.self, uuid: uuid))
        }
        #expect(try store.saved.count(Exercise.self) == 34)

        #expect(try seed.installExerciseLibrary() == 3)
        #expect(try store.saved.count(Exercise.self) == 37)
        for uuid in removed {
            #expect(try store.saved.record(Exercise.self, uuid: uuid) == SeedData.exercise(id: uuid))
        }
        #expect(try store.saved.record(Exercise.self, uuid: Sample.bareExercise.id) == Sample.bareExercise)
    }

    @Test("The example plan is installed with the library, as the active plan, with linked items")
    func examplePlanInstall() throws {
        let store = try TestStore()
        let result = try SeedStore(context: store.context).installExamplePlan()
        #expect(result == SeedResult(insertedExercises: 36, insertedExamplePlan: true))
        #expect(try store.saved.planRecords() == [examplePlan])

        let counts = try store.savedCounts()
        #expect(counts["Exercise"] == 36)
        #expect(counts["Plan"] == 1)
        #expect(counts["PlanDay"] == 4)
        #expect(counts["PlanItem"] == examplePlanItemCount)
        #expect(counts["Workout"] == 0 && counts["WorkoutSet"] == 0 && counts["BodyMeasurement"] == 0)

        let plan = try #require(try store.saved.model(Plan.self, uuid: examplePlan.id))
        #expect(SeedData.isExamplePlan(id: plan.uuid))
        #expect(plan.isActive && plan.sortOrder == 0)
        #expect(plan.orderedDays.map(\.name) == examplePlan.days.map(\.name))
        for day in plan.orderedDays {
            #expect(!day.orderedItems.isEmpty)
            for item in day.orderedItems {
                #expect(item.exercise?.uuid == item.exerciseID)
                #expect(SeedData.isSeededExercise(id: item.exerciseID))
            }
        }
    }

    @Test("Installing the example plan twice changes nothing the second time")
    func examplePlanTwice() throws {
        let store = try TestStore()
        let seed = SeedStore(context: store.context)
        try seed.installExamplePlan()
        let first = try store.saved.contents()
        let firstCounts = try store.savedCounts()

        #expect(try seed.installExamplePlan() == SeedResult())
        #expect(try seed.install(examplePlan: true) == SeedResult())
        #expect(try seed.install(examplePlan: false) == SeedResult())
        #expect(!store.context.hasChanges)
        #expect(try store.saved.contents() == first)
        #expect(try store.savedCounts() == firstCounts)
    }

    @Test("An example plan the user changed is not overwritten")
    func editedExamplePlanIsKept() throws {
        let store = try TestStore()
        let seed = SeedStore(context: store.context)
        try seed.installExamplePlan()

        var edited = examplePlan
        edited.name = "My split"
        edited.isActive = false
        edited.days.removeLast()
        edited.days[0].items.removeFirst()
        edited.days[0].updatedAt = Sample.time(1)
        edited.updatedAt = Sample.time(2)
        try store.records.upsert(edited)

        #expect(try seed.installExamplePlan(isActive: true, sortOrder: 5) == SeedResult())
        #expect(try store.saved.planRecords() == [edited])
    }

    @Test("isActive and sortOrder are used for a plan that is inserted; other plans are not touched")
    func examplePlanOptions() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullPlan)
        let result = try SeedStore(context: store.context).installExamplePlan(isActive: false, sortOrder: 3)
        #expect(result.insertedExamplePlan)
        let plans = try store.saved.planRecords()
        #expect(plans.count == 2)
        #expect(plans.first == Sample.fullPlan)
        #expect(plans.last == SeedData.examplePlan(isActive: false, sortOrder: 3))
    }

    @Test("\"Build my own\" installs the library and no plan")
    func buildMyOwn() throws {
        let store = try TestStore()
        let result = try SeedStore(context: store.context).install(examplePlan: false)
        #expect(result == SeedResult(insertedExercises: 36, insertedExamplePlan: false))
        let counts = try store.savedCounts()
        #expect(counts["Exercise"] == 36)
        #expect(counts.filter { $0.key != "Exercise" }.values.allSatisfy { $0 == 0 })
    }

    @Test("Seeding links plan items and history that were stored before the library")
    func seedingLinksExistingReferences() throws {
        let store = try TestStore()
        let seededID = SeedData.exerciseIDs[3]
        var entry = Sample.bareWorkoutExercise
        entry.exerciseID = seededID
        var workout = Sample.bareWorkout
        workout.exercises = [entry]
        let model = try store.records.upsert(workout)
        #expect(model.orderedExercises[0].exercise == nil)

        try SeedStore(context: store.context).installExerciseLibrary()
        #expect(model.orderedExercises[0].exercise?.uuid == seededID)
    }

    @Test("Seeded records are dated 1970, so a restored backup always wins over them")
    func backupWinsOverSeed() throws {
        let store = try TestStore()
        try SeedStore(context: store.context).install(examplePlan: true)

        var fromBackup = try #require(library.first)
        fromBackup.name = "Name from the backup"
        fromBackup.updatedAt = Date(timeIntervalSince1970: 1)
        var planFromBackup = examplePlan
        planFromBackup.days.removeLast()
        planFromBackup.updatedAt = Date(timeIntervalSince1970: 1)
        let document = BackupDocument(
            exportedAt: Sample.time(0),
            appVersion: "test",
            contents: BackupContents(exercises: [fromBackup], plans: [planFromBackup])
        )
        let plan = try BackupStore(context: store.context).restore(document)
        #expect(plan.summary[.exercise].updated == 1)
        #expect(plan.summary[.planDay].removed == 1)
        #expect(try store.saved.record(Exercise.self, uuid: fromBackup.id) == fromBackup)
        #expect(try store.saved.planRecords() == [planFromBackup])
        #expect(try store.saved.count(Exercise.self) == 36)
    }

    @Test("save: false leaves the seeded data unsaved")
    func deferredSave() throws {
        let store = try TestStore()
        let seed = SeedStore(context: store.context)
        #expect(try seed.install(examplePlan: true, save: false) == SeedResult(insertedExercises: 36, insertedExamplePlan: true))
        #expect(try store.savedCounts().values.allSatisfy { $0 == 0 })
        #expect(try store.records.count(Exercise.self) == 36)
        // Still idempotent before the save.
        #expect(try seed.installExerciseLibrary(save: false) == 0)
        #expect(try seed.installExamplePlan(save: false) == SeedResult())
        try store.context.save()
        #expect(try store.saved.count(Exercise.self) == 36)
        #expect(try store.saved.planRecords() == [examplePlan])
    }
}
