import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// The schema, the CloudKit rules it must keep, the container factory and the App Group helper.
@MainActor
@Suite("LiftData schema and container")
struct LiftDataSchemaTests {
    static let modelNames = [
        "BodyMeasurement", "CardioEntry", "DailyNutrition", "Exercise", "Goal", "NutritionItem", "Plan",
        "PlanDay", "PlanItem", "SavedFood", "Workout", "WorkoutExercise", "WorkoutSet",
    ]

    // MARK: Schema

    @Test("Version 1 of the schema has the thirteen models")
    func models() {
        #expect(AppSchema.models.count == 13)
        #expect(AppSchemaV1.models.count == 13)
        #expect(AppSchema.schema.entities.map(\.name).sorted() == Self.modelNames)
        #expect(ModelContainerFactory.schema.entities.map(\.name).sorted() == Self.modelNames)
        #expect(AppSchema.version == Schema.Version(1, 0, 0))
        #expect(AppSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
    }

    @Test("The migration plan lists version 1 and has no stages yet")
    func migrationPlan() {
        #expect(AppMigrationPlan.schemas.count == 1)
        #expect(AppMigrationPlan.schemas.first?.versionIdentifier == AppSchema.version)
        #expect(AppMigrationPlan.stages.isEmpty)
        #expect(AppMigrationPlan.current == nil, "A plan without stages refuses a store of the previous build")
    }

