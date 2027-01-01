import LiftCore
import LiftData
import SwiftUI

/// Results of one exercise (docs/DESIGN.md 6.3, drawings 33 and 33b): three values with their chart, the best ones and
/// every workout.
///
/// Identifiers for UI tests: `screen.exerciseResults`, `results.metric.<metric>`, `results.value`, `results.period`,
/// `results.assistance`, `results.calculated`, `results.load`, `results.chart`, `results.best.heaviest`, `results.best.reps`,
/// `results.reps.<row>`, `results.session.<workout UUID>`, `results.menu`.
struct ExerciseResultsView: View {
    let exerciseID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var progress: ExerciseProgress?
    @State private var failure: (any Error)?
    @State private var metric = ProgressMetric.topWeight
    @State private var range = ProgressRange.all
    @State private var showsAllReps = false
    @State private var showsSettings = false
    @State private var opened: UUID?

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure, isWholeScreen: true) { load() }
            } else if let progress {
                content(progress)
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .workoutColors(.petrol)
        .navigationTitle(Text(verbatim: progress?.exercise.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: services.changes.history &+ services.changes.exercises) { load() }
    }

    private func content(_ progress: ExerciseProgress) -> some View {
        let unit = settings.weightUnit
        let now = services.now()
        let assisted = progress.loadType.lessWeightIsProgress
        let shown = assisted || !progress.metrics.contains(metric) ? .topWeight : metric
        let chart = progress.chart(metric: shown, range: range, unit: unit, now: now, calendar: .current)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !assisted && progress.metrics.count > 1 {
                    SegmentBar(
                        choices: progress.metrics.map { ($0, Self.title($0), "results.metric.\($0.rawValue)") },
                        selection: $metric
                    )
                    .padding(.top, Theme.Spacing.s)
                }
                valueLine(chart)
                    .padding(.top, Theme.Spacing.m)
                underValue(shown, loadType: progress.loadType, unit: unit)
                if assisted {
                    Text(
                        "Less help is better. The line goes down as you get stronger.",
                        comment: "Results of an assisted exercise"
                    )
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .padding(.top, Theme.Spacing.xs)
                    .accessibilityIdentifier("results.assistance")
                }
                if let data = TrendData.line(chart.points, unit: unit.shortName(), now: now) {
                    TrendChart(data: data, title: Self.title(shown), identifier: "results.chart")
                        .padding(.top, Theme.Spacing.m)
                }
                best(progress, unit: unit)
                heading(Text("Every workout", comment: "Results: heading of the list of all workouts"))
                ForEach(Array(progress.sessions.enumerated()), id: \.element.workoutID) { index, session in
                    if index > 0 { RowLine() }
                    Button { opened = session.workoutID } label: {
                        SessionRow(session: session, unit: unit, now: now)
                    }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityIdentifier("results.session.\(session.workoutID.uuidString)")
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.exerciseResults")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showsSettings = true } label: {
                        Label {
                            Text("Exercise settings", comment: "Menu of one exercise")
                        } icon: {
                            Image(systemName: "slider.horizontal.3")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(Text("More", comment: "VoiceOver: the menu of a screen"))
                .accessibilityIdentifier("results.menu")
            }
        }
        .navigationDestination(isPresented: $showsSettings) {
            LibraryExerciseView(exerciseID: exerciseID)
        }
        .navigationDestination(item: $opened) { id in
            WorkoutDetailView(workoutID: id)
        }
    }

    private func valueLine(_ chart: ProgressChart) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            Text(verbatim: chart.best.map { ProgressFormat.number($0.value, metric: chart.metric) } ?? Formatting.blank)
                .font(.system(size: 56, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("results.value")
            Spacer(minLength: Theme.Spacing.xs)
            Menu {
                Picker(selection: $range) {
                    ForEach(ProgressRange.allCases) { choice in
                        Text(verbatim: Self.title(choice)).tag(choice)
                    }
                } label: {
                    Text("Chart period", comment: "Menu: how far back the chart goes")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: Self.title(range)).typeStyle(.body)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.sub)
                }
                .foregroundStyle(Theme.ink)
                .minimumHitTarget()
            }
            .accessibilityIdentifier("results.period")
        }
    }

    /// What the big number is: the unit and in what sense it is the best, that an estimate was not lifted, and how
    /// the weight is counted.
    @ViewBuilder
    private func underValue(_ metric: ProgressMetric, loadType: LoadType, unit: WeightUnit) -> some View {
        Text(verbatim: Self.valueWords(metric, loadType: loadType, unit: unit, isNarrowed: range != .all))
            .typeStyle(.sentence)
            .foregroundStyle(Theme.sub)
            .accessibilityIdentifier("results.unit")
        if metric == .estimatedOneRepMax {
            Text("Calculated from your sets, not lifted.", comment: "Results: under the estimated heaviest single repetition")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .balanced()
                .accessibilityIdentifier("results.calculated")
        }
        if metric != .volume, let caption = WeightCaption.text(loadType) {
            Text(verbatim: caption)
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
                .accessibilityIdentifier("results.load")
        }
    }

    /// "kg, your best", "kg, estimated", "kg, least help", "kg, most in one workout". With a shorter period chosen
    /// the heaviest weight is not called the best ever.
    static func valueWords(
        _ metric: ProgressMetric, loadType: LoadType, unit: WeightUnit, isNarrowed: Bool = false,
        language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        let name = unit.shortName(in: language)
        if loadType.lessWeightIsProgress {
            return String(localized: "\(name), least help", bundle: bundle, comment: "Results: under the big number of an assisted exercise")
        }
        switch metric {
        case .topWeight:
            if isNarrowed {
                return String(localized: "\(name), heaviest in this time", bundle: bundle, comment: "Results: under the big number, a shorter period is chosen")
            }
            return String(localized: "\(name), your best", bundle: bundle, comment: "Results: under the big number, the heaviest weight")
        case .estimatedOneRepMax:
            return String(localized: "\(name), estimated", bundle: bundle, comment: "Results: under the big number, one repetition")
        case .volume:
            return String(localized: "\(name), most in one workout", bundle: bundle, comment: "Results: under the big number, total lifted")
        }
    }

    @ViewBuilder
    private func best(_ progress: ExerciseProgress, unit: WeightUnit) -> some View {
        let records = progress.records
        let assisted = progress.loadType.lessWeightIsProgress
        if let heaviest = records.heaviestWeight {
            heading(Text("Your best", comment: "Results: heading of the best values"))
            bestRow(
                assisted
                    ? String(localized: "Least help", bundle: .appLanguage, comment: "Results: best value of an assisted exercise")
                    : String(localized: "Heaviest set", bundle: .appLanguage, comment: "Results: best value"),
                value: WorkoutWords.result(
                    weightKg: heaviest.weightKg, reps: heaviest.reps,
                    isBodyweight: progress.exercise.equipment == .bodyweight, isHelp: assisted, unit: unit
                )
            )
            .accessibilityIdentifier("results.best.heaviest")
            let byReps = records.bestRepsAtWeight.sorted {
                $0.reps != $1.reps ? $0.reps > $1.reps : $0.weightKg > $1.weightKg
            }
            if let most = byReps.first {
                RowLine()
                Button { showsAllReps.toggle() } label: {
                    bestRow(Self.repsTitle(most.weightKg, assisted: assisted, unit: unit), value: String(most.reps))
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("results.best.reps")
                if showsAllReps {
                    ForEach(Array(progress.repRecords.enumerated()), id: \.offset) { index, record in
                        bestRow(Self.repsTitle(record.weightKg, assisted: assisted, unit: unit), value: String(record.reps))
                            .foregroundStyle(Theme.sub)
                            .accessibilityIdentifier("results.reps.\(index)")
                    }
                }
            }
        }
    }

    private static func repsTitle(_ kilograms: Double, assisted: Bool, unit: WeightUnit) -> String {
        let weight = unit.measure(Formatting.weight(kilograms: kilograms, in: unit))
        return assisted
            ? String(localized: "Most reps with \(weight)", bundle: .appLanguage, comment: "Results of an assisted exercise: most repetitions with this help")
            : String(localized: "Most reps at \(weight)", bundle: .appLanguage, comment: "Results: most repetitions at a weight")
    }

    private func heading(_ text: Text) -> some View {
        text
            .typeStyle(.heading)
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.xs)
    }

    private func bestRow(_ title: String, value: String) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: title)
                .typeStyle(.sentence)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: value)
                .typeStyle(.body)
                .fontWeight(.semibold)
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    static func title(_ metric: ProgressMetric) -> String {
        switch metric {
        case .topWeight: String(localized: "Heaviest", bundle: .appLanguage, comment: "Results: the heaviest weight of each workout")
        case .estimatedOneRepMax: String(localized: "One rep", bundle: .appLanguage, comment: "Results: tab of the estimated heaviest single repetition")
        case .volume: String(localized: "Total lifted", bundle: .appLanguage, comment: "Results: weight times repetitions of a workout")
        }
    }

    static func title(_ range: ProgressRange) -> String {
        switch range {
        case .threeMonths: String(localized: "3 months", bundle: .appLanguage, comment: "Chart period")
        case .sixMonths: String(localized: "6 months", bundle: .appLanguage, comment: "Chart period")
        case .year: String(localized: "1 year", bundle: .appLanguage, comment: "Chart period")
        case .all: String(localized: "All", bundle: .appLanguage, comment: "Chart period or list: everything")
        }
    }

    private func load() {
        do {
            progress = try ExerciseDetailView.progress(
                of: exerciseID, exercises: services.exercises, workouts: services.workouts
            )
            failure = nil
        } catch {
            failure = error
        }
    }
}
