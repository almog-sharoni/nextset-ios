import LiftCore
import LiftData
import SwiftUI

/// The sheets of the Body tab.
enum BodySheet: Identifiable, Equatable {
    case logWeight
    case logWaist
    /// Change or delete a stored weigh-in or waist measurement.
    case edit(BodyMeasurementRecord)
    case goal

    var id: String {
        switch self {
        case .logWeight: "logWeight"
        case .logWaist: "logWaist"
        case .edit(let measurement): "edit-\(measurement.id.uuidString)"
        case .goal: "goal"
        }
    }
}

/// The screens pushed inside the Body tab.
enum BodyRoute: Hashable {
    /// Every stored measurement of one kind, newest first.
    case entries(MeasurementKind)
}

extension View {
    /// Presents the sheets of the Body tab.
    func bodySheet(_ sheet: Binding<BodySheet?>) -> some View {
        self.sheet(item: sheet) { sheet in
            switch sheet {
            case .logWeight:
                LogWeightSheet()
            case .logWaist:
                LogWaistSheet()
            case .edit(let measurement):
                if measurement.kind == .weight {
                    LogWeightSheet(editing: measurement)
                } else {
                    LogWaistSheet(editing: measurement)
                }
            case .goal:
                GoalEditorSheet()
            }
        }
    }
}

/// The root of the Body tab (docs/DESIGN.md 4.5): the seven-day average with the weekly rate, the rate
/// needed and one line that judges the trend; the weight chart; **Log weight**; the latest weigh-ins;
/// the waist; the goal.
///
/// Every number of the trend comes from LiftCore `Trend`: the judgement is made on seven-day averages,
/// never on one weigh-in. When there is not enough data the screen says so and says what is missing.
///
/// Identifiers for UI tests: `screen.body` (the scroll view), `body.average`, `body.basis`,
/// `body.judgement`, `body.missing.<n>`, `body.rate`, `body.needed`, `body.logWeight`, `body.chart`,
/// `body.chart.range`, `body.chart.selection`, `body.chart.legend.*`, `body.entry.<UUID>`,
/// `body.entries.all`, `body.waist.latest`, `body.waist.change`, `body.waist.due`, `body.waist.log`,
/// `body.waist.all`, `body.goal.range`, `body.goal.date`, `body.goal.start`, `body.goal.edit`,
/// `body.empty`, and under UI tests `body.probe` (the numbers of LiftCore for the stored data).
struct BodyRootView: View {
    /// How many weigh-ins the root shows before "See all".
    static let recentWeightLimit = 5
    /// How many waist measurements the root shows before "See all".
    static let recentWaistLimit = 3

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var snapshot: BodySnapshot?
    @State private var failure: (any Error)?
    @State private var actionFailure: String?
    @State private var sheet: BodySheet?
    @State private var range: BodyChartRange = .threeMonths
    @State private var selectedDay: DayKey?