    @Test("A store written before the exercise had a movement opens with its data")
    func storeWithoutMovementID() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("schema-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("NextSet.store")
        do {
            let schema = Schema([StoreBeforeMovementID.Exercise.self])
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)])
            let old = StoreBeforeMovementID.Exercise()
            old.uuid = Sample.id(1)
            old.name = "Sample Pulldown"
            old.repMin = 8
            old.repMax = 12
            old.formNotes = "Elbows down"
            container.mainContext.insert(old)
            try container.mainContext.save()
        }

        let container = try ModelContainerFactory.make(storeURL: url)
        let exercise = try #require(try container.mainContext.fetch(FetchDescriptor<Exercise>()).first)
        #expect(exercise.uuid == Sample.id(1))
        #expect(exercise.name == "Sample Pulldown")
        #expect(exercise.repMax == 12)
        #expect(exercise.formNotes == "Elbows down")
        #expect(exercise.movementID == nil)
        exercise.movementID = "wide-grip-lat-pulldown"
        try container.mainContext.save()
        #expect(try ModelContext(container).fetch(FetchDescriptor<Exercise>()).map(\.movementID) == ["wide-grip-lat-pulldown"])
    }

    @Test("CloudKit rule: no unique constraints")
    func noUniqueConstraints() {
        for entity in AppSchema.schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has a uniqueness constraint")
            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
            }
        }
    }

    @Test("CloudKit rule: every attribute is optional or has a default value")
    func attributesOptionalOrDefaulted() {
        var checked = 0
        for entity in AppSchema.schema.entities {
            #expect(!entity.attributes.isEmpty)
            for attribute in entity.attributes {
                checked += 1
                #expect(
                    attribute.isOptional || attribute.defaultValue != nil,
                    "\(entity.name).\(attribute.name) is neither optional nor defaulted"
                )
            }
        }
        #expect(checked >= 80)
    }

    @Test("CloudKit rule: every relationship is optional and has an inverse")
    func relationshipsOptionalWithInverse() {
        let entities = AppSchema.schema.entities
        var checked = 0
        for entity in entities {
            for relationship in entity.relationships {
                checked += 1
                let name = "\(entity.name).\(relationship.name)"
                #expect(relationship.isOptional, "\(name) is not optional")
                let destination = entities.first { $0.name == relationship.destination }
                #expect(destination != nil, "\(name) points at an unknown model")
                let declaredHere = relationship.inverseName != nil
                let declaredThere = destination?.relationships.contains {
                    $0.inverseName == relationship.name && $0.destination == entity.name
                } ?? false
                #expect(declaredHere || declaredThere, "\(name) has no inverse")
            }
        }
        // Nine pairs: each has two ends.
        #expect(checked == 18)
    }

    @Test("Delete rules: parents cascade to their children, everything else nullifies")
    func deleteRules() {
        var cascades: Set<String> = []
        var nullifies: Set<String> = []
        for entity in AppSchema.schema.entities {
            for relationship in entity.relationships {
                let name = "\(entity.name).\(relationship.name)"
                switch relationship.deleteRule {
                case .cascade: cascades.insert(name)
                case .nullify: nullifies.insert(name)
                default: Issue.record("\(name) has a delete rule CloudKit does not support")
                }
            }
        }
        #expect(cascades == [
            "Plan.days", "PlanDay.items", "Workout.exercises", "Workout.cardio", "WorkoutExercise.sets",
            "DailyNutrition.items",
        ])
        #expect(nullifies == [
            "PlanDay.plan", "PlanItem.planDay", "WorkoutExercise.workout", "CardioEntry.workout",
            "WorkoutSet.workoutExercise", "NutritionItem.day",
            "Exercise.planItems", "PlanItem.exercise", "Exercise.workoutExercises", "WorkoutExercise.exercise",
            "PlanDay.workouts", "Workout.planDay",
        ])
    }

    @Test("Every model can be created empty and every UUID is new")
    func blankModels() throws {
        let store = try TestStore()
        let models: [any RecordBacked] = [
            Exercise(), Plan(), PlanDay(), PlanItem(), Workout(), WorkoutExercise(), WorkoutSet(), CardioEntry(),
            BodyMeasurement(), DailyNutrition(), NutritionItem(), SavedFood(), Goal(),
        ]
        #expect(Set(models.map { $0.uuid }).count == 13)
        #expect(models.allSatisfy { $0.updatedAt == .distantPast })
        for model in models {
            store.context.insert(model)
        }
        try store.context.save()
        #expect(try store.savedCounts().values.allSatisfy { $0 == 1 })
    }

    // MARK: Container factory

    @Test("An in-memory container starts empty and is separate from every other one")
    func inMemory() throws {
        let first = try TestStore()
        let second = try TestStore()
        try first.write(Sample.everything)
        #expect(try first.savedCounts() == Sample.everythingCounts)
        #expect(try second.savedCounts().values.allSatisfy { $0 == 0 })
    }

    @Test("In memory, the cloud switch is ignored")
    func inMemoryIgnoresCloud() throws {
        let container = try ModelContainerFactory.make(inMemory: true, cloudSync: true)
        let store = TestStore(container: container)
        try store.records.upsert(Sample.fullGoal)
        #expect(try store.saved.goalRecords() == [Sample.fullGoal])
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(inMemory: true, cloudSync: true) == nil)
    }

    @Test("CloudKit is used only for an on-disk store, when asked for, in an iCloud build that names a container")
    func cloudKitDecision() throws {
        let container = "iCloud.com.example.nextset"
        let named = try ScratchBundle(info: ["ICloudEnabled": "YES", "ICloudContainerIdentifier": container])
        let switchedOff = try ScratchBundle(info: ["ICloudEnabled": "NO", "ICloudContainerIdentifier": container])
        let noSwitch = try ScratchBundle(info: ["ICloudContainerIdentifier": container])
        let unexpanded = try ScratchBundle(
            info: ["ICloudEnabled": "YES", "ICloudContainerIdentifier": "iCloud.$(BUNDLE_ID_PREFIX).nextset"]
        )
        let missing = try ScratchBundle(info: ["ICloudEnabled": "YES"])
        defer {
            named.remove()
            switchedOff.remove()
            noSwitch.remove()
            unexpanded.remove()
            missing.remove()
        }
        #expect(ModelContainerFactory.iCloudContainerInfoKey == "ICloudContainerIdentifier")
        #expect(ModelContainerFactory.iCloudEnabledInfoKey == "ICloudEnabled")
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: true, bundle: named.bundle) == container)
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: false, bundle: named.bundle) == nil)
        #expect(
            ModelContainerFactory.cloudKitContainerIdentifier(inMemory: true, cloudSync: true, bundle: named.bundle) == nil
        )
        // A build without the iCloud entitlements never asks for CloudKit, whatever the caller wants.
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: true, bundle: switchedOff.bundle) == nil)
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: true, bundle: noSwitch.bundle) == nil)
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: true, bundle: unexpanded.bundle) == nil)
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: true, bundle: missing.bundle) == nil)
        #expect(ModelContainerFactory.cloudKitContainerIdentifier(cloudSync: false) == nil)
    }

    @Test("The iCloud switch of a build is read from its Info.plist", arguments: [
        ("YES", true), ("yes", true), ("TRUE", true), ("1", true), (" YES ", true),
        ("NO", false), ("0", false), ("", false), ("$(ICLOUD_ENABLED)", false), ("maybe", false),
    ])
    func cloudSwitch(raw: String, expected: Bool) throws {
        let scratch = try ScratchBundle(info: ["ICloudEnabled": raw])
        defer { scratch.remove() }
        #expect(ModelContainerFactory.isCloudSyncAvailable(in: scratch.bundle) == expected)
        let none = try ScratchBundle(info: ["CFBundleName": "None"])
        defer { none.remove() }
        #expect(!ModelContainerFactory.isCloudSyncAvailable(in: none.bundle))
    }

    @Test("Without an App Group the store file is in Application Support")
    func storeURLFallback() throws {
        let url = try ModelContainerFactory.storeURL(appGroupIdentifier: nil)
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )
        #expect(url.isFileURL)
        #expect(url.lastPathComponent == ModelContainerFactory.storeFileName)
        #expect(url.deletingLastPathComponent().standardizedFileURL.path == support.standardizedFileURL.path)
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: support.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }

    @Test("With the app's App Group the store file is in the group container")
    func storeURLInAppGroup() throws {
        let group = try #require(AppGroup.identifier)
        let container = try #require(AppGroup.containerURL)
        let url = try ModelContainerFactory.storeURL(appGroupIdentifier: group)
        #expect(url.lastPathComponent == "NextSet.store")
        #expect(url.deletingLastPathComponent().standardizedFileURL.path == container.standardizedFileURL.path)
        #expect(ModelContainerFactory.appGroupInfoKey == "AppGroupIdentifier")
    }

    @Test("A store on disk keeps its data when the container is opened again")
    func onDisk() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nextset-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(ModelContainerFactory.storeFileName, isDirectory: false)

        // Each helper releases its container on return, so that the file is closed before the
        // folder is deleted (SQLite objects to a store file that is deleted while it is open).
        defer { try? FileManager.default.removeItem(at: folder) }
        try writeStore(at: url)
        #expect(FileManager.default.fileExists(atPath: url.path))
        try checkReopenedStore(at: url)
    }

    /// Fills a new store file; the container is released on return.
    private func writeStore(at url: URL) throws {
        let store = TestStore(container: try ModelContainerFactory.make(storeURL: url))
        try store.write(Sample.everything)
        try SeedStore(context: store.context).install(examplePlan: true)
    }

    /// Opens the store file again and checks that everything ``writeStore(at:)`` wrote is there.
    private func checkReopenedStore(at url: URL) throws {
        let reopened = TestStore(container: try ModelContainerFactory.make(storeURL: url))
        var expected = Sample.everything
        expected.exercises += SeedData.exerciseLibrary()
        expected.plans.append(SeedData.examplePlan())
        #expect(try reopened.records.contents() == expected.canonicalized())
        let item = try #require(try reopened.records.model(PlanItem.self, uuid: Sample.fullPlanItem.id))
        #expect(item.exercise?.uuid == Sample.fullExercise.id)
    }

    @Test("A store that cannot be opened gives a typed error, not a crash")
    func unusableStore() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nextset-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // The "folder" of the store is a file, so the store can be neither created nor opened.
        let blocker = folder.appendingPathComponent("blocker", isDirectory: false)
        try Data("not a folder".utf8).write(to: blocker)
        let url = blocker.appendingPathComponent(ModelContainerFactory.storeFileName, isDirectory: false)

        var failure: ModelContainerError?
        do {
            _ = try ModelContainerFactory.make(storeURL: url)
        } catch {
            failure = error
        }
        let error = try #require(failure, "A container was created for a store that cannot exist")
        guard case .storeUnavailable(let reason) = error else {
            Issue.record("Unexpected error: \(error)")
            return
        }
        #expect(!reason.isEmpty)
        #expect(error.description.contains(reason))
    }

    @Test("The errors describe themselves")
    func errorDescriptions() {
        let location = ModelContainerError.storeLocationUnavailable(reason: "no folder")
        let store = ModelContainerError.storeUnavailable(reason: "bad file")
        #expect(location.description == "No place for the store file: no folder")
        #expect(store.description == "The store could not be opened: bad file")
        #expect(location != store)
    }

    // MARK: App Group

    @Test("The App Group identifier comes from the Info.plist; empty and unexpanded values count as missing")
    func appGroupIdentifier() throws {
        #expect(AppGroup.infoPlistKey == "AppGroupIdentifier")
        let cases: [(String?, String?)] = [
            ("group.com.example.nextset", "group.com.example.nextset"),
            ("  group.padded \n", "group.padded"),
            ("", nil),
            ("   ", nil),
            ("$(APP_GROUP_ID)", nil),
            ("group.$(BUNDLE_ID_PREFIX).nextset", nil),
            (nil, nil),
        ]
        for (raw, expected) in cases {
            var info = ["CFBundleName": "Scratch"]
            info["AppGroupIdentifier"] = raw
            let scratch = try ScratchBundle(info: info)
            defer { scratch.remove() }
            #expect(AppGroup.identifier(in: scratch.bundle) == expected, "raw value: \(raw ?? "nil")")
        }
    }

    @Test("A bundle without an App Group has no shared folder and uses the standard defaults")
    func appGroupMissing() throws {
        let scratch = try ScratchBundle(info: ["CFBundleName": "Scratch"])
        defer { scratch.remove() }
        #expect(AppGroup.identifier(in: scratch.bundle) == nil)
        #expect(AppGroup.containerURL(in: scratch.bundle) == nil)
        #expect(AppGroup.userDefaults(in: scratch.bundle) === UserDefaults.standard)
    }

    @Test("The running app has its App Group: folder and shared defaults")
    func appGroupOfTheApp() throws {
        let group = try #require(AppGroup.identifier)
        #expect(AppGroup.identifier(in: .main) == group)
        let folder = try #require(AppGroup.containerURL)
        #expect(folder.isFileURL)
        #expect(AppGroup.containerURL(in: .main) == folder)
        let defaults = AppGroup.userDefaults
        #expect(defaults !== UserDefaults.standard)
        let key = "nextset.tests.\(UUID().uuidString)"
        defaults.set(7, forKey: key)
        defer { defaults.removeObject(forKey: key) }
        #expect(UserDefaults(suiteName: group)?.integer(forKey: key) == 7)
    }
}

/// The exercise as the builds before `movementID` stored it (its links to plans and workouts left out).
private enum StoreBeforeMovementID {
    @Model
    final class Exercise {
        var uuid: UUID = UUID()
        var updatedAt: Date = Date.distantPast
        var name: String = ""
        var muscleGroupRaw: String = "other"
        var equipmentRaw: String = "other"
        var loadTypeRaw: String = "total"
        var repMin: Int = 0
        var repMax: Int = 0
        var stepKg: Double = 0
        var restSeconds: Int = 0
        var isFloorExercise: Bool = false
        var isArchived: Bool = false
        var isCustom: Bool = false
        var neverSuggest: Bool = false
        var machineSetting: String?
        var formNotes: String?
        var videoURL: String?

        init() {}
    }
}
