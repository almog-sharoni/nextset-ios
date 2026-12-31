import LiftCore
import LiftData
import SwiftUI

/// One exercise (docs/DESIGN.md 6.3, drawings 32 and 32b): the person, how to do it, what has changed, the chart and
/// the last results. The same screen from everywhere, always petrol.
///
/// Identifiers for UI tests: `screen.exerciseDetail`, `exerciseDetail.name`, `exerciseDetail.change`,
/// `exerciseDetail.chart`, `exerciseDetail.session.<workout UUID>`, `exerciseDetail.results`, `exerciseDetail.empty`,
/// `exerciseDetail.addToWorkout`, `exerciseDetail.pause`, `exerciseDetail.menu`, `exerciseDetail.missing`.
struct ExerciseDetailView: View {
    /// How many sessions `snapshot(of:exercises:workouts:limit:)` returns by default, newest first.
    static let sessionLimit = 10
    /// How many results stand on this screen; the rest are under "All results".
    static let shownResults = 2

    /// The exercise (`ExerciseRecord.id`).
    let exerciseID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.openURL) private var openURL
    @State private var loaded: Loaded?
    @State private var failure: (any Error)?
    @State private var isPaused = false
    @State private var showsSettings = false
    @State private var showsResults = false
    @State private var isAdding = false
    @State private var saveFailed = false

    init(exerciseID: UUID) {
        self.exerciseID = exerciseID
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let loaded {
                if let progress = loaded.progress {
                    content(progress, days: loaded.days)
                } else {
                    EmptyHint("Exercise not found", more: "It may have been deleted.")
                        .padding(Theme.Spacing.margin)
                        .frame(maxHeight: .infinity)
                        .accessibilityIdentifier("exerciseDetail.missing")
                }
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .workoutColors(.petrol)
        // The name is the heading of the content, where a long one wraps; the bar does not repeat it.
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Trigger(
            history: services.changes.history, library: services.changes.exercises, plan: services.changes.plans
        )) {
            load()
        }
    }

    private func content(_ progress: ExerciseProgress, days: [PlanDayRecord]) -> some View {
        let exercise = progress.exercise
        let visual = ExerciseVisual(exercise)
        let now = services.now()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PlateStage(visual, size: .today.fitted(to: 262), isPaused: isPaused)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottomTrailing) {
                        if visual.movement != nil {
                            RoundButton(isPaused ? "Play" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill") {
                                isPaused.toggle()
                            }
                            .accessibilityIdentifier("exerciseDetail.pause")
                        }
                    }
                    .padding(.top, Theme.Spacing.s)
                    .padding(.bottom, Theme.Spacing.m)
                Text(verbatim: exercise.name)
                    .typeStyle(.exerciseName)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("exerciseDetail.name")
                if let machine = exercise.machineSetting, !machine.isEmpty {
                    Text(verbatim: machine)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .accessibilityIdentifier("exerciseDetail.machine")
                }
                if let cue = visual.movement.flatMap({ ExerciseCue.text(for: $0.id) }) {
                    Text(cue)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .balanced()
                        .padding(.top, 6)
                }
                if let notes = exercise.formNotes, !notes.isEmpty {
                    Text(verbatim: notes)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .padding(.top, 6)
                }
                if progress.sessions.isEmpty {
                    notDone(days: days)
                } else {
                    done(progress, now: now)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.exerciseDetail")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                menu(exercise, days: days)
            }
        }
        .navigationDestination(isPresented: $showsSettings) {
            LibraryExerciseView(exerciseID: exerciseID)
        }
        .navigationDestination(isPresented: $showsResults) {
            ExerciseResultsView(exerciseID: exerciseID)
        }
        .confirmationDialog(
            Text("Add to a workout", comment: "One exercise: add it to a workout of the plan"),
            isPresented: $isAdding, titleVisibility: .visible
        ) {
            ForEach(days) { day in
                Button { add(to: day.id) } label: { Text(verbatim: day.name) }
            }
        }
        .saveFailedAlert("Not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $saveFailed) {
            isAdding = true
        }
    }

    private func menu(_ exercise: ExerciseRecord, days: [PlanDayRecord]) -> some View {
        Menu {
            Button { showsSettings = true } label: {
                Label {
                    Text("Exercise settings", comment: "Menu of one exercise")
                } icon: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
            if let url = exercise.videoURL.flatMap(URL.init(string:)), url.scheme?.hasPrefix("http") == true {
                Button { openURL(url) } label: {
                    Label {
                        Text("Watch the video", comment: "Menu of one exercise: open the link")
                    } icon: {
                        Image(systemName: "play.rectangle")
                    }
                }
            }
            if !days.isEmpty {
                Button { isAdding = true } label: {
                    Label {
                        Text("Add to a workout", comment: "One exercise: add it to a workout of the plan")
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Text("More", comment: "VoiceOver: the menu of a screen"))
        .accessibilityIdentifier("exerciseDetail.menu")
    }

    @ViewBuilder
    private func notDone(days: [PlanDayRecord]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Not done yet. Start light.", comment: "One exercise without any result")
                .typeStyle(.rowTitle)
                .foregroundStyle(Theme.ink)
            Text("After the first time you see your results here.", comment: "One exercise without any result, second line")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
        }
        .padding(.top, Theme.Spacing.xl)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exerciseDetail.empty")
        if !days.isEmpty {
            QuietButton("Add to a workout", systemImage: "plus") { isAdding = true }
                .accessibilityIdentifier("exerciseDetail.addToWorkout")
                .padding(.top, Theme.Spacing.xxl)
        }
    }

    @ViewBuilder
    private func done(_ progress: ExerciseProgress, now: Date) -> some View {
        let unit = settings.weightUnit
        let chart = progress.chart(metric: .topWeight, range: .all, unit: unit, now: now, calendar: .current)
        if let change = Self.change(progress, unit: unit, now: now) {
            Text(verbatim: change)
                .typeStyle(.rowTitle)
                .foregroundStyle(Theme.ink)
                .padding(.top, Theme.Spacing.xl)
                .accessibilityIdentifier("exerciseDetail.change")
        }
        if let data = TrendData.line(chart.points, unit: unit.symbol, now: now) {
            TrendChart(
                data: data,
                title: String(localized: "Heaviest", comment: "Results: the heaviest weight of each workout"),
                identifier: "exerciseDetail.chart"
            )
            .padding(.top, Theme.Spacing.xs)
        }
        VStack(spacing: 0) {
            let sessions = Array(progress.sessions.prefix(Self.shownResults))
            ForEach(Array(sessions.enumerated()), id: \.element.workoutID) { index, session in
                if index > 0 { RowLine() }
                SessionRow(session: session, unit: unit, now: now)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: SessionRow.spoken(session, now: now, unit: unit)))
                    .accessibilityIdentifier("exerciseDetail.session.\(session.workoutID.uuidString)")
            }
        }
        .padding(.top, Theme.Spacing.m)
        TextButton("All results") { showsResults = true }
            .accessibilityIdentifier("exerciseDetail.results")
    }

    /// "Up 7.5 kg since January".
    static func change(
        _ progress: ExerciseProgress, unit: WeightUnit, now: Date, language: DisplayLanguage = .app
    ) -> String? {
        let series = progress.series.filter { !$0.isDeload }
        guard let first = series.first, let last = series.last else { return nil }
        let bundle = language.bundle
        if series.count < 2 {
            return String(localized: "Done once so far.", bundle: bundle)
        }
        let since = ShortDate.month(first.date, now: now, language: language)
        if let old = first.topWeightKg, let new = last.topWeightKg, abs(new - old) > 0.0005 {
            let amount = LTR.isolate(
                "\(Formatting.number(Units.convert(abs(new - old), from: .kg, to: unit), maxDecimals: 1)) \(unit.symbol)"
            )
            if progress.loadType.lessWeightIsProgress {
                return new < old
                    ? String(localized: "\(amount) less help since \(since)", bundle: bundle)
                    : String(localized: "\(amount) more help since \(since)", bundle: bundle)
            }
            return new > old
                ? String(localized: "Up \(amount) since \(since)", bundle: bundle)
                : String(localized: "Down \(amount) since \(since)", bundle: bundle)
        }
        if ProgressVerdict.isUp(last, over: first, loadType: progress.loadType) {
            return String(localized: "More reps since \(since)", bundle: bundle)
        }
        return String(localized: "Holding steady since \(since)", bundle: bundle)
    }

    // MARK: Data

    private struct Loaded {
        /// The exercise with its history; `nil` when the store does not have the exercise.
        var progress: ExerciseProgress?
        /// Workouts of the plan in use that do not have the exercise.
        var days: [PlanDayRecord] = []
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

    /// Reads the exercise with everything the screen shows. `nil` when the store does not have the exercise.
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

    /// The position of a working set among the working sets of the session, from 1. `nil` for the other set types.
    static func workingNumber(of set: SetRecord, in sets: [SetRecord]) -> Int? {
        guard set.type == .working else { return nil }
        return sets.filter { $0.type == .working }.firstIndex { $0.id == set.id }.map { $0 + 1 }
    }

    private func add(to dayID: UUID) {
        do {
            try services.plans.addItem(toDay: dayID, exerciseID: exerciseID, now: services.now())
        } catch {
            saveFailed = true
        }
    }

    private func load() {
        do {
            let progress = try Self.progress(of: exerciseID, exercises: services.exercises, workouts: services.workouts)
            let days = try services.plans.activePlan()?.days
                .filter { day in !day.items.contains { $0.exerciseID == exerciseID } }
                .sorted { $0.sortOrder < $1.sortOrder } ?? []
            loaded = Loaded(progress: progress, days: days)
            failure = nil
        } catch {
            failure = error
        }
    }

    private struct Trigger: Equatable {
        var history: Int
        var library: Int
        var plan: Int
    }
}

/// One workout of an exercise: the day, the weight and the reps.
struct SessionRow: View {
    let session: ExerciseSession
    let unit: WeightUnit
    let now: Date

    var body: some View {
        let line = SessionLine.make(session, unit: unit)
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: ShortDate.relative(session.date, now: now))
                .typeStyle(.sentence)
                .frame(minWidth: 80, alignment: .leading)
            Text(verbatim: line.weights)
                .typeStyle(.body)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: line.reps)
                .typeStyle(.sentence)
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// What VoiceOver reads for a workout of the exercise: the day, the workout and every set.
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