    private var unit: WeightUnit { settings.weightUnit }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let snapshot {
                content(snapshot)
            } else {
                ProgressView()
            }
        }
        .screenBackground()
        .navigationTitle(Text(AppDestination.body.title))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    sheet = .logWeight
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("Log weight", comment: "Title of the sheet that logs a body weight"))
                .accessibilityIdentifier("body.logWeight.toolbar")
            }
        }
        .navigationDestination(for: BodyRoute.self) { route in
            switch route {
            case .entries(let kind):
                BodyEntriesView(kind: kind)
            }
        }
        // Reads when the screen appears and again whenever a measurement or the goal changed.
        .task(id: services.changes.body) {
            load()
        }
        .onChange(of: scenePhase) { _, phase in
            // "Today" may have moved on while the app was in the background.
            if phase == .active {
                load()
            }
        }
        .onChange(of: router.pendingLink, initial: true) {
            if router.consume(.logBodyWeight) {
                sheet = .logWeight
            }
        }
        .onChange(of: range) {
            selectedDay = nil
        }
        .bodySheet($sheet)
        .alert(
            Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
            isPresented: Binding(get: { actionFailure != nil }, set: { if !$0 { actionFailure = nil } })
        ) {
            Button {
                actionFailure = nil
            } label: {
                Text("OK", comment: "Button: dismiss a message")
            }
        } message: {
            Text(verbatim: actionFailure ?? "")
        }
    }

    // MARK: Content

    private func content(_ snapshot: BodySnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                if snapshot.weights.isEmpty {
                    Card {
                        EmptyState(
                            systemImage: "scalemass",
                            title: "No weigh-ins yet",
                            message: "Log your weight a few mornings a week. The trend is judged on 7-day averages, never on a single weigh-in."
                        )
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("body.empty")
                    logWeightButton
                } else {
                    BodyHeaderCard(summary: snapshot.summary, unit: unit, now: services.now())
                    logWeightButton
                    chartCard(snapshot)
                    weightsSection(snapshot)
                }
                BodyWaistSection(
                    waist: snapshot.waist,
                    measurements: Array(snapshot.waists.prefix(Self.recentWaistLimit)),
                    total: snapshot.waists.count,
                    unit: unit,
                    now: services.now(),
                    onLog: { sheet = .logWaist },
                    onEdit: { sheet = .edit($0) },
                    onDelete: { delete($0) }
                )
                BodyGoalSection(
                    goal: snapshot.goal,
                    summary: snapshot.summary,
                    unit: unit,
                    now: services.now(),
                    onEdit: { sheet = .goal }
                )
            }
            .padding(Theme.Spacing.m)
        }
        .accessibilityIdentifier(AppDestination.body.screenAccessibilityIdentifier)
        .overlay(alignment: .topLeading) {
            if LaunchEnvironment.isUITesting {
                BodyProbe(measurements: snapshot.weights + snapshot.waists, goal: snapshot.goal, now: services.now())
            }
        }
    }

    private var logWeightButton: some View {
        PrimaryButton("Log weight", systemImage: "plus") {
            sheet = .logWeight
        }
        .accessibilityIdentifier("body.logWeight")
    }

    private func chartCard(_ snapshot: BodySnapshot) -> some View {
        let model = BodyChartModel.make(
            series: snapshot.series,
            summary: snapshot.summary,
            goal: snapshot.goal,
            range: range,
            unit: unit,
            calendar: .current
        )
        return Card {
            Picker(selection: $range) {
                ForEach(BodyChartRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            } label: {
                Text("Chart period", comment: "Weight chart: name of the control that chooses how far back the chart looks")
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("body.chart.range")

            HStack {
                Spacer()
                Text(verbatim: unit.symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .numbersLeftToRight()
            .padding(.bottom, -Theme.Spacing.s)

            BodyChartView(model: model, unit: unit, selectedDay: $selectedDay)

            BodyChartSelection(point: model.point(on: selectedDay), unit: unit, now: services.now()) {
                selectedDay = nil
            }

            BodyChartLegend(model: model)
        }
    }

    private func weightsSection(_ snapshot: BodySnapshot) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            SectionHeader("Weigh-ins")
            BodyEntriesCard(
                measurements: Array(snapshot.weights.prefix(Self.recentWeightLimit)),
                total: snapshot.weights.count,
                kind: .weight,
                unit: unit,
                now: services.now(),
                onEdit: { sheet = .edit($0) },
                onDelete: { delete($0) }
            )
        }
    }

    // MARK: Actions

    private func load() {
        do {
            snapshot = try BodySnapshot.load(from: services.body, now: services.now(), calendar: .current)
            failure = nil
        } catch {
            failure = error
        }
    }

    private func delete(_ measurement: BodyMeasurementRecord) {
        do {
            try services.body.delete(measurement.id, now: services.now(), undo: services.undo)
            Haptics.play(.destructiveConfirm, settings: settings)
        } catch {
            actionFailure = MeasurementInput.deleteMessage(for: error)
        }
    }
}

extension BodyChartRange {
    /// The short name on the range picker: "1M", "3M", "6M", "All".
    var title: LocalizedStringResource {
        switch self {
        case .month: LocalizedStringResource("1M", comment: "Weight chart period: the last month (short, on a segmented control)")
        case .threeMonths: LocalizedStringResource("3M", comment: "Weight chart period: the last three months (short, on a segmented control)")
        case .sixMonths: LocalizedStringResource("6M", comment: "Weight chart period: the last six months (short, on a segmented control)")
        case .all: LocalizedStringResource("All", comment: "Weight chart period: everything (short, on a segmented control)")
        }
    }
}

// MARK: - Header

/// The top of the Body tab: the seven-day average in large digits, what it was made of, the line that
/// judges the trend, what is missing, and the two weekly rates.
struct BodyHeaderCard: View {
    let summary: WeightTrendSummary
    let unit: WeightUnit
    let now: Date

    var body: some View {
        let missing = BodyText.missing(in: summary, now: now)
        Card {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("7-day average", comment: "Body: the mean of the weigh-ins of the last seven days")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
                    Text(verbatim: BodyText.averageNumber(summary.currentAverageKg, unit: unit))
                        .font(.numberXL)
                    if summary.currentAverageKg != nil {
                        Text(verbatim: unit.symbol)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .numbersLeftToRight()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("7-day average", comment: "Body: the mean of the weigh-ins of the last seven days"))
            .accessibilityValue(Text(verbatim: BodyText.spokenAverage(summary.currentAverageKg, unit: unit)))
            .accessibilityIdentifier("body.average")

            if let basis = BodyText.basis(of: summary) {
                Text(verbatim: basis)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("body.basis")
            }

            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                Image(systemName: BodyText.symbol(for: summary.judgement))
                    .foregroundStyle(TrendPresenter.reasonKind(for: summary.judgement).tint)
                    .accessibilityHidden(true)
                Text(verbatim: TrendPresenter.line(for: summary))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.headline)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("body.judgement")

            ForEach(Array(missing.enumerated()), id: \.offset) { index, line in
                Text(verbatim: line)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("body.missing.\(index)")
            }

            Divider()

            AdaptiveStack(spacing: Theme.Spacing.m, rowAlignment: .top) {
                rate(
                    Text("Current rate, per week", comment: "Body: caption of the weekly rate of change of the 7-day average"),
                    kilogramsPerWeek: summary.weeklyRateKg,
                    identifier: "body.rate"
                )
                rate(
                    Text("Needed rate, per week", comment: "Body: caption of the weekly rate needed to reach the goal range by the goal date"),
                    kilogramsPerWeek: summary.neededWeeklyRateKg,
                    identifier: "body.needed"
                )
            }
        }
    }

    private func rate(_ caption: Text, kilogramsPerWeek: Double?, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(verbatim: BodyText.rate(kilogramsPerWeek, unit: unit))
                .font(.numberL)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            caption
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(
            kilogramsPerWeek == nil
                ? Text("Not recorded", comment: "VoiceOver: a value that is unknown")
                : Text(verbatim: BodyText.rate(kilogramsPerWeek, unit: unit))
        )
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Chart selection

/// What the selected day of the chart holds: the day, its weigh-in and the seven-day average. Without a
/// selection it says how to make one.
struct BodyChartSelection: View {
    let point: BodyChartModel.Point?
    let unit: WeightUnit
    let now: Date
    let onClear: () -> Void

    var body: some View {
        if let point {
            HStack(alignment: .top, spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(verbatim: DateText.relativeDay(point.date, now: now, includesWeekday: true))
                        .font(.subheadline.weight(.semibold))
                    AdaptiveStack(spacing: Theme.Spacing.m, rowAlignment: .firstTextBaseline) {
                        value(
                            point.isApproximate
                                ? Text("Approximate weigh-in", comment: "Weight chart legend: a weigh-in marked approximate, drawn hollow")
                                : Text("Weigh-in", comment: "Weight chart legend: one measured body weight"),
                            text: Self.text(point.value, unit: unit)
                        )
                        value(
                            Text("7-day average", comment: "Body: the mean of the weigh-ins of the last seven days"),
                            text: point.average.map { Self.text($0, unit: unit) } ?? Formatting.blank
                        )
                    }
                }
                Spacer(minLength: Theme.Spacing.xs)
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .minimumHitTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear selection", comment: "Weight chart: button that removes the selected day"))
                .accessibilityIdentifier("body.chart.selection.clear")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("body.chart.selection")
        } else {
            Text("Touch the chart to see a day's weigh-in and average.", comment: "Weight chart: hint shown while no day is selected")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("body.chart.hint")
        }
    }

    private func value(_ caption: Text, text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            caption
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: text)
                .font(.numberBody)
        }
        .accessibilityElement(children: .combine)
    }

    /// A value that is already in the display unit, to one decimal, with the unit: `"82.4 kg"`.
    static func text(_ displayValue: Double, unit: WeightUnit) -> String {
        LTR.isolate("\(Formatting.number(displayValue, maxDecimals: 1)) \(unit.symbol)")
    }
}

