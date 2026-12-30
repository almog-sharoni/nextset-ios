import LiftCore
import LiftData
import SwiftUI

/// One finished workout, read-only (docs/DESIGN.md 4.3): when it was, how long it took and every
/// exercise with its sets.
///
/// The view is pushed on a `NavigationStack` by whoever lists workouts (History, the calendar, an
/// exercise's sessions):
///
/// ```swift
/// .navigationDestination(for: WorkoutRoute.self) { route in
///     WorkoutDetailView(workoutID: route.workoutID)
/// }
/// ```
///
/// Editing is not done here: History presents `WorkoutRootView(workoutID:)` for **Edit** (a finished
/// workout opens it in edit mode).
///
/// Identifiers for UI tests: `screen.workoutDetail` (the list), `workoutDetail.missing`, one element
/// per exercise `workoutDetail.exercise.<workout exercise UUID>`.
///
/// **Seam.** A small working screen. The History feature replaces the inside (records, notes, cardio,
/// Edit, Repeat, Delete) and keeps the type name, `init(workoutID:)` and the identifier
/// `screen.workoutDetail`.
struct WorkoutDetailView: View {
    /// The workout (`WorkoutRecord.id`).
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var snapshot: Snapshot?
    @State private var failure: (any Error)?

    /// Creates the screen of one workout.
    init(workoutID: UUID) {
        self.workoutID = workoutID
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let snapshot {
                if let workout = snapshot.workout {
                    list(workout, names: snapshot.exerciseNames)
                } else {
                    EmptyState(
                        systemImage: "questionmark.circle",
                        title: "Workout not found",
                        message: "It may have been deleted."
                    )
                    .accessibilityIdentifier("workoutDetail.missing")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(Text(verbatim: snapshot?.workout?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        // Reads when the screen appears and again when a workout or the library changed.
        .task(id: Trigger(
            history: services.changes.history,
            openWorkout: services.changes.openWorkout,
            library: services.changes.exercises
        )) {
            load()
        }
    }

    private func list(_ workout: WorkoutRecord, names: [UUID: String]) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    PlateBadge(workout.name, colorHex: workout.colorHex, style: .filled)
                    Text(verbatim: DateText.fullDay(workout.startedAt))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("workoutDetail.date")
                }
                AdaptiveStack {
                    StatTile(
                        value: workout.duration.map { Formatting.duration($0) },
                        caption: "Duration",
                        systemImage: "clock"
                    )
                    StatTile(value: String(workout.doneSetCount), caption: "Sets")
                }
                .listRowInsets(EdgeInsets(
                    top: Theme.Spacing.xs, leading: Theme.Spacing.m, bottom: Theme.Spacing.xs, trailing: Theme.Spacing.m
                ))
            }

            ForEach(workout.orderedExercises) { entry in
                Section {
                    if entry.doneSets.isEmpty {
                        Text("No sets logged", comment: "Workout detail: an exercise of the workout has no done set")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(entry.doneSets) { set in
                            HStack(spacing: Theme.Spacing.s) {
                                SetTypeBadge(type: set.type, number: Self.workingNumber(of: set, in: entry.doneSets))
                                Text(verbatim: SetPresenter.summary(of: set, unit: settings.weightUnit))
                                    .font(.numberBody)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: SetPresenter.spoken(
                                of: set,
                                number: Self.workingNumber(of: set, in: entry.doneSets),
                                includesDoneState: false,
                                unit: settings.weightUnit
                            )))
                        }
                    }
                } header: {
                    // An exercise name is data: shown as typed, in any language.
                    Text(verbatim: names[entry.exerciseID] ?? Formatting.blank)
                        .textCase(nil)
                        .accessibilityIdentifier("workoutDetail.exercise.\(entry.id.uuidString)")
                }
            }
        }
        .accessibilityIdentifier("screen.workoutDetail")
    }

    // MARK: Data

    /// What the screen shows.
    struct Snapshot {
        /// The workout; `nil` when the store does not have it.
        var workout: WorkoutRecord?
        /// The names of its exercises by `ExerciseRecord.id`, archived ones included.
        var exerciseNames: [UUID: String]
    }

    /// Reads the workout and the names of its exercises.
    static func snapshot(
        of workoutID: UUID,
        workouts: WorkoutStore,
        exercises: ExerciseStore
    ) throws(StoreError) -> Snapshot {
        guard let workout = try workouts.workout(id: workoutID) else {
            return Snapshot(workout: nil, exerciseNames: [:])
        }
        let library = try exercises.exercisesByID()
        var names: [UUID: String] = [:]
        for entry in workout.exercises {
            names[entry.exerciseID] = library[entry.exerciseID]?.name
        }
        return Snapshot(workout: workout, exerciseNames: names)
    }

    /// The number a working set shows in its badge: its position among the working sets, from 1.
    /// `nil` for the other set types.
    static func workingNumber(of set: SetRecord, in sets: [SetRecord]) -> Int? {
        ExerciseDetailView.workingNumber(of: set, in: sets)
    }

    private func load() {
        do {
            snapshot = try Self.snapshot(of: workoutID, workouts: services.workouts, exercises: services.exercises)
            failure = nil
        } catch {
            failure = error
        }
    }

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var history: Int
        var openWorkout: Int
        var library: Int
    }
}

#Preview("Workout detail") {
    NavigationStack {
        WorkoutDetailView(workoutID: UUID())
    }
    .shellPreviewEnvironment()
}
