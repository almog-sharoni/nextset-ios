import Foundation
import LiftCore
import LiftData
import Observation
import SwiftData
import SwiftUI

/// The data layer of the running app: the store, the stores on top of it, the change counters and the
/// undo service. **This is the one way a screen gets at data.**
///
/// One instance is created per launch by ``AppBootstrap`` and put into the environment by
/// ``AppRootView``:
///
/// ```swift
/// struct PlanRootView: View {
///     @Environment(AppServices.self) private var services
///     @State private var plan: PlanRecord?
///
///     var body: some View {
///         List { … }
///             // Runs when the screen appears and again whenever a plan changed, whoever changed it.
///             .task(id: services.changes.plans) {
///                 do { plan = try services.plans.activePlan() } catch { … }
///             }
///     }
///
///     private func delete(_ day: PlanDayRecord) {
///         // Passing `services.undo` makes the delete undoable: the shell shows the Undo toast.
///         do { try services.plans.deleteDay(day.id, undo: services.undo) } catch { … }
///     }
/// }
/// ```
///
/// Rules for feature code:
/// - Read and write through the stores below. They take and return LiftCore records, save at once and
///   throw ``StoreError``. Do not use `@Query`, `ModelContext` or `RecordStore` in a screen.
/// - To know when to read again, use the counter of ``changes`` that stands for the data
///   (`.task(id: services.changes.history) { … }`).
/// - Every delete passes `undo: services.undo`. Nothing else is needed for the toast.
/// - Settings are a separate environment object (`@Environment(SharedSettings.self)`), as are the
///   ``AppRouter`` and the ``ActiveWorkoutCoordinator``.
/// - "Now" is ``now()``, never `Date()`: pass it to every store call that takes `now:` and to every
///   presenter and LiftCore query that takes the current time. Under UI tests the clock can be frozen
///   (`-uiTestingNow`), so screenshots that show dates are the same on every run.
/// - The rest timer is ``restTimer``.
/// - Previews and unit tests get the same object from `shellPreviewEnvironment()` and
///   `AppServices(container:settings:)`.
@MainActor
@Observable
final class AppServices {
    /// How long an Undo toast stays when the user does nothing: 6 seconds (SPEC asks for at least 5). A UI test that
    /// has to find and tap it on a slow simulator asks for 60 with `-uiTesting -uiTestingLongUndo`.
    static let undoDuration: TimeInterval =
        Set(["-uiTesting", "-uiTestingLongUndo"]).isSubset(of: ProcessInfo.processInfo.arguments) ? 60 : 6
    /// How long an Undo toast stays while VoiceOver runs: long enough to hear it and reach the button.
    static let voiceOverUndoDuration: TimeInterval = 20

    /// The SwiftData container of the app (or a temporary one under tests and previews).
    let container: ModelContainer
    /// The settings. Views take them from the environment (`@Environment(SharedSettings.self)`); under
    /// tests they are a separate instance on its own `UserDefaults` suite, never `SharedSettings.shared`.
    let settings: SharedSettings
    /// The one undo service of the app. Pass it as `undo:` to every delete of a store.
    let undo: UndoService
    /// The clock of the app; read it through ``now()``.
    let clock: AppClock
    /// The rest timer of the open workout: started after a set is marked done, shown on the workout screen.
    let restTimer: RestTimerController
    /// The local reminders for training days and weigh-ins.
    let reminders: ReminderController
    /// Where the dial of the open workout stands, by set: the workout can be put aside and opened again. Never stored;
    /// gone when the app ends, and with the next workout.
    @ObservationIgnored var dialNumbers: (workoutID: UUID?, numbers: [UUID: Int]) = (nil, [:])

    /// Creates the services of one container.
    /// - Parameters:
    ///   - container: The store.
    ///   - settings: The settings that belong to it.
    ///   - clock: Where "now" comes from; the system clock by default. Tests and frozen UI-test
    ///     launches pass their own.
    init(
        container: ModelContainer, settings: SharedSettings, clock: AppClock = .system,
        restTimerEnvironment: RestTimerEnvironment? = nil, reminderCenter: (any ReminderCenter)? = nil
    ) {
        self.container = container
        self.settings = settings
        self.clock = clock
        let undo = UndoService()
        undo.duration = Self.undoDuration
        self.undo = undo
        self.restTimer = RestTimerController(settings: settings, clock: clock, environment: restTimerEnvironment)
        self.reminders = ReminderController(
            settings: settings, center: reminderCenter ?? LaunchEnvironment.options.makeReminderCenter()
        )
        restTimer.nextSet = { [weak self] timer in
            self.flatMap { RestTimerNextSet.make(for: timer, services: $0) }
        }
        restTimer.didChange = { [weak self] timer in
            guard let self, timer.setID != nil, let workoutID = timer.workoutID else { return }
            // When this cannot be saved the timer itself is right all the same.
            _ = try? self.workouts.keepRest(timer, in: workoutID)
        }
    }

    /// The current time. **Use this instead of `Date()`** in every feature: it is the system clock in
    /// the product and a fixed instant when the UI tests launch the app with `-uiTestingNow`.
    ///
    /// ```swift
    /// try services.workouts.start(planDay: day.id, now: services.now())
    /// let label = DateText.relativeDay(workout.startedAt, now: services.now())
    /// ```
    func now() -> Date {
        clock.now()
    }

    /// The main context of the container, or the one that took its place when a save failed. For the stores; a screen does not
    /// need it.
    var context: ModelContext { changes.current(container.mainContext) }

    /// The change counters of the container: `openWorkout`, `history`, `cardio`, `plans`, `exercises`,
    /// `body`. Observe the one that stands for what a screen shows.
    /// "Take it easy today": over at midnight.
    var isEasyDay: Bool {
        get { settings.isEasyDay(at: now()) }
        set { settings.easyDay = newValue ? DayKey(now(), calendar: .current) : nil }
    }

    var changes: StoreChanges { StoreChanges.shared(for: container) }

    /// Workouts: start, log, finish, discard, delete, history, previews for Today.
    var workouts: WorkoutStore { WorkoutStore(context: context, weightUnit: settings.weightUnit) }

    /// Plans, workout days and their items.
    var plans: PlanStore { PlanStore(context: context) }

    /// The exercise library.
    var exercises: ExerciseStore { ExerciseStore(context: context) }

    /// Body weight, waist and the goal.
    var body: BodyStore { BodyStore(context: context) }

    /// Export and restore of everything, settings included.
    var backup: BackupStore { BackupStore(context: context, settings: settings) }

    /// The exercise library and the example plan of the spec (onboarding).
    var seed: SeedStore { SeedStore(context: context) }
}

/// Where the app gets the current time (``AppServices/now()``).
///
/// The product uses ``system``. A UI-test launch with `-uiTestingNow <ISO date>` uses ``fixed(_:)``:
/// time stands still at that instant, so every date on screen is the same on every run. Unit tests
/// pass a clock of their own to `AppServices(container:settings:clock:)`.
struct AppClock: Sendable {
    private let source: @Sendable () -> Date

    /// A clock that asks `source` for the time on every call.
    init(_ source: @escaping @Sendable () -> Date) {
        self.source = source
    }

    /// The system clock.
    static let system = AppClock { Date() }

    /// A clock that always shows `date`.
    static func fixed(_ date: Date) -> AppClock {
        AppClock { date }
    }

    /// The current time of this clock.
    func now() -> Date {
        source()
    }
}
