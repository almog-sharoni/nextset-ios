import LiftCore
import LiftData
import SwiftUI

/// The screen of the open workout, shown by the shell as a full-screen cover over the tabs
/// (docs/DESIGN.md 4.2).
///
/// Placeholder: the workout feature replaces the body. What the shell relies on:
/// - the view reads its workout by `workoutID` through `services.workouts` and reads it again when
///   `services.changes.openWorkout` moves (the pattern below);
/// - a minimise control calls `ActiveWorkoutCoordinator.minimise()`;
/// - after finishing or discarding, and when the workout turns out to be gone or finished by someone
///   else, the feature calls `ActiveWorkoutCoordinator.close()`;
/// - the identifier `screen.workout` stays on one element.
struct WorkoutRootView: View {
    /// The id of the open workout (`WorkoutRecord.id`).
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    /// The workout as stored; `nil` until it was read, or when the store does not have it.
    @State private var workout: WorkoutRecord?

    /// Creates the screen of one workout.
    init(workoutID: UUID) {
        self.workoutID = workoutID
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
                Text("This screen is not built yet.", comment: "Shown on a screen whose feature is still missing")
                    .accessibilityIdentifier("screen.workout")
            }
            .toolbar {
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
        // Reads the workout when the screen appears and again whenever the open workout changed.
        .task(id: services.changes.openWorkout) {
            workout = try? services.workouts.workout(id: workoutID)
        }
    }
}
