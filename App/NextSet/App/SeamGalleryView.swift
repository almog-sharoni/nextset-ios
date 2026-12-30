import LiftCore
import LiftData
import SwiftUI
import UserNotifications

/// The shared screens and services that several features use, on one screen: the rest timer and its
/// bar, the exercise picker, the exercise detail, the workout detail and the log-weight sheet.
///
/// Not part of the product: like the design-system gallery it is reachable only when the app is
/// launched by the UI tests with `-uiTestingGallery` (a row in the settings). `SeamsUITests` drives it,
/// so each seam is exercised and photographed before the feature that owns it puts it on a real screen.
/// The texts are English only on purpose.
struct SeamGalleryView: View {
    @Environment(AppServices.self) private var services
    @State private var isPickingExercise = false
    @State private var isLoggingWeight = false
    /// How many body measurements the store holds: what the delete demo leaves behind.
    @State private var measurementCount = 0
    @State private var pickedName: String?
    @State private var savedWeight: String?
    @State private var exerciseID: UUID?
    @State private var workoutID: UUID?
    @State private var finishedWorkout: WorkoutRecord?
    @State private var excluded: Set<UUID> = []
    @State private var restNotification = "–"

    /// The "rest over" notification as `UNUserNotificationCenter` has it.
    private nonisolated static func restNotificationStatus() async -> String {
        let center = UNUserNotificationCenter.current()
        let identifier = RestTimerNotificationCenter.identifier
        let pending = await center.pendingNotificationRequests().filter { $0.identifier == identifier }
        let delivered = await center.deliveredNotifications().filter { $0.request.identifier == identifier }
        let trigger = pending.first?.trigger as? UNTimeIntervalNotificationTrigger
        let fireIn = trigger.map { String(Int($0.timeInterval.rounded())) } ?? "–"
        return "pending \(pending.count), after \(fireIn) s, delivered \(delivered.count)"
    }

