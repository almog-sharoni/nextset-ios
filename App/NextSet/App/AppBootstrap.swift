import Foundation
import LiftCore
import LiftData
import SwiftData

/// What the running app works with: the store and the settings. Created once at launch by ``AppBootstrap``.
@MainActor
struct AppDependencies {
    /// The SwiftData container of the app (or a temporary one for tests).
    let container: ModelContainer
    /// The settings the views observe. Views take them from the environment
    /// (`@Environment(SharedSettings.self)`), never from `SharedSettings.shared`: under tests they are
    /// a separate instance on its own `UserDefaults` suite.
    let settings: SharedSettings
}

/// Opens the store and the settings for a launch, according to ``LaunchOptions``.
///
/// - A normal launch opens the on-disk store in the App Group (`ModelContainerFactory.make`) and uses
///   `SharedSettings.shared`. Nothing is seeded here: the onboarding does that once.
/// - A UI-test launch (`-uiTesting`) never touches the user's data: it opens a store file in a temporary
///   folder and settings on a separate `UserDefaults` suite, both emptied first unless
///   `-uiTestingKeepData` is passed, then seeds the library and the example plan and marks the onboarding
///   as done (unless `-uiTestingOnboarding`).
/// - The host of the unit tests gets an in-memory store, seeded the same way.
///
/// A failure is returned, never thrown or trapped: the app shows ``StoreErrorView``.
@MainActor
enum AppBootstrap {
    /// Name of the `UserDefaults` suite used under UI tests.
    static let uiTestDefaultsSuite = "NextSet.uiTests"
    /// Name of the `UserDefaults` suite used while hosting unit tests.
    static let unitTestDefaultsSuite = "NextSet.unitTestHost"
    /// Folder inside the temporary directory that holds the UI-test store.
    static let uiTestStoreFolder = "NextSetUITests"

    /// Opens everything for a launch.
    /// - Parameter options: How the process was started; the real launch options by default.
    /// - Returns: The dependencies, or the reason the store could not be opened.
    static func start(options: LaunchOptions = LaunchEnvironment.options) -> Result<AppDependencies, ModelContainerError> {
        if options.simulatesStoreFailure {
            return .failure(.storeUnavailable(reason: "Simulated by \(LaunchOptions.storeFailureArgument)"))
        }
        do {
            if options.isUITesting {
                return .success(try uiTestDependencies(options: options))
            }
            if options.isHostingUnitTests {
                return .success(try unitTestHostDependencies())
            }
            let container = try ModelContainerFactory.make(inMemory: false, cloudSync: true)
            return .success(AppDependencies(container: container, settings: .shared))
        } catch let error as ModelContainerError {
            return .failure(error)
        } catch {
            return .failure(.storeUnavailable(reason: String(describing: error)))
        }
    }

    /// The store file used under UI tests: `<temporary directory>/NextSetUITests/NextSet.store`.
    static func uiTestStoreURL(fileManager: FileManager = .default) -> URL {
        fileManager.temporaryDirectory
            .appendingPathComponent(uiTestStoreFolder, isDirectory: true)
            .appendingPathComponent(ModelContainerFactory.storeFileName, isDirectory: false)
    }

    // MARK: Test launches

    private static func uiTestDependencies(options: LaunchOptions) throws -> AppDependencies {
        let fileManager = FileManager.default
        let storeURL = uiTestStoreURL(fileManager: fileManager)
        let folder = storeURL.deletingLastPathComponent()
        let defaults = UserDefaults(suiteName: uiTestDefaultsSuite) ?? .standard
        if !options.keepsData {
            try? fileManager.removeItem(at: folder)
            defaults.removePersistentDomain(forName: uiTestDefaultsSuite)
        }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SharedSettings(defaults: defaults)
        let container = try ModelContainerFactory.make(storeURL: storeURL)
        if !options.keepsData {
            if !options.showsOnboarding {
                try SeedStore(context: container.mainContext).install(examplePlan: true)
                settings.onboardingCompleted = true
            }
            // TODO(stores): when options.seedsHistory is set, install the history fixtures
            // (TestFixtures) here. The argument is parsed and reserved; nothing is seeded for it yet.
            if options.opensWorkout {
                try startFirstPlannedWorkout(in: container.mainContext)
            }
        }
        return AppDependencies(container: container, settings: settings)
    }

    private static func unitTestHostDependencies() throws -> AppDependencies {
        let defaults = UserDefaults(suiteName: unitTestDefaultsSuite) ?? .standard
        defaults.removePersistentDomain(forName: unitTestDefaultsSuite)
        let settings = SharedSettings(defaults: defaults)
        let container = try ModelContainerFactory.make(inMemory: true)
        try SeedStore(context: container.mainContext).install(examplePlan: true)
        settings.onboardingCompleted = true
        return AppDependencies(container: container, settings: settings)
    }

    /// Starts the first day of the active plan as an open workout, the way the Today screen will:
    /// LiftCore builds the workout from the plan and the (empty) history; nothing is invented.
    /// Does nothing when a workout is already open or there is no plan day.
    /// TODO(stores): replace with `WorkoutStore.start(planDay:)` when it exists.
    private static func startFirstPlannedWorkout(in context: ModelContext, now: Date = Date()) throws {
        let store = RecordStore(context: context)
        guard try store.workoutRecords(status: .open).isEmpty else { return }
        let plans = try store.planRecords()
        guard let day = (plans.first(where: \.isActive) ?? plans.first)?.orderedDays.first else { return }
        let workout = WorkoutBuilder.start(
            planDay: day,
            exercises: try store.exerciseRecords(),
            history: try store.workoutRecords(status: .done),
            now: now
        )
        try store.upsert(workout)
    }
}
