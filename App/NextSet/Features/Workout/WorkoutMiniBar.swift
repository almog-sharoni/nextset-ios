import LiftCore
import LiftData
import SwiftUI

/// The bar above the tabs while the open workout is put aside, on Plan and Progress (docs/DESIGN.md section 3): picture,
/// name, sets done and the rest time while a rest runs. A tap returns to the workout.
///
/// The times are computed from the end of the rest once a second; nothing counts. The identifier
/// `workout.miniBar` stays on the button.
struct WorkoutMiniBar: View {
    /// The id of the open workout (`WorkoutRecord.id`).
    let workoutID: UUID
    /// Called when the bar is tapped: bring the workout back in front.
    let onRestore: () -> Void

    @Environment(AppServices.self) private var services
    /// The workout as stored; `nil` until it was read, or when the store does not have it.
    @State private var workout: WorkoutRecord?
    @State private var visual: ExerciseVisual?

    init(workoutID: UUID, onRestore: @escaping () -> Void) {
        self.workoutID = workoutID
        self.onRestore = onRestore
    }

    var body: some View {
        Button(action: onRestore) {
            HStack(spacing: Theme.Spacing.s) {
                if let visual {
                    PersonCircle(visual, size: 42)
                }
                VStack(alignment: .leading, spacing: 0) {
                    label
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    if let workout {
                        Text(
                            "\(workout.countedDoneSetCount) of \(workout.countedSetCount) sets",
                            comment: "Bar of the open workout: sets done of all sets, for example 4 of 17 sets"
                        )
                        .font(.system(size: 13, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.sub)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let rest {
                    TimelineView(.periodic(from: rest.startDate, by: 1)) { _ in
                        restTime(rest, now: services.now())
                    }
                }
            }
            .padding(.leading, visual == nil ? 18 : 7)
            .padding(.trailing, 18)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .workoutColors(WorkoutColors(hex: workout?.colorHex ?? ""))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: spokenFigures))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Returns to the workout", comment: "VoiceOver hint of the mini bar of the open workout"))
        .accessibilityIdentifier("workout.miniBar")
        // Reads the workout when the bar appears and again whenever the open workout changed.
        .task(id: services.changes.openWorkout) {
            let logged = try? services.workouts.logged(workoutID)
            let stored = logged?.workout
            // The exercise that is next, as on the workout screen and the Lock Screen.
            let next = logged?.upcomingSet?.workoutExerciseID
            let current = stored?.exercises.first { $0.id == next } ?? stored?.orderedExercises.last
            visual = current.flatMap { try? services.exercises.exercise(id: $0.exerciseID) }.map { ExerciseVisual($0) }
            workout = stored
        }
    }

    /// The rest timer of this workout while it is on: counting down or over, not skipped.
    private var rest: RestTimerState? {
        guard let state = services.restTimer.state, !state.wasSkipped, state.workoutID == workoutID else {
            return nil
        }
        return state
    }

    @ViewBuilder
    private func restTime(_ rest: RestTimerState, now: Date) -> some View {
        if rest.isFinished(at: now) {
            Text("Rest over", comment: "Rest timer bar: the rest time has passed")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.ink)
        } else {
            Text(verbatim: DurationText.clock(TimeInterval(rest.secondsRemaining(at: now))))
                .font(.system(size: 22, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.ink)
        }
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
        let duration = String(localized: "Duration", bundle: .appLanguage, comment: "Caption of the length of a workout")
        var parts = [
            "\(duration) \(DurationText.spoken(workout.elapsed(at: now)))",
            String(
                localized: "\(workout.countedDoneSetCount) of \(workout.countedSetCount) sets done", bundle: .appLanguage,
                comment: "VoiceOver: progress of an exercise in the workout, for example 2 of 3 sets done"
            ),
        ]
        if let rest {
            if rest.isFinished(at: now) {
                parts.append(String(localized: "Rest over", bundle: .appLanguage, comment: "Rest timer bar: the rest time has passed"))
            } else {
                let name = String(localized: "Rest", bundle: .appLanguage, comment: "VoiceOver label of the time left on the rest timer")
                parts.append("\(name) \(DurationText.spokenCountdown(TimeInterval(rest.secondsRemaining(at: now))))")
            }
        }
        return parts.joined(separator: ", ")
    }
}