    var body: some View {
        List {
            Section {
                Button {
                    services.restTimer.start(.start(seconds: 90), exerciseName: exerciseName)
                } label: {
                    Text(verbatim: "Start a 90 s rest")
                }
                .accessibilityIdentifier("seams.restTimer.start")
                Button {
                    // A rest that ended a minute ago: the bar says that the rest is over.
                    services.restTimer.start(RestTimerState.start(
                        duration: 30,
                        now: services.now().addingTimeInterval(-90),
                        exerciseName: exerciseName
                    ))
                } label: {
                    Text(verbatim: "Show a rest that is over")
                }
                .accessibilityIdentifier("seams.restTimer.over")
                Button {
                    services.restTimer.clear()
                } label: {
                    Text(verbatim: "Clear the timer")
                }
                .accessibilityIdentifier("seams.restTimer.clear")
                Button {
                    // Short enough for a UI test to wait for its end.
                    services.restTimer.start(.start(seconds: 4), exerciseName: exerciseName)
                } label: {
                    Text(verbatim: "Start a 4 s rest")
                }
                .accessibilityIdentifier("seams.restTimer.short")
                Button {
                    // A rest of the open workout: it must go when that workout is finished or discarded.
                    services.restTimer.start(
                        seconds: 90,
                        exerciseName: exerciseName,
                        workoutID: (try? services.workouts.openWorkout())?.id
                    )
                } label: {
                    Text(verbatim: "Start a 90 s rest for the open workout")
                }
                .accessibilityIdentifier("seams.restTimer.startForWorkout")
                Button {
                    if let open = try? services.workouts.openWorkout() {
                        try? services.workouts.discard(open.id, now: services.now())
                    }
                } label: {
                    Text(verbatim: "Discard the open workout")
                }
                .accessibilityIdentifier("seams.workout.discard")
                // Only when the timer talks to the real system: what the system holds for it.
                if ProcessInfo.processInfo.arguments.contains("-uiTestingTimerAlerts") {
                    Button {
                        Task { restNotification = await Self.restNotificationStatus() }
                    } label: {
                        Text(verbatim: "Rest notification: \(restNotification)")
                    }
                    .accessibilityIdentifier("seams.restTimer.notification")
                }
            } header: {
                Text(verbatim: "Rest timer")
            }

            Section {
                Button {
                    isPickingExercise = true
                } label: {
                    Text(verbatim: "Pick an exercise")
                }
                .accessibilityIdentifier("seams.picker.open")
                Text(verbatim: "Picked: " + (pickedName ?? Formatting.blank))
                    .accessibilityIdentifier("seams.picker.result")
            } header: {
                Text(verbatim: "Exercise picker")
            }

            Section {
                // The real delete-and-undo path: a body weight is logged and deleted at once through `BodyStore` with the
                // app's `UndoService`. Undo puts it back, so the count goes up by one.
                Button {
                    if let weighIn = try? services.body.logWeight(80) {
                        try? services.body.delete(weighIn.id, undo: services.undo)
                    }
                } label: {
                    Text(verbatim: "Delete a weigh-in")
                }
                .accessibilityIdentifier("seams.deleteWeighIn")
                Text(verbatim: "measurements=\(measurementCount)")
                    .accessibilityIdentifier("seams.measurementCount")
            } header: {
                Text(verbatim: "Undo")
            }
            .task(id: services.changes.body) {
                measurementCount = (try? services.body.measurements().count) ?? 0
            }

            Section {
                if let exerciseID {
                    NavigationLink {
                        ExerciseDetailView(exerciseID: exerciseID)
                    } label: {
                        Text(verbatim: "Exercise detail")
                    }
                    .accessibilityIdentifier("seams.exerciseDetail")
                }
                if let workoutID {
                    NavigationLink {
                        WorkoutDetailView(workoutID: workoutID)
                    } label: {
                        Text(verbatim: "Workout detail")
                    }
                    .accessibilityIdentifier("seams.workoutDetail")
                    Button {
                        finishedWorkout = try? services.workouts.workout(id: workoutID)
                    } label: {
                        Text(verbatim: "Edit the finished workout")
                    }
                    .accessibilityIdentifier("seams.workoutEdit")
                }
            } header: {
                Text(verbatim: "Detail screens")
            }

            Section {
                Button {
                    isLoggingWeight = true
                } label: {
                    Text(verbatim: "Log weight")
                }
                .accessibilityIdentifier("seams.logWeight.open")
                Text(verbatim: "Saved: " + (savedWeight ?? Formatting.blank))
                    .accessibilityIdentifier("seams.logWeight.result")
            } header: {
                Text(verbatim: "Log weight")
            }
        }
        .accessibilityIdentifier("screen.seams")
        .navigationTitle(Text(verbatim: "Seams"))
        .safeAreaInset(edge: .bottom) {
            RestTimerBar()
        }
        .sheet(isPresented: $isPickingExercise) {
            ExercisePickerSheet(title: "Exercise library", excluding: excluded) { exercise in
                pickedName = exercise.name
            }
        }
        .sheet(isPresented: $isLoggingWeight) {
            LogWeightSheet { measurement in
                savedWeight = WeightDisplay.text(measurement.value, unit: services.settings.weightUnit, purpose: .body)
            }
        }
        .fullScreenCover(item: $finishedWorkout) { workout in
            WorkoutRootView(workoutID: workout.id)
                .undoToastHost()
        }
        .task(id: services.changes.history) {
            load()
        }
    }

    private var exerciseName: String {
        guard let exerciseID, let exercise = try? services.exercises.exercise(id: exerciseID) else { return "" }
        return exercise.name
    }

    /// Picks what the detail screens show: the last finished workout and its first exercise; without
    /// history, the first exercise of the library. The second exercise of the library is left out of
    /// the picker, to show `excluding:`.
    private func load() {
        let library = (try? services.exercises.exercises()) ?? []
        let history = (try? services.workouts.history()) ?? []
        workoutID = history.last?.id
        exerciseID = history.last?.orderedExercises.first?.exerciseID ?? library.first?.id
        excluded = library.count > 1 ? [library[1].id] : []
    }
}
