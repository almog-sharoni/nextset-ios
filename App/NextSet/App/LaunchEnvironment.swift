import Foundation
import LiftData

/// How the current process was started: normally, by the UI tests, or as the host of the unit tests.
///
/// Code that opens the SwiftData store, asks for permissions or schedules notifications must check
/// ``usesEphemeralData`` first, so that tests never touch real data.
///
/// The launch arguments are documented in `docs/CONTRIBUTING.md` section 7. They are parsed once into
/// ``LaunchOptions`` (``options``); read every argument through that type, never from `ProcessInfo`.
enum LaunchEnvironment {
    /// Launch argument passed by the UI tests (ARCHITECTURE section 7).
    static let uiTestingArgument = "-uiTesting"

    /// Environment variable that XCTest sets in the process that hosts a test bundle.
    static let testConfigurationVariable = "XCTestConfigurationFilePath"

    /// The options this process was started with.
    static let options = LaunchOptions(
        arguments: ProcessInfo.processInfo.arguments,
        environment: ProcessInfo.processInfo.environment
    )

    /// `true` when the app was launched by the UI tests with `-uiTesting`.
    static var isUITesting: Bool {
        options.isUITesting
    }

    /// `true` when the app is running only as the host of the unit-test bundle.
    static var isHostingUnitTests: Bool {
        options.isHostingUnitTests
    }

    /// `true` when nothing may be read from or written to the user's real data: UI tests and unit tests.
    static var usesEphemeralData: Bool {
        options.usesEphemeralData
    }

    /// Whether `arguments` contain the UI-testing flag.
    static func isUITesting(arguments: [String]) -> Bool {
        arguments.contains(uiTestingArgument)
    }

    /// Whether `environment` belongs to a process that hosts a test bundle.
    static func isHostingUnitTests(environment: [String: String]) -> Bool {
        environment[testConfigurationVariable] != nil
    }
}

