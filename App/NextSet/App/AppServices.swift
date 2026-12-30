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
/// - Previews and unit tests get the same object from `shellPreviewEnvironment()` and
///   `AppServices(container:settings:)`.
@MainActor
@Observable
final class AppServices {
    /// How long an Undo toast stays when the user does nothing: 6 seconds (SPEC asks for at least 5).
    static let undoDuration: TimeInterval = 6
    /// How long an Undo toast stays while VoiceOver runs: long enough to hear it and reach the button.
    static let voiceOverUndoDuration: TimeInterval = 20

    /// The SwiftData container of the app (or a temporary one under tests and previews).
    let container: ModelContainer
    /// The settings. Views take them from the environment (`@Environment(SharedSettings.self)`); under
    /// tests they are a separate instance on its own `UserDefaults` suite, never `SharedSettings.shared`.
    let settings: SharedSettings
    /// The one undo service of the app. Pass it as `undo:` to every delete of a store.
    let undo: UndoService

    /// Creates the services of one container.
    /// - Parameters:
    ///   - container: The store.
    ///   - settings: The settings that belong to it.
    init(container: ModelContainer, settings: SharedSettings) {
        self.container = container
        self.settings = settings
        let undo = UndoService()
        undo.duration = Self.undoDuration
        self.undo = undo
    }

    /// The main context of the container. For the stores; a screen does not need it.
    var context: ModelContext { container.mainContext }

    /// The change counters of the container: `openWorkout`, `history`, `cardio`, `plans`, `exercises`,
    /// `body`. Observe the one that stands for what a screen shows.
    var changes: StoreChanges { StoreChanges.shared(for: container) }

    /// Workouts: start, log, finish, discard, delete, history, previews for Today.
    var workouts: WorkoutStore { WorkoutStore(context: context) }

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
