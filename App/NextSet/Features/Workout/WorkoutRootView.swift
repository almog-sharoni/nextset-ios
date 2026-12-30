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
/// again when `services.changes.openWorkout` or `services.changes.history` moves (the pattern below),
/// and the identifier `screen.workout` stays on one element. Identifiers of the two ways out:
/// `workout.minimise` (open) and `workout.done` (finished).
///
/// **Seam.** A stand-in that follows the contract above: the workout feature replaces the body and
/// keeps the type name, `init(workoutID:)` and the identifiers.
struct WorkoutRootView: View {
    /// The id of the workout (`WorkoutRecord.id`), open or finished.
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    /// The workout as stored; `nil` until it was read, or when the store does not have it.
    @State private var workout: WorkoutRecord?

    /// Creates the screen of one workout.
    init(workoutID: UUID) {
        self.workoutID = workoutID
    }

    /// `true` for a finished workout: edit mode.
    private var isEditingFinished: Bool {
        workout?.isDone ?? false
    }

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                if let workout {
                    PlateBadge(workout.name, colorHex: workout.colorHex, style: .filled)
                } else {
                    Label {
                        Text("Workout", comment: "Title of the open workout when its name is not available")
                    } icon: {
                        Image(systemName: Theme.Symbol.inProgress)
                    }
                }
            } description: {
                Group {
                    if let workout {
                        Text(verbatim: DateText.fullDay(workout.startedAt))
                    } else {
                        Text("Nothing here yet", comment: "Shown on a screen that has nothing to show")
                    }
                }
                .accessibilityIdentifier("screen.workout")
            }
            .safeAreaInset(edge: .bottom) {
                // The rest timer belongs to logging; a finished workout that is edited has none.
                if !isEditingFinished {
                    RestTimerBar()
                }
            }
            .toolbar {
                if isEditingFinished {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Done", comment: "Button: close a sheet or dismiss a message")
                        }
                        .accessibilityIdentifier("workout.done")
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            coordinator.minimise()
                        } label: {
                            Label {
                                Text("Minimise workout", comment: "Button: hide the open workout and show the tabs")
                            } icon: {
                                Image(systemName: "chevron.down")
                            }
                        }
                        .accessibilityIdentifier("workout.minimise")
                    }
                }
            }
        }
        // Reads the workout when the screen appears and again whenever a workout changed.
        .task(id: Trigger(openWorkout: services.changes.openWorkout, history: services.changes.history)) {
            workout = try? services.workouts.workout(id: workoutID)
        }
    }

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var openWorkout: Int
        var history: Int
    }
}
