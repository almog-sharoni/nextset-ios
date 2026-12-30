import LiftCore
import LiftData
import SwiftUI

/// Everything about one exercise (docs/DESIGN.md 4.4): what it is and how its last sessions went.
///
/// The view is pushed on a `NavigationStack` by whoever shows an exercise (Progress, the library, the
/// open workout, History):
///
/// ```swift
/// .navigationDestination(for: ExerciseRoute.self) { route in
///     ExerciseDetailView(exerciseID: route.exerciseID)
/// }
/// ```
///
/// Identifiers for UI tests: `screen.exerciseDetail` (the list), `exerciseDetail.empty` (no history),
/// one element per session `exerciseDetail.session.<workout UUID>`.
///
/// **Seam.** A small working screen: the name, the properties and the most recent sessions. The
/// Progress feature replaces the inside (charts, records, estimated 1RM) and keeps the type name,
/// `init(exerciseID:)` and the identifier `screen.exerciseDetail`.
struct ExerciseDetailView: View {
    /// How many sessions the list shows, newest first.
    static let sessionLimit = 10

    /// The exercise (`ExerciseRecord.id`).
    let exerciseID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var snapshot: Snapshot?
    @State private var failure: (any Error)?

    /// Creates the screen of one exercise.
    init(exerciseID: UUID) {
        self.exerciseID = exerciseID
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let snapshot {
                if let exercise = snapshot.exercise {
                    list(exercise, sessions: snapshot.sessions)
                } else {
                    EmptyState(
                        systemImage: "questionmark.circle",
                        title: "Exercise not found",
                        message: "It may have been deleted."
                    )
                    .accessibilityIdentifier("exerciseDetail.missing")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(Text(verbatim: snapshot?.exercise?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        // Reads when the screen appears and again when the history or the library changed.
        .task(id: Trigger(history: services.changes.history, library: services.changes.exercises)) {
            load()
        }
    }

    private func list(_ exercise: ExerciseRecord, sessions: [ExerciseSession]) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    // An exercise name is data: shown as typed, in any language.
                    Text(verbatim: exercise.name)
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("exerciseDetail.name")
                    Text(verbatim: Self.caption(of: exercise))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                LabeledContent {
                    Text(verbatim: RepsText.target(low: exercise.repMin, high: exercise.repMax))
                } label: {
                    Text("Rep range", comment: "Exercise detail: the target rep range of the exercise")
                }
                LabeledContent {
                    Text(verbatim: DurationText.clock(TimeInterval(exercise.restSeconds)))
                        .accessibilityLabel(Text(verbatim: DurationText.spoken(TimeInterval(exercise.restSeconds))))
                } label: {
                    Text("Rest", comment: "Exercise detail: the rest time between sets")
                }
            }

            Section {
                if sessions.isEmpty {
                    Text("No sessions yet. They appear here after you finish a workout with this exercise.", comment: "Exercise detail: the exercise has no history")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("exerciseDetail.empty")
                } else {
                    ForEach(sessions) { session in
                        sessionRow(session)
                    }
                }
            } header: {
                Text("Last sessions", comment: "Exercise detail: heading of the most recent sessions of the exercise")
            }
        }
        .accessibilityIdentifier("screen.exerciseDetail")
    }

    private func sessionRow(_ session: ExerciseSession) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            AdaptiveStack {
                Text(verbatim: DateText.relativeDay(session.date, now: services.now(), includesWeekday: true))
                    .font(.subheadline.weight(.semibold))
                PlateBadge(session.workoutName, colorHex: session.colorHex)
            }
            ForEach(session.sets) { set in
                HStack(spacing: Theme.Spacing.s) {
                    SetTypeBadge(type: set.type, number: Self.workingNumber(of: set, in: session.sets))
                    Text(verbatim: SetPresenter.summary(of: set, unit: settings.weightUnit))
                        .font(.numberBody)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: SetPresenter.spoken(
                    of: set,
                    number: Self.workingNumber(of: set, in: session.sets),
                    includesDoneState: false,
                    unit: settings.weightUnit
                )))
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exerciseDetail.session.\(session.workoutID.uuidString)")
    }

    // MARK: Data

    /// What the screen shows.
    struct Snapshot {
        /// The exercise; `nil` when the store does not have it.
        var exercise: ExerciseRecord?
        /// Its most recent sessions, newest first.
        var sessions: [ExerciseSession]
    }

    /// Reads the exercise and its most recent sessions (newest first, at most `limit`).
    static func snapshot(
        of exerciseID: UUID,
        exercises: ExerciseStore,
        workouts: WorkoutStore,
        limit: Int = sessionLimit
    ) throws(StoreError) -> Snapshot {
        guard let exercise = try exercises.exercise(id: exerciseID) else {
            return Snapshot(exercise: nil, sessions: [])
        }
        let history = try workouts.history()
        let sessions = History.sessions(of: exerciseID, in: history)
        return Snapshot(exercise: exercise, sessions: Array(sessions.suffix(limit).reversed()))
    }

    /// "Chest · Machine · per hand": muscle group, equipment and, when the weight is not the total,
    /// how it is counted.
    static func caption(of exercise: ExerciseRecord, language: DisplayLanguage = .app) -> String {
        var parts = [exercise.muscleGroup.displayName(in: language), exercise.equipment.displayName(in: language)]
        if let loadCaption = exercise.loadType.shortCaption(in: language) {
            parts.append(loadCaption)
        }
        return parts.joined(separator: " · ")
    }

    /// The number a working set shows in its badge: its position among the working sets of the
    /// session, from 1. `nil` for the other set types.
    static func workingNumber(of set: SetRecord, in sets: [SetRecord]) -> Int? {
        guard set.type == .working else { return nil }
        return sets.filter { $0.type == .working }.firstIndex { $0.id == set.id }.map { $0 + 1 }
    }

    private func load() {
        do {
            snapshot = try Self.snapshot(of: exerciseID, exercises: services.exercises, workouts: services.workouts)
            failure = nil
        } catch {
            failure = error
        }
    }

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var history: Int
        var library: Int
    }
}

#Preview("Exercise detail") {
    NavigationStack {
        ExerciseDetailView(exerciseID: UUID())
    }
    .shellPreviewEnvironment()
}
