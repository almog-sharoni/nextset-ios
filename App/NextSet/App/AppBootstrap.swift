import Foundation
import LiftCore
import LiftData
import SwiftData

/// Opens the store and the settings for a launch, according to ``LaunchOptions``.
///
/// - A normal launch opens the on-disk store in the App Group (`ModelContainerFactory.make`) and uses
///   `SharedSettings.shared`. Nothing is seeded here: the onboarding does that once.
/// - A UI-test launch (`-uiTesting`) never touches the user's data: it opens a store file in a temporary
///   folder and settings on a separate `UserDefaults` suite, both emptied first unless
///   `-uiTestingKeepData` is passed, then seeds the library and the example plan and marks the onboarding
///   as done (unless `-uiTestingOnboarding`). `-uiTestingSeedHistory` adds the synthetic history of
///   `TestFixtures` (six weeks of workouts, body weights, a goal), `-uiTestingOpenWorkout` starts the
///   first workout of the plan through `WorkoutStore`. `-uiTestingNow <ISO date>` freezes the clock of
///   the services (`AppServices.now()`); the seeded history and the open workout are dated by it.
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
    /// - Returns: The services of the launch, or the reason the store could not be opened.
    static func start(options: LaunchOptions = LaunchEnvironment.options) -> Result<AppServices, ModelContainerError> {
        if options.simulatesStoreFailure {
            return .failure(.storeUnavailable(reason: "Simulated by \(LaunchOptions.storeFailureArgument)"))
        }
        do {
            let services: AppServices
            if options.isUITesting {
                services = try uiTestServices(options: options)
            } else if options.isHostingUnitTests {
                services = try unitTestHostServices()
            } else {
                let container = try ModelContainerFactory.make(inMemory: false, cloudSync: true)
                services = AppServices(container: container, settings: .shared)
            }
            // Before the first words are written (also those of a restored rest timer).
            AppLanguage.applyAtLaunch(services.settings)
            // A rest timer that was running when the app was closed goes on.
            services.restTimer.restoreAfterLaunch()
            return .success(services)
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

    private static func uiTestServices(options: LaunchOptions) throws -> AppServices {
        let fileManager = FileManager.default
        let storeURL = uiTestStoreURL(fileManager: fileManager)
        let folder = storeURL.deletingLastPathComponent()
        let defaults = UserDefaults(suiteName: uiTestDefaultsSuite) ?? .standard
        if !options.keepsData {
            try? fileManager.removeItem(at: folder)
            defaults.removePersistentDomain(forName: uiTestDefaultsSuite)
            // A language chosen by an earlier test.
            UserDefaults.standard.removeObject(forKey: AppLanguage.systemKey)
        }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SharedSettings(defaults: defaults)
        let container = try ModelContainerFactory.make(storeURL: storeURL)
        let services = AppServices(container: container, settings: settings, clock: options.clock)
        if !options.keepsData {
            if !options.showsOnboarding {
                try services.seed.install(examplePlan: true)
                settings.onboardingCompleted = true
            }
            if options.seedsHistory, !options.showsOnboarding {
                // Synthetic data, for tests and screenshots only: this branch is reached with
                // `-uiTesting` alone, on the temporary store opened above.
                try TestFixtures.install(in: services.context, now: services.now(), calendar: .current)
            }
            if let change = options.firstExercise {
                try changeFirstExercise(change, services: services)
            }
            if let name = options.secondExercise, let item = try services.plans.activePlan()?.orderedDays.first?.orderedItems.dropFirst().first {
                try services.exercises.update(item.exerciseID, now: services.now()) { $0.name = name }
            }
            if options.opensWorkout {
                try startPlannedWorkout(day: options.openedDay, setsDone: options.setsDone, services: services)
            }
        }
        return services
    }

    private static func unitTestHostServices() throws -> AppServices {
        let defaults = UserDefaults(suiteName: unitTestDefaultsSuite) ?? .standard
        defaults.removePersistentDomain(forName: unitTestDefaultsSuite)
        let settings = SharedSettings(defaults: defaults)
        let container = try ModelContainerFactory.make(inMemory: true)
        let services = AppServices(container: container, settings: settings)
        try services.seed.install(examplePlan: true)
        settings.onboardingCompleted = true
        return services
    }

    /// What `-uiTestingFirstExercise` asks for.
    private static func changeFirstExercise(_ change: String, services: AppServices) throws {
        guard let item = try services.plans.activePlan()?.orderedDays.first?.orderedItems.first else { return }
        try services.exercises.update(item.exerciseID, now: services.now()) { exercise in
            switch change {
            case "help": exercise.loadType = .assistance
            case "noWeight": exercise.equipment = .bodyweight
            default: exercise.name = change
            }
        }
    }

    /// Starts a day of the active plan as an open workout, the way the Today screen does: `WorkoutStore.start(planDay:)`
    /// builds the workout from the plan and the stored history; nothing is invented. Does nothing when a workout is already
    /// open or there is no plan day.
    /// - Parameter setsDone: So many sets are logged as planned, in their order, one rest apart, the last rest just over. Each
    ///   has the answer "2 more". Negative: all but so many.
    private static func startPlannedWorkout(day number: Int, setsDone: Int, services: AppServices) throws {
        guard try services.workouts.openWorkout() == nil else { return }
        let plans = try services.plans.plans()
        guard let plan = try services.plans.activePlan() ?? plans.first, plan.orderedDays.indices.contains(number - 1) else { return }
        let day = plan.orderedDays[number - 1], now = services.now()
        guard setsDone != 0 else {
            try services.workouts.start(planDay: day.id, now: now)
            return
        }
        let pause: TimeInterval = 160
        let sets = day.orderedItems.reduce(0) { $0 + $1.plannedSets }
        let count = setsDone > 0 ? min(setsDone, sets) : max(sets + setsDone, 0)
        let workout = try services.workouts.start(planDay: day.id, now: now.addingTimeInterval(-pause * Double(count) - 60))
        for index in 0..<count {
            let logged = try services.workouts.logged(workout.id)
            guard let next = logged.upcomingSet else { return }
            let time = now.addingTimeInterval(-pause * Double(count - index))
            let length = index == count - 1 ? logged.restLength(afterSet: next.setID) ?? 0 : pause
            let result = try services.workouts.logSet(next.setID, in: workout.id, rest: nil, now: index == count - 1 ? now.addingTimeInterval(-length - 5) : time)
            if let question = result.logged.log.question(in: result.logged.workout), question.id == next.setID {
                try services.workouts.answerQuestion(2, in: workout.id, rest: nil, now: time)
            }
        }
    }
}
