import Foundation
import LiftCore
import LiftData
import SwiftData
import SwiftUI
import Testing
@testable import NextSet

/// Launch arguments and what a launch opens (`LaunchOptions`, `AppBootstrap`, `AppModel`).
@MainActor
@Suite("Shell launch", .serialized)
struct ShellLaunchTests {
    private let host = ["XCTestConfigurationFilePath": "/tmp/x"]

    // MARK: LaunchOptions

    @Test("A normal launch has every option off")
    func normalLaunch() {
        let options = LaunchOptions(arguments: ["/path/NextSet"], environment: [:])
        #expect(options == LaunchOptions())
        #expect(!options.isUITesting)
        #expect(!options.isHostingUnitTests)
        #expect(!options.usesEphemeralData)
        #expect(options.appearance == nil)
    }

    @Test("The test backup file is named only under UI testing")
    func backupTestFileArgument() {
        let arguments = ["/path/NextSet", "-uiTesting", "-uiTestingBackupFile", "sample"]
        #expect(LaunchOptions(arguments: arguments, environment: [:]).backupTestFile == "sample")
        #expect(LaunchOptions(arguments: ["/path/NextSet", "-uiTestingBackupFile", "sample"], environment: [:]).backupTestFile == nil)
    }

    @Test("UI-test arguments are parsed")
    func uiTestArguments() {
        let options = LaunchOptions(
            arguments: [
                "/path/NextSet", "-uiTesting", "-uiTestingOnboarding", "-uiTestingKeepData",
                "-uiTestingSeedHistory", "-uiTestingOpenWorkout", "-uiTestingStoreFailure",
                "-uiTestingGallery", "-uiTestingAppearance", "dark",
            ],
            environment: [:]
        )
        #expect(options.isUITesting)
        #expect(options.usesEphemeralData)
        #expect(options.showsOnboarding)
        #expect(options.keepsData)
        #expect(options.seedsHistory)
        #expect(options.opensWorkout)
        #expect(options.simulatesStoreFailure)
        #expect(options.showsGallery)
        #expect(options.appearance == .dark)
        #expect(options.appearance?.colorScheme == .dark)
    }

    @Test("The history argument is the one TestFixtures names")
    func historyArgument() {
        #expect(LaunchOptions.seedHistoryArgument == TestFixtures.launchArgument)
        #expect(LaunchOptions.seedHistoryArgument == "-uiTestingSeedHistory")
    }

    @Test("Without -uiTesting the other test arguments do nothing")
    func testArgumentsNeedUITesting() {
        let options = LaunchOptions(
            arguments: [
                "-uiTestingOnboarding", "-uiTestingKeepData", "-uiTestingSeedHistory", "-uiTestingOpenWorkout",
                "-uiTestingStoreFailure", "-uiTestingGallery", "-uiTestingAppearance", "dark",
                "-uiTestingNow", "2026-03-15T09:30:00Z",
            ],
            environment: [:]
        )
        #expect(options == LaunchOptions())
    }

    @Test("The appearance needs a known value", arguments: [
        (["-uiTesting", "-uiTestingAppearance", "light"], LaunchOptions.Appearance.light as LaunchOptions.Appearance?),
        (["-uiTesting", "-uiTestingAppearance", "dark"], .dark),
        (["-uiTesting", "-uiTestingAppearance", "sepia"], nil),
        (["-uiTesting", "-uiTestingAppearance"], nil),
        (["-uiTesting"], nil),
    ])
    func appearance(arguments: [String], expected: LaunchOptions.Appearance?) {
        #expect(LaunchOptions(arguments: arguments, environment: [:]).appearance == expected)
    }

    @Test("-uiTestingTimerAlerts needs a known value and -uiTesting", arguments: [
        (["-uiTesting", "-uiTestingTimerAlerts", "system"], LaunchOptions.TimerAlerts.system as LaunchOptions.TimerAlerts?),
        (["-uiTesting", "-uiTestingTimerAlerts", "denied"], .denied),
        (["-uiTesting", "-uiTestingTimerAlerts", "loud"], nil),
        (["-uiTesting", "-uiTestingTimerAlerts"], nil),
        (["-uiTestingTimerAlerts", "system"], nil),
        (["-uiTesting"], nil),
    ])
    func timerAlerts(arguments: [String], expected: LaunchOptions.TimerAlerts?) {
        #expect(LaunchOptions(arguments: arguments, environment: [:]).timerAlerts == expected)
    }