/// The launch arguments the app understands, parsed.
///
/// Every `-uiTesting…` argument is honoured only together with `-uiTesting`: a stray argument can never
/// change what a normal launch does.
///
/// | Argument | Effect |
/// |---|---|
/// | `-uiTesting` | UI-testing mode: a fresh temporary store and fresh settings (never the user's), the exercise library and the example plan seeded, onboarding done. |
/// | `-uiTestingOnboarding` | With `-uiTesting`: nothing is seeded and the onboarding is shown. |
/// | `-uiTestingKeepData` | With `-uiTesting`: keeps the temporary store and settings of the previous UI-test launch (relaunch tests) and seeds nothing. |
/// | `-uiTestingSeedHistory` | With `-uiTesting`: adds the synthetic history of `TestFixtures` to the fresh store (24 finished workouts over six weeks, cardio, body weights, a waist value, a goal). Test and screenshot data only. No effect together with `-uiTestingOnboarding` or `-uiTestingKeepData`. |
/// | `-uiTestingOpenWorkout` | With `-uiTesting`: starts the first workout of the example plan before the first screen, so the app launches into an open workout (crash recovery path). |
/// | `-uiTestingDay <n>` | With `-uiTestingOpenWorkout`: opens the n-th day of the example plan (1 to 4) instead of the first one: each has another colour. |
/// | `-uiTestingSetsDone <n>` | With `-uiTestingOpenWorkout`: the first n sets are done and answered, the way a tap does it; with a negative number all but the last n. Needs `-uiTestingSeedHistory` for the weights. |
/// | `-uiTestingLongUndo` | With `-uiTesting`: the Undo message stays 60 seconds instead of 6, for a test that taps it on a slow simulator. |
/// | `-uiTestingStoreFailure` | With `-uiTesting`: the store "fails" to open and the error screen is shown. |
/// | `-uiTestingFirstExercise <name>` / `help` / `noWeight` | With `-uiTesting`: the first exercise of the example plan gets this name, or is one whose weight is help or that needs no weight. |
/// | `-uiTestingSecondExercise <name>` | With `-uiTesting`: the second exercise of the example plan gets this name. |
/// | `-uiTestingReduceMotion` | With `-uiTesting`: as with Reduce Motion. |
/// | `-uiTestingStalls <seconds>` | With `-uiTesting`, debug builds only: the main thread stands still for so long again and again, as on a busy phone. `dial=` in the probe tells what the fingers did meanwhile (`DialTrace`). |
/// | `-uiTestingGallery` | With `-uiTesting`: the settings get a row with the seam gallery (the views the features share), and Progress a button with chart samples. |
/// | `-uiTestingAppearance light` / `dark` | With `-uiTesting`: forces the colour scheme. |
/// | `-uiTestingDarkPhone` | With `-uiTesting`, debug builds only: the window is dark, as on a dark phone. The status bar follows it, which it does not with `-uiTestingAppearance`. |
/// | `-uiTestingTimerAlerts system` / `denied` | With `-uiTesting`: what the rest timer does outside the app. Without the argument a test launch posts no notification, starts no Live Activity and never asks for a permission. `system` uses the real services (the permission prompt appears at the first rest); `denied` behaves as if the user had refused notifications. |
/// | `-uiTestingReminders system` / `soon` / `denied` | With `-uiTesting`: what the reminders do. Without the argument a test launch posts no reminder and never asks for a permission (asking is answered with yes). `system` uses the real notification centre; `soon` too, and the first reminder handed over fires after 15 seconds; `denied` behaves as if the user had refused notifications. |
/// | `-uiTestingNow <ISO date>` | With `-uiTesting`: freezes the clock of the app (`AppServices.now()`) at that instant, e.g. `2026-03-15T09:30:00Z`; a date alone (`2026-03-15`) means 12:00 on that day in the time zone of the device. The seeded history and an open workout are dated relative to it. A value that cannot be read is ignored. |
/// | `-uiTestingClockRuns` | With `-uiTestingNow`: the clock starts at that instant and runs, for tests in which a rest ends. |
/// | `-uiTestingDesign <page>` | With `-uiTesting`, debug builds only: a page of the gallery of the design-system parts instead of the app (`DesignGallery.Page`). |
/// | `-uiTestingWidgets <page>` | With `-uiTesting`, debug builds only: a page of the gallery of the widgets instead of the app (`WidgetGallery`). |
/// | `-uiTestingVisuals <page>` | With `-uiTesting`, debug builds only: the gallery of the exercise figures, badges and muscle map instead of the app (`VisualsGalleryView.Page`). |
/// | `-uiTestingFigureMotion moving` / `still` | With `-uiTesting`: whether exercise figures move when they appear. Without the argument they are still in a test launch, as with Reduce Motion. |
/// | `-body3d "<settings>"` | Debug builds only, the one argument that works without `-uiTesting`, so that the owner's phone can try it: the workout shows the 3D body, and `-uiTestingDesign body3d` takes its settings from here (`Body3DOptions`). |
/// | `-uiTestingBackupFile <name>` | With `-uiTesting`: "Choose a backup file" opens the built-in test file of that name (`sample`, `newer`, `broken`). |
struct LaunchOptions: Equatable, Sendable {
    /// A forced colour scheme.
    enum Appearance: String, Sendable {
        case light
        case dark
    }

    /// What the rest timer does outside the app in a test launch.
    enum TimerAlerts: String, Sendable {
        /// The real notification centre and the real Live Activity.
        case system
        /// As if the user had refused notifications.
        case denied
    }

    /// What the reminders do in a test launch.
    enum ReminderAlerts: String, Sendable {
        case system
        case soon
        /// As `soon`, but late enough to get back to the workout screen before it fires.
        case later
        case denied
    }

    /// Shows the onboarding instead of seeding the example plan.
    static let onboardingArgument = "-uiTestingOnboarding"
    /// Keeps the data of the previous UI-test launch.
    static let keepDataArgument = "-uiTestingKeepData"
    /// Seeds the history fixtures (`TestFixtures.launchArgument`, `-uiTestingSeedHistory`).
    static let seedHistoryArgument = TestFixtures.launchArgument
    /// Launches into an open workout.
    static let openWorkoutArgument = "-uiTestingOpenWorkout"
    /// The day of the example plan that is opened; followed by its number.
    static let dayArgument = "-uiTestingDay"
    /// Sets that are done already; followed by their number.
    static let setsDoneArgument = "-uiTestingSetsDone"
    /// Changes the first exercise of the example plan.
    static let firstExerciseArgument = "-uiTestingFirstExercise"
    /// Gives the second exercise of the example plan a name; followed by it.
    static let secondExerciseArgument = "-uiTestingSecondExercise"
    /// The screens behave as with Reduce Motion, which a test cannot switch on in the simulator.
    static let reduceMotionArgument = "-uiTestingReduceMotion"
    /// Simulates a store that cannot be opened.
    static let storeFailureArgument = "-uiTestingStoreFailure"
    /// Shows the row of the seam gallery in the settings.
    static let galleryArgument = "-uiTestingGallery"
    /// Forces the colour scheme; followed by `light` or `dark`.
    static let appearanceArgument = "-uiTestingAppearance"
    static let darkPhoneArgument = "-uiTestingDarkPhone"
    /// Freezes the clock of the app; followed by an ISO 8601 instant or date.
    static let nowArgument = "-uiTestingNow"
    /// Lets the clock run from the instant of ``nowArgument``.
    static let clockRunsArgument = "-uiTestingClockRuns"
    /// Chooses the notification and Live Activity of the rest timer; followed by `system` or `denied`.
    static let timerAlertsArgument = "-uiTestingTimerAlerts"
    /// Chooses the notification centre of the reminders; followed by `system`, `soon`, `later` or `denied`.
    static let reminderAlertsArgument = "-uiTestingReminders"

