import LiftCore
import LiftData
import SwiftUI

/// The bar above the tab bar while the open workout is minimised (docs/DESIGN.md section 3): the plate
/// colour and name of the workout, the time since it started, the sets done, and the rest countdown
/// while a rest runs. Tapping it returns to the workout.
///
/// The times are computed from the start of the workout and the end of the rest once a second; nothing
/// counts. The identifier `workout.miniBar` stays on the button.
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
                        .lineLimit(1)
                    Spacer(minLength: Theme.Spacing.xs)
                    TimelineView(.periodic(from: workout.startedAt, by: 1)) { _ in
                        figures(workout, now: services.now())
                    }
                    .layoutPriority(1)
                } else {
                    Text("Workout", comment: "Title of the open workout when its name is not available")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: Theme.Spacing.xs)
                    Image(systemName: Theme.Symbol.inProgress)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: spokenFigures))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Returns to the workout", comment: "VoiceOver hint of the mini bar of the open workout"))
        .accessibilityIdentifier("workout.miniBar")
        // Reads the workout when the bar appears and again whenever the open workout changed.
        .task(id: services.changes.openWorkout) {
            workout = try? services.workouts.workout(id: workoutID)
        }
    }

    /// The rest timer of this workout while it is on: counting down or over, not skipped.
    private var rest: RestTimerState? {
        guard let state = services.restTimer.state, !state.wasSkipped, state.workoutID == workoutID else {
            return nil
        }
        return state
    }

    /// "12:34 · ✓ 3/12", and "⏱ 1:30" while a rest runs.
    private func figures(_ workout: WorkoutRecord, now: Date) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            if let rest {
                HStack(spacing: Theme.Spacing.xxs) {
                    Image(systemName: rest.isFinished(at: now) ? "bell.fill" : "timer")
                    Text(verbatim: DurationText.clock(TimeInterval(rest.secondsRemaining(at: now))))
                }
                .fontWeight(.semibold)
            } else {
                Text(verbatim: DurationText.clock(workout.elapsed(at: now)))
            }
            HStack(spacing: Theme.Spacing.xxs) {
                Image(systemName: "checkmark.circle")
                Text(verbatim: LTR.isolate("\(workout.doneSetCount)/\(workout.doneSetCount + workout.notDoneSetCount)"))
            }
            .foregroundStyle(.secondary)
        }
        .font(.subheadline.monospacedDigit())
        .lineLimit(1)
        .fixedSize()
    }

    private var label: Text {
        if let workout {
            // The name of a workout is data: read as typed.
            return Text(verbatim: workout.name)
        }
        return Text("Workout", comment: "Title of the open workout when its name is not available")
    }

    /// What VoiceOver reads after the name: "Duration 12 minutes, 3 of 12 sets done, Rest 1 minute".
    private var spokenFigures: String {
        guard let workout else { return "" }
        let now = services.now()
        var parts = [
            "\(String(localized: "Duration", comment: "Caption of the length of a workout")) \(DurationText.spoken(workout.elapsed(at: now)))",
            String(
                localized: "\(workout.doneSetCount) of \(workout.doneSetCount + workout.notDoneSetCount) sets done",
                comment: "VoiceOver: progress of an exercise in the workout, for example 2 of 3 sets done"
            ),
        ]
        if let rest {
            if rest.isFinished(at: now) {
                parts.append(String(localized: "Rest over", comment: "Rest timer bar: the rest time has passed"))
            } else {
                let name = String(localized: "Rest", comment: "VoiceOver label of the time left on the rest timer")
                parts.append("\(name) \(DurationText.spokenCountdown(TimeInterval(rest.secondsRemaining(at: now))))")
            }
        }
        return parts.joined(separator: ", ")
    }
}
