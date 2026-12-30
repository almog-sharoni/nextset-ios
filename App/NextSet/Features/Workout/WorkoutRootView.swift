import LiftData
import SwiftData
import SwiftUI

/// The screen of the open workout, shown by the shell as a full-screen cover over the tabs
/// (docs/DESIGN.md 4.2).
///
/// Placeholder: the workout feature replaces the body. What the shell relies on:
/// - the view reads its workout by `workoutID` (`Workout.uuid`);
/// - a minimise control calls `ActiveWorkoutCoordinator.minimise()`;
/// - after finishing or discarding, the feature calls `ActiveWorkoutCoordinator.close()`;
/// - the identifier `screen.workout` stays on one element.
struct WorkoutRootView: View {
    /// The id of the open workout (`Workout.uuid`).
    let workoutID: UUID

    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Query private var workouts: [Workout]

    /// Creates the screen of one workout.
    init(workoutID: UUID) {
        self.workoutID = workoutID
        _workouts = Query(filter: Workout.predicate(uuid: workoutID))
    }

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                if let workout = workouts.first {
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
    }
}