    /// Makes "Choose a backup file" open a built-in test file; followed by its name (`BackupTestFile`).
    static let backupFileArgument = "-uiTestingBackupFile"

    /// Shows a page of the gallery of the design-system parts instead of the app; followed by its name.
    static let designArgument = "-uiTestingDesign"
    /// Shows a page of the widget gallery instead of the app; followed by its name.
    static let widgetsArgument = "-uiTestingWidgets"
    /// Shows a page of the visuals gallery instead of the app; followed by its name.
    static let visualsArgument = "-uiTestingVisuals"
    /// Whether exercise figures move when they appear; followed by `moving` or `still`.
    static let figureMotionArgument = "-uiTestingFigureMotion"

    /// Launched by the UI tests (`-uiTesting`).
    var isUITesting = false
    /// Running as the host of the unit-test bundle.
    var isHostingUnitTests = false
    /// Show the onboarding (UI tests only).
    var showsOnboarding = false
    /// Keep the data of the previous UI-test launch (UI tests only).
    var keepsData = false
    /// Seed the history fixtures of `TestFixtures` (UI tests only).
    var seedsHistory = false
    /// Launch into an open workout (UI tests only).
    var opensWorkout = false
    /// Which day of the plan that is, from 1 (UI tests only).
    var openedDay = 1
    /// How many of its sets are done already; negative: all but so many (UI tests only).
    var setsDone = 0
    /// Pretend the store cannot be opened (UI tests only).
    var simulatesStoreFailure = false
    /// Show the seam gallery (UI tests only).
    var showsGallery = false
    /// A forced colour scheme (UI tests only); `nil` follows the system.
    var appearance: Appearance?
    /// The window is dark, as on a phone that is dark itself; ``appearance`` is a wish of the app and hides what follows the phone.
    var isDarkPhone = false
    /// The instant the clock of the app is frozen at (UI tests only); `nil` for the system clock.
    var fixedNow: Date?
    /// The clock starts at ``fixedNow`` and runs (UI tests only).
    var clockRuns = false
    /// The notification and Live Activity of the rest timer (UI tests only); `nil` for none.
    var timerAlerts: TimerAlerts?
    /// The notification centre of the reminders (UI tests only); `nil` for one that only remembers.
    var reminderAlerts: ReminderAlerts?

    /// The test backup file the restore opens (UI tests only); `nil` shows the system file picker.
    var backupTestFile: String?

    /// Another name for the first exercise of the example plan, or `help` / `noWeight` for one that is counted that way
    /// (UI tests only): for pictures of long names and of the other kinds of weight.
    var firstExercise: String?
    /// The name of the second exercise of the example plan (UI tests only).
    var secondExercise: String?
    /// Whether the app behaves as with Reduce Motion (UI tests only).
    var reducesMotion = false

    /// The page of the design gallery to show instead of the app (UI tests only); `nil` for the app.
    var designPage: String?

    /// The page of the visuals gallery to show instead of the app (UI tests only); `nil` for the app.
    var visualsPage: String?

    /// The page of the widget gallery to show instead of the app (UI tests only); `nil` for the app.
    var widgetsPage: String?

    /// The 3D body instead of today's person in the workout, and the settings of its gallery page (debug builds only); `nil`
    /// for the app as it is.
    var body3D: Body3DOptions?

    /// Whether exercise figures move when they appear (UI tests only); `nil`: automatic.
    var figureMotion: FigureMotion?

    /// `true` when nothing may be read from or written to the user's real data: UI tests and unit tests.
    var usesEphemeralData: Bool {
        isUITesting || isHostingUnitTests
    }

    /// Creates options with everything off: a normal launch.
    init() {}

