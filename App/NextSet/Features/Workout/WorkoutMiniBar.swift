import LiftCore
import LiftData
import SwiftUI

/// The bar above the tab bar while the open workout is minimised (docs/DESIGN.md section 3). Tapping it
/// returns to the workout.
///
/// Placeholder: it shows the plate colour and the name of the workout. The workout feature adds the
/// elapsed time, the sets done and the rest countdown. The identifier `workout.miniBar` stays on the
/// button.
struct WorkoutMiniBar: View {
    /// The id of the open workout (`WorkoutRecord.id`).
    let workoutID: UUID
    /// Called when the bar is tapped: bring the workout back in front.
    let onRestore: () -> Void

    @Environment(AppServices.self) private var services
    /// The workout as stored; `nil` until it was read, or when the store does not have it.
    @State private var workout: WorkoutRecord?

    /// Creates the mini bar of one workout.
    init(workoutID: UUID, onRestore: @escaping () -> Void) {
        self.workoutID = workoutID
        self.onRestore = onRestore
    }

    var body: some View {
        Button(action: onRestore) {
            HStack(spacing: Theme.Spacing.xs) {
                if let workout {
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
        // Reads the workout when the bar appears and again whenever the open workout changed.
        .task(id: services.changes.openWorkout) {
            workout = try? services.workouts.workout(id: workoutID)
        }
    }
}
