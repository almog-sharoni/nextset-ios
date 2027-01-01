import LiftCore
import LiftData
import SwiftUI

/// Root screen of the Progress tab (docs/DESIGN.md 6.3, drawings 30, 31 and 44): a headline, the body map with the
/// sets of the last seven days and at most four rows.
///
/// Identifiers for UI tests: `screen.progress`, `progress.headline`, `progress.sentence`, `progress.add` (with
/// `progress.add.weight|waist|cardio`), `bodyNumbers`, `open.history`, `progress.best`, `open.body`,
/// `progress.weighIn`, `progress.allExercises`, `progress.today`.
struct ProgressRootView: View {
    private enum Destination: Hashable {
        case exercise(UUID)
        case allExercises
    }

    private enum Added: String, Identifiable {
        case weight, waist, cardio
        var id: String { rawValue }
    }

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AppRouter.self) private var router
    @State private var shown: Shown?
    @State private var failure: (any Error)?
    @State private var destination: Destination?
    @State private var added: Added?
    @State private var showsList = false

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure, isWholeScreen: true) { load() }
            } else if let shown {
                content(shown)
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .navigationTitle(Text(AppTab.progress.title))
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $destination) { destination in
            switch destination {
            case .exercise(let id): ExerciseDetailView(exerciseID: id)
            case .allExercises: AllExercisesView()
            }
        }
        .sheet(item: $added) { added in
            switch added {
            case .weight: LogWeightSheet()
            case .waist: LogWaistSheet()
            case .cardio: WalkRunSheet(workoutID: nil)
            }
        }
        .sheet(isPresented: $showsList) {
            musclesSheet
        }
        .onChange(of: router.jumps) {
            destination = nil
            added = nil
            showsList = false
        }
        // Reads when the screen appears and again when the history, the library, the plan or the body data changed.
        .task(id: Trigger(
            history: services.changes.history, library: services.changes.exercises,
            plan: services.changes.plans, body: services.changes.body
        )) {
            load()
        }
    }

    private func content(_ shown: Shown) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(shown.verdict)
                    .padding(.horizontal, Theme.Spacing.margin)
                if shown.verdict.kind == .none {
                    // The body waits for its first colours: the page looks like the one that comes after a workout.
                    BodyMapPair(colors: VisualColors(colorScheme, contrast), fills: [:])
                        .frame(height: 270)
                        .padding(.top, Theme.Spacing.xl)
                    MainButton("Go to Today") { router.open(.tab(.today)) }
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.top, Theme.Spacing.xl)
                        .padding(.bottom, Theme.Spacing.xs)
                        .accessibilityIdentifier("progress.today")
                    // Walks and weigh-ins are kept without any workout: they stay reachable.
                    VStack(spacing: 0) {
                        NavigationLink(value: AppDestination.history) {
                            FactRow(verbatim: String(localized: "Past workouts", bundle: .appLanguage, comment: "Screen title"))
                        }
                        .accessibilityIdentifier(AppDestination.history.entryAccessibilityIdentifier)
                        RowLine()
                        weightRow(shown)
                    }
                    .buttonStyle(FadingButtonStyle())
                    .padding(.horizontal, Theme.Spacing.margin)
                } else {
                    Text("Your sets in the last 7 days", comment: "Progress: above the body map")
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.top, Theme.Spacing.xl)
                        .accessibilityIdentifier("progress.map")
                    // With little data eight zeros would look like failure: only the parts with sets are named.
                    BodyNumbers(
                        sets: shown.sets, buttocks: shown.buttocks, hidesZeros: shown.verdict.kind == .thin
                    ) { showsList = true }
                        .padding(.top, Theme.Spacing.s)
                    rows(shown)
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.top, Theme.Spacing.m)
                }
            }
            .padding(.bottom, Theme.Spacing.xxl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppTab.progress.screenAccessibilityIdentifier)
        }
        .opaqueStatusBar()
    }

    // MARK: Headline

    private func header(_ verdict: ProgressVerdict) -> some View {
        AdaptiveHeader {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(headline(verdict.kind))
                    .typeStyle(.progressTitle)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("progress.headline")
                sentence(verdict)?
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .accessibilityIdentifier("progress.sentence")
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        } button: {
            addMenu
        }
    }

    private func headline(_ kind: ProgressVerdict.Kind) -> LocalizedStringResource {
        switch kind {
        case .none: LocalizedStringResource("It starts with one workout", comment: "Progress: headline without any workout")
        case .thin: LocalizedStringResource("A good start", comment: "Progress: headline with few workouts")
        case .stronger: LocalizedStringResource("You’re getting stronger", comment: "Progress: headline")
        case .someUp: LocalizedStringResource("Some lifts are going up", comment: "Progress: headline")
        case .steady: LocalizedStringResource("You’re holding steady", comment: "Progress: headline")
        }
    }

    private func sentence(_ verdict: ProgressVerdict) -> Text? {
        switch verdict.kind {
        case .none:
            nil
        case .thin:
            verdict.workouts == 1
                ? Text(
                    "1 workout so far. After \(ProgressVerdict.enough - 1) more you see here what is going up.",
                    comment: "Progress, one workout: how many are missing"
                )
                : Text(
                    "\(verdict.workouts) workouts so far. After \(ProgressVerdict.enough - verdict.workouts) more you see here what is going up.",
                    comment: "Progress, few workouts: how many there are and how many are missing"
                )
        case .stronger, .someUp, .steady:
            verdict.compared == 0
                ? Text("Nothing to compare yet in the last 8 weeks.", comment: "Progress: nothing to compare")
                : dynamicTypeSize.isAccessibilitySize
                ? Text(
                    "\(verdict.up) of \(verdict.compared) exercises up in 8 weeks",
                    comment: "Progress at very large text: how many exercises got better"
                )
                : Text(
                    "\(verdict.up) of \(verdict.compared) exercises went up in 8 weeks.",
                    comment: "Progress: how many exercises got better"
                )
        }
    }

    private var addMenu: some View {
        Menu {
            Button { added = .weight } label: {
                Label {
                    Text("Weigh in", comment: "Button: log the body weight")
                } icon: {
                    Image(systemName: "scalemass")
                }
            }
            .accessibilityIdentifier("progress.add.weight")
            Button { added = .waist } label: {
                Label {
                    Text(shown?.isWaistDue == true
                        ? String(localized: "Measure waist · due", bundle: .appLanguage, comment: "Menu of Progress: a week since the last one")
                        : String(localized: "Measure waist", bundle: .appLanguage, comment: "Button: log the waist measurement"))
                } icon: {
                    Image(systemName: "ruler")
                }
            }
            .accessibilityIdentifier("progress.add.waist")
            Button { added = .cardio } label: {
                Label {
                    Text("Add a walk or run", comment: "Button: log a walk or a run")
                } icon: {
                    Image(systemName: "figure.walk")
                }
            }
            .accessibilityIdentifier("progress.add.cardio")
        } label: {
            RoundButtonLabel(systemImage: "plus", size: 44, isGlass: true)
        }
        .accessibilityLabel(Text("Add", comment: "VoiceOver: the plus menu"))
        .accessibilityIdentifier("progress.add")
    }

    // MARK: Rows

    @ViewBuilder
    private func rows(_ shown: Shown) -> some View {
        let unit = settings.weightUnit
        VStack(spacing: 0) {
            NavigationLink(value: AppDestination.history) {
                FactRow(verbatim: shown.workoutsTitle, second: shown.workoutsSecond)
            }
            .accessibilityIdentifier(AppDestination.history.entryAccessibilityIdentifier)
            if let growth = shown.growth {
                RowLine()
                Button { destination = .exercise(growth.exercise.id) } label: {
                    FactRow(
                        verbatim: String(
                            localized: "\(LTR.isolate(growth.exercise.name)), \(weight(growth.toKg, unit))", bundle: .appLanguage,
                            comment: "Two parts of one line, separated by a comma"
                        ),
                        second: String(
                            localized: "\(weight(growth.fromKg, unit)) in \(ShortDate.month(growth.fromDate, now: services.now()))", bundle: .appLanguage,
                            comment: "Progress: the weight of the exercise that grew most, and the month it had it"
                        )
                    )
                }
                .accessibilityIdentifier("progress.best")
            }
            if shown.verdict.kind == .thin {
                RowLine()
                allExercises(shown, thin: true)
                RowLine()
                weightRow(shown)
            } else {
                RowLine()
                weightRow(shown)
                RowLine()
                allExercises(shown, thin: false)
            }
        }
        .buttonStyle(FadingButtonStyle())
    }

    private func weight(_ kilograms: Double, _ unit: WeightUnit) -> String {
        unit.measure(Formatting.weight(kilograms: kilograms, in: unit))
    }

    @ViewBuilder
    private func weightRow(_ shown: Shown) -> some View {
        if let title = shown.weightTitle {
            NavigationLink(value: AppDestination.body) {
                FactRow(verbatim: title, second: shown.weightSecond)
            }
            .accessibilityIdentifier(AppDestination.body.entryAccessibilityIdentifier)
        } else {
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                NavigationLink(value: AppDestination.body) {
                    FactRow(
                        verbatim: String(localized: "Weight", bundle: .appLanguage, comment: "Body weight, as a heading"),
                        second: String(localized: "See where it is going.", bundle: .appLanguage, comment: "Progress: no weight yet"),
                        showsChevron: false
                    )
                }
                .accessibilityIdentifier(AppDestination.body.entryAccessibilityIdentifier)
                Button { added = .weight } label: {
                    Text("Weigh in", comment: "Button: log the body weight")
                        .typeStyle(.link)
                        .foregroundStyle(WorkoutColors.petrol.text)
                        .padding(.horizontal, Theme.Spacing.l)
                        .frame(minHeight: 52)
                        .background(Theme.soft, in: Capsule())
                }
                .accessibilityIdentifier("progress.weighIn")
            }
        }
    }

    @ViewBuilder
    private func allExercises(_ shown: Shown, thin: Bool) -> some View {
        let title = String(localized: "All exercises", bundle: .appLanguage, comment: "Screen title: the exercise library")
        Button { destination = .allExercises } label: {
            if thin {
                FactRow(
                    verbatim: title,
                    second: shown.allOnce && shown.exerciseCount == 1
                        ? String(localized: "1 done once", bundle: .appLanguage, comment: "Progress: one exercise, done one time")
                        : shown.allOnce
                        ? String(localized: "\(shown.exerciseCount) done once", bundle: .appLanguage, comment: "Progress: exercises done one time")
                        : String(localized: "\(shown.exerciseCount) done", bundle: .appLanguage, comment: "Progress: exercises with results")
                )
            } else {
                FactRow(verbatim: title, value: String(shown.exerciseCount), titleStyle: .rowTitle)
            }
        }
        .accessibilityIdentifier("progress.allExercises")
    }

    private var musclesSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                SheetHeader("Sets in the last 7 days") { showsList = false }
                BodyNumbersList(sets: BodyPart.sets(shown?.sets ?? [:]), hidesZeros: shown?.verdict.kind == .thin)
            }
            .padding(.horizontal, Theme.Spacing.margin)
        }
        .screenBackground()
        .presentationDetents([.medium, .large])
    }

    // MARK: Data

    private struct Shown {
        var verdict: ProgressVerdict
        var sets: [MuscleGroup: Int]
        var buttocks: Int
        var workoutsTitle: String
        var workoutsSecond: String
        var growth: ProgressGrowth?
        var weightTitle: String?
        var weightSecond: String?
        var exerciseCount: Int
        var allOnce: Bool
        var isWaistDue: Bool
    }

    private func load() {
        do {
            let now = services.now()
            let calendar = Calendar.current
            let history = try services.workouts.history()
            let library = try services.exercises.exercisesByID()
            let plan = try services.plans.activePlan()
            let done = history.filter(\.isDone)
            let verdict = ProgressVerdict.make(history: history, exercises: library, now: now)
            let week = ProgressSets.lastWeek(history: history, exercises: library, now: now)
            let thin = verdict.kind == .thin

            let today = DayKey(now, calendar: calendar)
            let weekStart = today.adding(days: -((today.weekday - settings.firstWeekday + 7) % 7)).startDate(in: calendar)
            let since = thin ? weekStart : now.addingTimeInterval(-28 * 86_400)
            let count = done.count { $0.startedAt >= since }
            let planned = (plan?.days.count { !$0.items.isEmpty } ?? 0) * (thin ? 1 : 4)
            // More than planned: "17 of 16" would read like a mistake.
            let workoutsTitle = planned >= max(1, count)
                ? String(localized: "\(count) of \(planned) workouts", bundle: .appLanguage, comment: "Progress: workouts against the plan")
                : String(localized: "Workouts: \(count)", bundle: .appLanguage, comment: "Progress: number of workouts, without a plan")
            let workoutsSecond = thin
                ? String(localized: "this week", bundle: .appLanguage, comment: "Progress: under the number of workouts")
                : String(localized: "in the last 4 weeks", bundle: .appLanguage, comment: "Progress: under the number of workouts")

            let snapshot = try BodySnapshot.load(from: services.body, now: now, calendar: calendar)
            let unit = settings.weightUnit
            let weightRow = Self.weightWords(snapshot, unit: unit, now: now)
            let exerciseIDs = Set(done.flatMap { $0.exercises.map(\.exerciseID) }).filter { library[$0] != nil }
            shown = Shown(
                verdict: verdict, sets: week.byGroup, buttocks: week.buttocks,
                workoutsTitle: workoutsTitle, workoutsSecond: workoutsSecond,
                growth: thin ? nil : ProgressGrowth.best(history: history, exercises: library, now: now),
                weightTitle: weightRow?.title, weightSecond: weightRow?.second,
                exerciseCount: exerciseIDs.count,
                allOnce: exerciseIDs.allSatisfy { id in
                    done.count { $0.exercises.contains { $0.exerciseID == id } } == 1
                },
                isWaistDue: (snapshot.waist.daysSinceLatest ?? 0) >= 7
            )
            failure = nil
        } catch {
            failure = error
        }
    }

    /// The weight row: "Weight 83.1 kg, on track" and "7-day average. Down 0.2 kg a week."; `nil` without a weigh-in.
    /// A value that rests on one weigh-in is not called an average.
    static func weightWords(
        _ snapshot: BodySnapshot, unit: WeightUnit, now: Date, language: DisplayLanguage = .app
    ) -> (title: String, second: String?)? {
        guard let kilograms = snapshot.summary.currentAverageKg ?? snapshot.lastWeight?.value else { return nil }
        let bundle = language.bundle
        let value = BodyText.average(kilograms, unit: unit, language: language)
        let title = BodyWords.short(snapshot.summary.judgement, language: language).map {
            String(localized: "Weight \(value), \($0)", bundle: bundle, comment: "Progress: body weight and how it goes")
        } ?? String(localized: "Weight \(value)", bundle: bundle, comment: "Progress: body weight")
        let change = BodyWords.change(snapshot.summary.weeklyRateKg, unit: unit, language: language)
        let second: String? = if BodyWords.isAverage(snapshot.summary) {
            change.map {
                String(localized: "7-day average. \($0).", bundle: bundle, comment: "Progress: what the weight is, and the change a week")
            } ?? String(localized: "7-day average.", bundle: bundle, comment: "Progress: what the weight is")
        } else if let change {
            "\(change)."
        } else {
            snapshot.lastWeight.map {
                String(
                    localized: "Last weigh-in on \(ShortDate.day($0.date, now: now, language: language)).", bundle: bundle,
                    comment: "Body: no weigh-in for a while"
                )
            }
        }
        return (title, second)
    }

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var history: Int
        var library: Int
        var plan: Int
        var body: Int
    }
}

/// The headline with the round button at its top corner; above it at accessibility text sizes.
private struct AdaptiveHeader<Title: View, Corner: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let title: Title
    @ViewBuilder let button: Corner

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .trailing, spacing: Theme.Spacing.s) {
                button
                title
            }
        } else {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                title
                button
            }
        }
    }
}

#Preview {
    NavigationStack {
        ProgressRootView()
    }
    .shellPreviewEnvironment()
}