    @Test("The visuals gallery and the motion of the figures are chosen only under UI testing")
    func visuals() {
        let arguments = ["-uiTestingVisuals", "map", "-uiTestingFigureMotion", "moving"]
        let options = LaunchOptions(arguments: ["-uiTesting"] + arguments, environment: [:])
        #expect(options.visualsPage == "map")
        #expect(LaunchOptions(arguments: ["-uiTesting", "-uiTestingDesign", "chips"], environment: [:]).designPage == "chips")
        #expect(LaunchOptions(arguments: ["-uiTestingDesign", "chips"], environment: [:]).designPage == nil)
        #expect(options.figureMotion == .moving)
        #expect(LaunchOptions(arguments: arguments, environment: [:]) == LaunchOptions())
        #expect(LaunchOptions(arguments: ["-uiTesting", "-uiTestingFigureMotion", "fast"], environment: [:]).figureMotion == nil)
    }

    @Test("The widget gallery is chosen only under UI testing")
    func widgetGallery() {
        #expect(LaunchOptions(arguments: ["-uiTesting", "-uiTestingWidgets", "lock"], environment: [:]).widgetsPage == "lock")
        #expect(LaunchOptions(arguments: ["-uiTestingWidgets", "lock"], environment: [:]).widgetsPage == nil)
    }

    @Test("A unit-test host is recognised and uses throw-away data")
    func unitTestHost() {
        let options = LaunchOptions(arguments: ["/path/NextSet"], environment: host)
        #expect(options.isHostingUnitTests)
        #expect(!options.isUITesting)
        #expect(options.usesEphemeralData)
        #expect(LaunchEnvironment.options.isHostingUnitTests)
    }

    @Test("-uiTestingNow is an ISO 8601 instant, or a date that means noon on that day")
    func nowArgument() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let jerusalem = try #require(TimeZone(identifier: "Asia/Jerusalem"))
        // 2026-03-15T09:30:00Z
        let instant = Date(timeIntervalSince1970: 1_773_567_000)
        #expect(LaunchOptions.date(fromArgument: "2026-03-15T09:30:00Z") == instant)
        #expect(LaunchOptions.date(fromArgument: "2026-03-15T11:30:00+02:00") == instant)
        #expect(LaunchOptions.date(fromArgument: "2026-03-15T09:30:00Z", timeZone: jerusalem) == instant)
        // A date alone: 12:00 in the given time zone (Israel is at UTC+2 on that day).
        #expect(LaunchOptions.date(fromArgument: "2026-03-15", timeZone: utc) == Date(timeIntervalSince1970: 1_773_576_000))
        #expect(LaunchOptions.date(fromArgument: "2026-03-15", timeZone: jerusalem) == Date(timeIntervalSince1970: 1_773_568_800))
        for text in ["", "now", "15.3.2026", "2026-13-45", "09:30"] {
            #expect(LaunchOptions.date(fromArgument: text, timeZone: utc) == nil, "\(text) is not a date")
        }

