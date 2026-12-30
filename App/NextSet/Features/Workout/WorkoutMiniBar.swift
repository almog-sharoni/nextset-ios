import LiftData
import SwiftData
import SwiftUI

/// The bar above the tab bar while the open workout is minimised (docs/DESIGN.md section 3). Tapping it
/// returns to the workout.
///
/// Placeholder: it shows the plate colour and the name of the workout. The workout feature adds the
/// elapsed time, the sets done and the rest countdown. The identifier `workout.miniBar` stays on the
/// button.
struct WorkoutMiniBar: View {
    /// The id of the open workout (`Workout.uuid`).
    let workoutID: UUID
    /// Called when the bar is tapped: bring the workout back in front.
    let onRestore: () -> Void

    @Query private var workouts: [Workout]

    /// Creates the mini bar of one workout.
    init(workoutID: UUID, onRestore: @escaping () -> Void) {
        self.workoutID = workoutID
        self.onRestore = onRestore
        _workouts = Query(filter: Workout.predicate(uuid: workoutID))
    }

    var body: some View {
        Button(action: onRestore) {
            HStack(spacing: Theme.Spacing.xs) {
                if let workout = workouts.first {
                    PlateBadge(workout.name, colorHex: workout.colorHex)
                } else {
                    Text("Workout", comment: "Title of the open workout when its name is not available")
                        .font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: Theme.Spacing.xs)
                Image(systemName: Theme.Symbol.inProgress)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Returns to the workout", comment: "VoiceOver hint of the mini bar of the open workout"))
        .accessibilityIdentifier("workout.miniBar")
    }
}
