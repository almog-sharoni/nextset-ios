import LiftCore
import LiftData
import SwiftUI

/// Everything about one exercise (docs/DESIGN.md 4.4): what it is, a chart of its sessions, its records
/// and its full set history.
///
/// The view is pushed on a `NavigationStack` by whoever shows an exercise (Progress, the library, the
/// open workout, History):
///
/// ```swift
/// NavigationLink {
///     ExerciseDetailView(exerciseID: exercise.id)
/// } label: { … }
/// ```
///
/// Identifiers for UI tests: `screen.exerciseDetail` (the scrolling content), `exerciseDetail.name`,
/// `exerciseDetail.empty` (no history), `exerciseDetail.missing` (no such exercise), one element per
/// session `exerciseDetail.session.<workout UUID>`; the chart and the records list theirs in
/// `ExerciseChartCard` and `ExerciseRecordsCard`.
struct ExerciseDetailView: View {
    /// How many sessions `snapshot(of:exercises:workouts:limit:)` returns by default, newest first.
    static let sessionLimit = 10

    /// The exercise (`ExerciseRecord.id`).
    let exerciseID: UUID

    @Environment(AppServices.self) private var services
    @State private var loaded: Loaded?
    @State private var failure: (any Error)?

    /// Creates the screen of one exercise.
    init(exerciseID: UUID) {
        self.exerciseID = exerciseID
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let loaded {
                if let progress = loaded.progress {
                    ExerciseProgressContent(progress: progress, now: services.now())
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
        // The name is the heading of the content, where a long one wraps; the bar does not repeat it.
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        // Reads when the screen appears and again when the history or the library changed.
        .task(id: Trigger(history: services.changes.history, library: services.changes.exercises)) {
            load()
        }
    }

    // MARK: Data

    /// What the screen shows once it has read the store.
    private struct Loaded {
        /// The exercise with its history; `nil` when the store does not have the exercise.
        var progress: ExerciseProgress?
    }

    /// The exercise and its most recent sessions.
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

    /// Reads the exercise with everything the screen shows: series, sessions and records of its whole
    /// history. `nil` when the store does not have the exercise.
    static func progress(
        of exerciseID: UUID,
        exercises: ExerciseStore,
        workouts: WorkoutStore
    ) throws(StoreError) -> ExerciseProgress? {
        guard let exercise = try exercises.exercise(id: exerciseID) else { return nil }
        return ExerciseProgress(exercise: exercise, history: try workouts.history())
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
            let progress = try Self.progress(of: exerciseID, exercises: services.exercises, workouts: services.workouts)
            loaded = Loaded(progress: progress)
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

/// The content of the exercise screen for an exercise that was read: a pure function of the history,
/// the time and the weight unit. `ExerciseDetailView` shows it for an exercise of the store; the chart
/// samples of the test builds show it for made-up histories.
struct ExerciseProgressContent: View {
    let progress: ExerciseProgress
    /// The current time (`services.now()`).
    let now: Date
    /// Whether a session of the set history opens its workout. `false` for sample data, which is not
    /// in the store.
    let opensWorkouts: Bool

    @Environment(SharedSettings.self) private var settings
    @State private var metric: ProgressMetric = .topWeight
    @State private var range: ProgressRange
    @State private var selectedID: UUID?

    init(progress: ExerciseProgress, now: Date, opensWorkouts: Bool = true) {
        self.progress = progress
        self.now = now
        self.opensWorkouts = opensWorkouts
        _range = State(initialValue: ProgressRange.initial(for: progress.series, now: now, calendar: .current))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.m) {
                info
                if progress.sessions.isEmpty {
                    Card {
                        Text("No sessions yet. They appear here after you finish a workout with this exercise.", comment: "Exercise detail: the exercise has no history")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("exerciseDetail.empty")
                    }
                } else {
                    ExerciseChartCard(
                        progress: progress,
                        now: now,
                        unit: settings.weightUnit,
                        metric: $metric,
                        range: $range,
                        selectedID: $selectedID
                    )
                    ExerciseRecordsCard(progress: progress, now: now, unit: settings.weightUnit)
                    SectionHeader("Set history")
                        .padding(.top, Theme.Spacing.xs)
                        .accessibilityIdentifier("exerciseDetail.history")
                    ForEach(progress.sessions) { session in
                        sessionCard(session)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.top, Theme.Spacing.xs)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        .accessibilityIdentifier("screen.exerciseDetail")
        .onChange(of: range) {
            // The selected session may be outside the new range.
            selectedID = nil
        }
    }

    // MARK: Info

    /// What the exercise is: name, muscle group, equipment, how its weight counts, rep range, weight
    /// step and rest.
    private var info: some View {
        let exercise = progress.exercise
        let rest = TimeInterval(exercise.restSeconds)
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: exercise.name)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("exerciseDetail.name")
                Text(verbatim: ExerciseDetailView.caption(of: exercise))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("exerciseDetail.caption")
            }
            AdaptiveStack {
                StatTile(value: Formatting.repRange(exercise.repMin, exercise.repMax), caption: "Rep range")
                    .accessibilityValue(Text(verbatim: RepsText.spokenTarget(low: exercise.repMin, high: exercise.repMax)))
                    .accessibilityIdentifier("exerciseDetail.repRange")
                StatTile(value: PlanText.step(exercise.stepKg, unit: settings.weightUnit), caption: "Weight step")
                    .accessibilityValue(Text(verbatim: WeightDisplay.spoken(WeightSteps.stepKg(exercise.stepKg, unit: settings.weightUnit), unit: settings.weightUnit)))
                    .accessibilityIdentifier("exerciseDetail.step")
                StatTile(value: DurationText.clock(rest), caption: "Rest")
                    .accessibilityValue(Text(verbatim: DurationText.spoken(rest)))
                    .accessibilityIdentifier("exerciseDetail.rest")
            }
            if progress.loadType.lessWeightIsProgress {
                ReasonLine(.info, text: "Less assistance is better. The chart and the records count the lowest assistance as the best.")
                    .accessibilityIdentifier("exerciseDetail.assistance")
            }
        }
    }

    // MARK: Set history

    @ViewBuilder
    private func sessionCard(_ session: ExerciseSession) -> some View {
        let identifier = "exerciseDetail.session.\(session.workoutID.uuidString)"
        if opensWorkouts {
            NavigationLink {
                WorkoutDetailView(workoutID: session.workoutID)
            } label: {
                ExerciseSessionCard(session: session, now: now, unit: settings.weightUnit, showsDisclosure: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: ExerciseSessionCard.spoken(session, now: now, unit: settings.weightUnit)))
            .accessibilityHint(Text("Opens the workout", comment: "VoiceOver hint of a session in the set history of an exercise"))
            .accessibilityIdentifier(identifier)
        } else {
            ExerciseSessionCard(session: session, now: now, unit: settings.weightUnit, showsDisclosure: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: ExerciseSessionCard.spoken(session, now: now, unit: settings.weightUnit)))
                .accessibilityIdentifier(identifier)
        }
    }
}

/// One session of the set history: the day, the workout with its plate colour and every done set with
/// its type, weight × reps and RIR.
struct ExerciseSessionCard: View {
    let session: ExerciseSession
    /// The current time (`services.now()`).
    let now: Date
    let unit: WeightUnit
    /// Whether the card shows that a tap opens the workout.
    let showsDisclosure: Bool

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(verbatim: DateText.relativeDay(session.date, now: now, includesWeekday: true))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    PlateBadge(session.workoutName, colorHex: session.colorHex)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if showsDisclosure {
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            if session.isDeload {
                Label {
                    Text("Lighter week", comment: "A session of a planned lighter (deload) week")
                } icon: {
                    Image(systemName: "arrow.down.right.circle")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                ForEach(session.sets) { set in
                    let number = ExerciseDetailView.workingNumber(of: set, in: session.sets)
                    HStack(spacing: Theme.Spacing.s) {
                        SetTypeBadge(type: set.type, number: number)
                        Text(verbatim: SetPresenter.summary(of: set, unit: unit))
                            .font(.numberBody)
                            .foregroundStyle(.primary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: SetPresenter.spoken(
                        of: set,
                        number: number,
                        includesDoneState: false,
                        unit: unit
                    )))
                }
            }
            if let machine = session.machine, !machine.isEmpty {
                // What the user typed: shown as typed.
                Label {
                    Text(verbatim: machine)
                } icon: {
                    Image(systemName: "gearshape")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            if !session.notes.isEmpty {
                Text(verbatim: session.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(.rect)
    }

    /// What VoiceOver reads for the card: the day, the workout and every set.
    static func spoken(
        _ session: ExerciseSession,
        now: Date,
        unit: WeightUnit,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [
            DateText.relativeDay(session.date, now: now, calendar: calendar, includesWeekday: true, language: language),
            session.workoutName,
        ]
        if session.isDeload {
            parts.append(String(localized: "Lighter week", bundle: language.bundle))
        }
        for set in session.sets {
            parts.append(SetPresenter.spoken(
                of: set,
                number: ExerciseDetailView.workingNumber(of: set, in: session.sets),
                includesDoneState: false,
                unit: unit,
                language: language
            ))
        }
        if !session.notes.isEmpty {
            parts.append(session.notes)
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

#Preview("Exercise detail") {
    NavigationStack {
        ExerciseDetailView(exerciseID: UUID())
    }
    .shellPreviewEnvironment()
}