        let frozen = LaunchOptions(arguments: ["-uiTesting", "-uiTestingNow", "2026-03-15T09:30:00Z"], environment: [:])
        #expect(frozen.fixedNow == instant)
        let running = LaunchOptions(arguments: ["-uiTesting", "-uiTestingNow", "2026-03-15T09:30:00Z", "-uiTestingClockRuns"], environment: [:]).clock
        let first = running.now()
        Thread.sleep(forTimeInterval: 0.05)
        #expect(first >= instant && running.now() > first)
        #expect(frozen.clock.now() == instant)
        // Not a date, no value, no -uiTesting: the system clock.
        #expect(LaunchOptions(arguments: ["-uiTesting", "-uiTestingNow", "soon"], environment: [:]).fixedNow == nil)
        #expect(LaunchOptions(arguments: ["-uiTesting", "-uiTestingNow"], environment: [:]).fixedNow == nil)
        #expect(LaunchOptions(arguments: ["-uiTestingNow", "2026-03-15T09:30:00Z"], environment: [:]) == LaunchOptions())
        let before = Date()
        let system = LaunchOptions(arguments: ["-uiTesting"], environment: [:]).clock.now()
        #expect(system >= before && system <= Date())
    }

    // MARK: AppBootstrap

    private func uiTestOptions(_ extra: [String] = []) -> LaunchOptions {
        LaunchOptions(arguments: ["-uiTesting"] + extra, environment: [:])
    }

    private func dependencies(_ options: LaunchOptions) throws -> AppServices {
        try AppBootstrap.start(options: options).get()
    }

    @Test("With -uiTestingNow the services, the seeded history and the open workout use the frozen clock")
    func uiTestLaunchWithFrozenClock() throws {
        let instant = Date(timeIntervalSince1970: 1_773_567_000)
        let app = try dependencies(uiTestOptions([
            "-uiTestingNow", "2026-03-15T09:30:00Z", "-uiTestingSeedHistory", "-uiTestingOpenWorkout",
        ]))
        #expect(app.now() == instant)
        #expect(app.clock.now() == instant)

        let expected = TestFixtures.syntheticHistory(now: instant, calendar: .current)
        let history = try app.workouts.history()
        #expect(history.count == expected.workouts.count)
        #expect(Set(history.map(\.startedAt)) == Set(expected.workouts.map(\.startedAt)))
        #expect(history.allSatisfy { $0.startedAt < instant }, "The history lies before the frozen now")
        #expect(try app.workouts.openWorkout()?.startedAt == instant)

        // Without the argument the clock is the system's.
        let before = Date()
        let live = try dependencies(uiTestOptions()).now()
        #expect(live >= before && live <= Date())
    }

    @Test("A rest timer that was running is restored by a launch that keeps its data")
    func uiTestLaunchRestoresTheRestTimer() throws {
        let saved: RestTimerState
        do {
            let first = try dependencies(uiTestOptions(["-uiTestingNow", "2026-03-15T09:30:00Z"]))
            #expect(first.restTimer.state == nil, "A fresh launch has no timer")
            first.restTimer.start(seconds: 120, exerciseName: "Squat")
            saved = try #require(first.restTimer.state)
        }
        do {
            let relaunched = try dependencies(uiTestOptions(["-uiTestingKeepData", "-uiTestingNow", "2026-03-15T09:31:00Z"]))
            #expect(relaunched.restTimer.state == saved)
            #expect(relaunched.restTimer.secondsRemaining(at: relaunched.now()) == 60)
        }
        do {
            let later = try dependencies(uiTestOptions(["-uiTestingKeepData", "-uiTestingNow", "2026-03-15T10:00:00Z"]))
            #expect(later.restTimer.state == nil, "A rest that ended while the app was closed is gone")
        }
        let fresh = try dependencies(uiTestOptions())
        #expect(fresh.restTimer.state == nil)
    }

    @Test("A simulated store failure is returned, not thrown")
    func simulatedFailure() {
        let result = AppBootstrap.start(options: uiTestOptions(["-uiTestingStoreFailure"]))
        guard case .failure(let error) = result else {
            Issue.record("Expected a failure")
            return
        }
        guard case .storeUnavailable = error else {
            Issue.record("Expected storeUnavailable, got \(error)")
            return
        }
        let model = AppModel(options: uiTestOptions(["-uiTestingStoreFailure"]))
        guard case .failed = model.state else {
            Issue.record("The app model must be in the failed state")
            return
        }
        model.retry()
        guard case .failed = model.state else {
            Issue.record("A retry with the same failure stays failed")
            return
        }
    }

    @Test("A UI-test launch has the library, the example plan and the onboarding done")
    func uiTestLaunchIsSeeded() throws {
        let app = try dependencies(uiTestOptions())
        let store = RecordStore(context: app.container.mainContext)
        let plans = try store.planRecords()
        #expect(plans.count == 1)
        #expect(plans.first?.isActive == true)
        #expect(plans.first?.days.count == 4)
        #expect(try store.exerciseRecords().count == SeedData.exerciseLibrary().count)
        #expect(try store.workoutRecords().isEmpty)
        #expect(app.settings.onboardingCompleted)
        #expect(app.settings.weightUnit == .kg)
        #expect(app.settings !== SharedSettings.shared)
    }

    @Test("With -uiTestingOnboarding nothing is seeded and the onboarding is pending")
    func uiTestLaunchWithOnboarding() throws {
        let app = try dependencies(uiTestOptions(["-uiTestingOnboarding"]))
        let store = RecordStore(context: app.container.mainContext)
        #expect(try store.planRecords().isEmpty)
        #expect(try store.exerciseRecords().isEmpty)
        #expect(!app.settings.onboardingCompleted)
    }

    @Test("With -uiTestingOpenWorkout the first day of the example plan is an open workout")
    func uiTestLaunchWithOpenWorkout() throws {
        let app = try dependencies(uiTestOptions(["-uiTestingOpenWorkout"]))
        let store = RecordStore(context: app.container.mainContext)
        let open = try store.workoutRecords(status: .open)
        #expect(open.count == 1)
        let firstDay = try #require(try store.planRecords().first?.orderedDays.first)
        #expect(open.first?.name == firstDay.name)
        #expect(open.first?.planDayID == firstDay.id)
        #expect(try app.workouts.openWorkout()?.id == open.first?.id)
        #expect(try app.workouts.openWorkoutID() == open.first?.id)
        // No history: nothing is prefilled with a weight, nothing is invented.
        #expect(open.first?.exercises.isEmpty == false)
        #expect(open.first?.exercises.allSatisfy { entry in entry.sets.allSatisfy { $0.weightKg == nil } } == true)
    }

    @Test("With -uiTestingSeedHistory the store holds the synthetic history of TestFixtures")
    func uiTestLaunchWithHistory() throws {
        let app = try dependencies(uiTestOptions(["-uiTestingSeedHistory"]))
        let expected = TestFixtures.syntheticHistory(now: Date(), calendar: .current)
        #expect(expected.workouts.count == 24)
        let history = try app.workouts.history()
        #expect(history.count == expected.workouts.count)
        #expect(Set(history.map(\.id)) == Set(expected.workouts.map(\.id)))
        #expect(try app.workouts.openWorkout() == nil)
        #expect(try app.workouts.standaloneCardio().count == expected.cardio.count)
        #expect(try app.body.measurements().count == expected.bodyMeasurements.count)
        #expect(try app.body.goal() != nil)
        #expect(try app.plans.plans().count == 1)
        #expect(try app.plans.activePlan()?.days.count == 4)
        #expect(try app.exercises.exercises(archived: .all).count == SeedData.exerciseLibrary().count)
        #expect(app.settings.onboardingCompleted)
    }

    @Test("Without the argument no history is seeded, and the onboarding launch stays empty with it")
    func historyNeedsItsArgument() throws {
        let plain = try dependencies(uiTestOptions())
        #expect(try plain.workouts.history().isEmpty)
        #expect(try plain.body.measurements().isEmpty)

        let onboarding = try dependencies(uiTestOptions(["-uiTestingOnboarding", "-uiTestingSeedHistory"]))
        #expect(try onboarding.workouts.history().isEmpty)
        #expect(try onboarding.plans.plans().isEmpty)
        #expect(try onboarding.exercises.exercises(archived: .all).isEmpty)
        #expect(!onboarding.settings.onboardingCompleted)
    }

    @Test("History and an open workout together: the workout is prefilled from the history")
    func uiTestLaunchWithHistoryAndOpenWorkout() throws {
        let app = try dependencies(uiTestOptions(["-uiTestingSeedHistory", "-uiTestingOpenWorkout"]))
        let open = try #require(try app.workouts.openWorkout())
        #expect(try app.workouts.history().count == 24)
        let firstDay = try #require(try app.plans.activePlan()?.orderedDays.first)
        #expect(open.planDayID == firstDay.id)
        let sets = open.exercises.flatMap(\.sets)
        #expect(sets.contains { $0.weightKg != nil }, "Six sessions of history give the sets a weight")
        #expect(sets.allSatisfy { $0.rir == nil }, "RIR is never prefilled")
        #expect(sets.allSatisfy { $0.completedAt == nil }, "Nothing is done yet")
    }

    @Test("The services of a launch share one container, one undo service and one set of counters")
    func servicesShareState() throws {
        let app = try dependencies(uiTestOptions())
        #expect(app.context === app.container.mainContext)
        #expect(app.changes === StoreChanges.shared(for: app.container))
        #expect(app.workouts.changes === app.changes)
        #expect(app.undo.duration == AppServices.undoDuration)
        #expect(AppServices.undoDuration >= UndoService.minimumDuration)
        #expect(AppServices.voiceOverUndoDuration > AppServices.undoDuration)
        #expect(app.backup.settings === app.settings)

        // A delete through a store with the app's undo service is what the toast shows.
        let plans = app.changes.plans
        let day = try #require(try app.plans.activePlan()?.orderedDays.first)
        try app.plans.deleteDay(day.id, undo: app.undo)
        #expect(app.changes.plans > plans)
        #expect(app.undo.pending?.kind == .planDay)
        #expect(try app.plans.activePlan()?.days.count == 3)
        try app.undo.performUndo()
        #expect(app.undo.pending == nil)
        #expect(try app.plans.activePlan()?.days.count == 4)
    }

    @Test("-uiTestingKeepData keeps the store and the settings of the previous launch; a fresh launch resets them")
    func keepData() throws {
        do {
            let first = try dependencies(uiTestOptions())
            first.settings.weightUnit = .lb
            first.settings.hapticsOn = false
            let store = RecordStore(context: first.container.mainContext)
            try store.upsert(SeedData.emptyPlan(name: "Second", isActive: false, sortOrder: 1, updatedAt: Date()))
        }
        do {
            let second = try dependencies(uiTestOptions(["-uiTestingKeepData"]))
            #expect(second.settings.weightUnit == .lb)
            #expect(!second.settings.hapticsOn)
            #expect(second.settings.onboardingCompleted)
            #expect(try RecordStore(context: second.container.mainContext).planRecords().count == 2)
        }
        let fresh = try dependencies(uiTestOptions())
        #expect(fresh.settings.weightUnit == .kg)
        #expect(fresh.settings.hapticsOn)
        #expect(try RecordStore(context: fresh.container.mainContext).planRecords().count == 1)
    }

    @Test("The unit-test host gets a seeded in-memory store")
    func unitTestHostLaunch() throws {
        let app = try dependencies(LaunchOptions(arguments: [], environment: host))
        let store = RecordStore(context: app.container.mainContext)
        #expect(try store.planRecords().count == 1)
        #expect(app.settings.onboardingCompleted)
        #expect(app.settings !== SharedSettings.shared)
    }

    @Test("The UI-test store lives in the temporary directory, not in the App Group")
    func uiTestStoreLocation() {
        let url = AppBootstrap.uiTestStoreURL()
        #expect(url.lastPathComponent == ModelContainerFactory.storeFileName)
        #expect(url.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        #expect(url.deletingLastPathComponent().lastPathComponent == AppBootstrap.uiTestStoreFolder)
    }

    @Test("The store error screen offers the store files that exist")
    func existingStoreFiles() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nextset-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appendingPathComponent(ModelContainerFactory.storeFileName, isDirectory: false)

        #expect(StoreErrorView.existingStoreFiles(store: store).isEmpty)

        try Data("a".utf8).write(to: store)
        try Data("b".utf8).write(to: URL(fileURLWithPath: store.path + "-wal"))
        let names = StoreErrorView.existingStoreFiles(store: store).map(\.lastPathComponent)
        #expect(names == [ModelContainerFactory.storeFileName, ModelContainerFactory.storeFileName + "-wal"])
    }
}
