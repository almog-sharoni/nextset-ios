import LiftCore
import LiftData
import SwiftUI

/// The screen of one workout (docs/DESIGN.md 4.2). It has two modes, chosen by the status of the
/// workout it is given:
///
/// - **An open workout: logging.** The shell shows the view as a full-screen cover over the tabs
///   (`RootTabView`). It has the minimise control (`ActiveWorkoutCoordinator.minimise()`), the rest
///   timer (`RestTimerBar`, started after `markSetDone` through `services.restTimer`) and **Finish**.
///   After finishing or discarding, and when the workout turns out to be gone, it calls
///   `ActiveWorkoutCoordinator.close()` and `services.restTimer.clear()`.
/// - **A finished workout: edit mode.** History presents the same view for **Edit**, in a cover of its
///   own: `.fullScreenCover(item: $edited) { WorkoutRootView(workoutID: $0.id).undoToastHost() }`.
///   There is no rest timer, no minimise control and no Finish: the one way out is **Done**, which
///   calls the environment's `dismiss()`. Every change is saved at once, as while logging; the rest
///   decision of `markSetDone` is ignored. The coordinator is not touched.
///
/// In both modes the view reads its workout by `workoutID` through `services.workouts` and reads it
/// again when `services.changes.openWorkout`, `.history` or `.exercises` moves, so the screen is built
/// from the store alone: after a force quit the shell reopens it and every value is there. The
/// identifier `screen.workout` stays on one element (the title in the navigation bar). Identifiers of
/// the two ways out: `workout.minimise` (open) and `workout.done` (finished).
///
/// The state and every action live in ``WorkoutScreenModel``; the pure rules in ``WorkoutLogic``.
struct WorkoutRootView: View {
    /// The id of the workout (`WorkoutRecord.id`), open or finished.
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    /// The model of the screen; created when the view appears.
    @State private var model: WorkoutScreenModel?

    /// Creates the screen of one workout.
    init(workoutID: UUID) {
        self.workoutID = workoutID
    }

    var body: some View {
        Group {
            if let model, model.workoutID == workoutID {
                WorkoutScreen(model: model)
            } else {
                Theme.background.ignoresSafeArea()
            }
        }
        // Reads the workout when the screen appears and again whenever the store changed: an undo,
        // a restore, a change made on another screen.
        .task(id: trigger) {
            let current: WorkoutScreenModel
            if let model, model.workoutID == workoutID {
                current = model
            } else {
                current = WorkoutScreenModel(workoutID: workoutID, services: services)
                model = current
            }
            current.load()
        }
    }

    private var trigger: Trigger {
        Trigger(
            workoutID: workoutID,
            openWorkout: services.changes.openWorkout,
            history: services.changes.history,
            exercises: services.changes.exercises
        )
    }

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var workoutID: UUID
        var openWorkout: Int
        var history: Int
        var exercises: Int
    }
}