// MARK: - Probe

/// Under UI tests only: the numbers LiftCore gives for the stored measurements and goal, as the label
/// of an invisible element (`body.probe`). A UI test cannot import LiftCore, so it reads the expected
/// values here and compares them with what the screen shows. The probe calls `Trend` itself and does
/// not go through the screen's own snapshot.
private struct BodyProbe: View {
    let measurements: [BodyMeasurementRecord]
    let goal: GoalRecord?
    let now: Date

    var body: some View {
        Color.clear
            .frame(width: 2, height: 2)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: summary))
            .accessibilityIdentifier("body.probe")
    }

    private var summary: String {
        let calendar = Calendar.current
        let trend = Trend.weightSummary(measurements: measurements, goal: goal, now: now, calendar: calendar)
        let waist = Trend.waistSummary(measurements: measurements, now: now, calendar: calendar)
        func number(_ value: Double?) -> String {
            value.map { String($0) } ?? "nil"
        }
        return [
            "averageKg=\(number(trend.currentAverageKg))",
            "rateKg=\(number(trend.weeklyRateKg))",
            "neededKg=\(number(trend.neededWeeklyRateKg))",
            "judgement=\(trend.judgement.rawValue)",
            "insufficiency=\(trend.insufficiency?.rawValue ?? "none")",
            "goalMinKg=\(number(trend.goalMinKg))",
            "goalMaxKg=\(number(trend.goalMaxKg))",
            "daysToTarget=\(trend.daysToTargetDate.map(String.init) ?? "nil")",
            "currentDays=\(trend.current.daysWithData)",
            "currentWeighIns=\(trend.current.measurementCount)",
            "previousDays=\(trend.previous.daysWithData)",
            "weighIns=\(measurements.filter { $0.kind == .weight }.count)",
            "waists=\(measurements.filter { $0.kind == .waist }.count)",
            "waistDue=\(waist.isDue ? 1 : 0)",
            "waistCm=\(number(waist.latestCm))",
            "waistChangeCm=\(number(waist.changeCm))",
        ].joined(separator: " ")
    }
}

#Preview {
    NavigationStack {
        BodyRootView()
    }
    .shellPreviewEnvironment()
}