    /// Parses launch arguments and the process environment.
    /// - Parameters:
    ///   - arguments: `ProcessInfo.processInfo.arguments`.
    ///   - environment: `ProcessInfo.processInfo.environment`.
    init(arguments: [String], environment: [String: String]) {
        isHostingUnitTests = LaunchEnvironment.isHostingUnitTests(environment: environment)
        isUITesting = LaunchEnvironment.isUITesting(arguments: arguments)
        #if DEBUG
        if let index = arguments.firstIndex(of: Body3DOptions.argument) {
            body3D = Body3DOptions(index + 1 < arguments.count && !arguments[index + 1].hasPrefix("-") ? arguments[index + 1] : "")
        }
        #endif
        guard isUITesting else { return }
        showsOnboarding = arguments.contains(Self.onboardingArgument)
        keepsData = arguments.contains(Self.keepDataArgument)
        seedsHistory = arguments.contains(Self.seedHistoryArgument)
        opensWorkout = arguments.contains(Self.openWorkoutArgument)
        if let index = arguments.firstIndex(of: Self.dayArgument), index + 1 < arguments.count {
            openedDay = Int(arguments[index + 1]) ?? 1
        }
        if let index = arguments.firstIndex(of: Self.setsDoneArgument), index + 1 < arguments.count {
            setsDone = Int(arguments[index + 1]) ?? 0
        }
        simulatesStoreFailure = arguments.contains(Self.storeFailureArgument)
        showsGallery = arguments.contains(Self.galleryArgument)
        if let index = arguments.firstIndex(of: Self.appearanceArgument), index + 1 < arguments.count {
            appearance = Appearance(rawValue: arguments[index + 1])
        }
        if let index = arguments.firstIndex(of: Self.nowArgument), index + 1 < arguments.count {
            fixedNow = Self.date(fromArgument: arguments[index + 1])
        }
        clockRuns = arguments.contains(Self.clockRunsArgument)
        if let index = arguments.firstIndex(of: Self.timerAlertsArgument), index + 1 < arguments.count {
            timerAlerts = TimerAlerts(rawValue: arguments[index + 1])
        }
        if let index = arguments.firstIndex(of: Self.reminderAlertsArgument), index + 1 < arguments.count {
            reminderAlerts = ReminderAlerts(rawValue: arguments[index + 1])
        }
        if let index = arguments.firstIndex(of: Self.backupFileArgument), index + 1 < arguments.count {
            backupTestFile = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: Self.firstExerciseArgument), index + 1 < arguments.count {
            firstExercise = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: Self.secondExerciseArgument), index + 1 < arguments.count {
            secondExercise = arguments[index + 1]
        }
        reducesMotion = arguments.contains(Self.reduceMotionArgument)
        isDarkPhone = arguments.contains(Self.darkPhoneArgument)
        if let index = arguments.firstIndex(of: Self.designArgument), index + 1 < arguments.count {
            designPage = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: Self.widgetsArgument), index + 1 < arguments.count {
            widgetsPage = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: Self.visualsArgument), index + 1 < arguments.count {
            visualsPage = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: Self.figureMotionArgument), index + 1 < arguments.count {
            figureMotion = FigureMotion(rawValue: arguments[index + 1])
        }
    }

    /// The clock of a launch with these options: frozen at ``fixedNow`` when that is set, else the
    /// system clock.
    var clock: AppClock {
        guard let fixedNow else { return .system }
        guard clockRuns else { return .fixed(fixedNow) }
        let start = Date()
        return AppClock { fixedNow.addingTimeInterval(Date().timeIntervalSince(start)) }
    }

    /// Reads the value of `-uiTestingNow`.
    /// - Parameters:
    ///   - text: An ISO 8601 instant with a time zone (`2026-03-15T09:30:00Z`,
    ///     `2026-03-15T11:30:00+02:00`) or a date alone (`2026-03-15`), which means 12:00 on that day.
    ///   - timeZone: The time zone a date alone is read in; the device's by default.
    /// - Returns: The instant, or `nil` when the text is neither.
    static func date(fromArgument text: String, timeZone: TimeZone = .current) -> Date? {
        let instant = ISO8601DateFormatter()
        instant.formatOptions = [.withInternetDateTime]
        if let date = instant.date(from: text) {
            return date
        }
        let day = ISO8601DateFormatter()
        day.formatOptions = [.withFullDate]
        day.timeZone = timeZone
        guard let midnight = day.date(from: text) else { return nil }
        return midnight.addingTimeInterval(12 * 3600)
    }
}
