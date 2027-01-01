import LiftCore
import LiftData
import SwiftUI

/// The sheets of the body screens.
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

/// The screens pushed from the body-weight screen.
enum BodyRoute: Hashable {
    /// Every stored measurement of one kind, newest first.
    case entries(MeasurementKind)
    case waist
}

extension View {
    /// Presents the sheets of the Body tab.
    func bodySheet(_ sheet: Binding<BodySheet?>) -> some View {
        self.sheet(item: sheet, onDismiss: { TapLog.note("body sheet dismissed") }) { sheet in
            let _ = TapLog.note("body sheet content built: \(sheet.id)")
            Group {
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
            .onAppear { TapLog.note("body sheet appeared") }
            .onDisappear { TapLog.note("body sheet disappeared") }
        }
    }
}

/// Body weight (docs/DESIGN.md 6.3, drawing 39): the seven-day average, one sentence, the chart, **Weigh in**, the last
/// two weigh-ins and the waist. The judgement is LiftCore `Trend` on seven-day averages, never on one weigh-in.
///
/// Identifiers for UI tests: `screen.body`, `body.average`, `body.headline`, `body.sentence`, `body.newDate`,
/// `body.chart`, `body.logWeight`, `body.entry.<UUID>`, `body.entries.all`, `body.waist`, `body.menu` with
/// `body.menu.goal` and `body.chart.range`, `body.empty`, and under UI tests `body.probe`.
struct BodyRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var snapshot: BodySnapshot?
    @State private var failure: (any Error)?
    @State private var sheet: BodySheet?
    @State private var range: BodyChartRange = .threeMonths

    private var unit: WeightUnit { settings.weightUnit }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure, isWholeScreen: true) { load() }
            } else if let snapshot {
                content(snapshot)
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .workoutColors(.petrol)
        .navigationTitle(Text("Weight", comment: "Body weight, as a heading"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                menu
            }
        }
        .navigationDestination(for: BodyRoute.self) { route in
            switch route {
            case .entries(let kind): BodyEntriesView(kind: kind)
            case .waist: WaistView()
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
        .bodySheet($sheet)
        .onAppear { TapLog.note("BodyRootView appeared") }
        .onDisappear { TapLog.note("BodyRootView disappeared") }
        .onChange(of: sheet?.id) { _, id in TapLog.note("body.sheet = \(id ?? "nil")") }
    }

    private var menu: some View {
        Menu {
            Button { sheet = .goal } label: {
                Label {
                    Text("Your goal", comment: "Body: the goal of the body weight")
                } icon: {
                    Image(systemName: "target")
                }
            }
            .accessibilityIdentifier("body.menu.goal")
            Picker(selection: $range) {
                ForEach(BodyChartRange.allCases) { range in
                    Text(Self.title(range)).tag(range)
                }
            } label: {
                Label {
                    Text("Chart period", comment: "Menu: how far back a chart goes")
                } icon: {
                    Image(systemName: "calendar")
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("body.chart.range")
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Text("More", comment: "VoiceOver: the menu of a screen"))
        .accessibilityIdentifier("body.menu")
    }

    static func title(_ range: BodyChartRange) -> LocalizedStringResource {
        switch range {
        case .month: "1 month"
        case .threeMonths: "3 months"
        case .sixMonths: "6 months"
        case .all: "All"
        }
    }

    private func content(_ snapshot: BodySnapshot) -> some View {
        let now = services.now()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if snapshot.weights.isEmpty {
                    Text("Weigh in to see where it is going.", comment: "Body: nothing logged yet")
                        .typeStyle(.innerTitle)
                        .foregroundStyle(Theme.ink)
                        .balanced()
                        .padding(.top, Theme.Spacing.s)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("body.empty")
                    EmptyChartFrame()
                        .padding(.top, Theme.Spacing.xl)
                } else {
                    figure(snapshot, now: now)
                    if let data = BodyChartView.weight(snapshot, range: range, unit: unit, now: now) {
                        TrendChart(
                            data: data, height: 196,
                            title: String(localized: "Weight", bundle: .appLanguage, comment: "Body weight, as a heading"),
                            identifier: "body.chart"
                        )
                        .padding(.top, Theme.Spacing.xxs)
                    }
                }
                MainButton("Weigh in", systemImage: "plus") {
                    TapLog.note("action body.logWeight (sheet was \(sheet?.id ?? "nil"))")
                    sheet = .logWeight
                }
                    .padding(.top, Theme.Spacing.l)
                    .accessibilityIdentifier("body.logWeight")
                rows(snapshot, now: now)
                    .padding(.top, Theme.Spacing.s)
                if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
                    BodyProbe(
                        measurements: snapshot.weights + snapshot.waists,
                        goal: snapshot.goal,
                        now: now
                    )
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppDestination.body.screenAccessibilityIdentifier)
        }
    }

    @ViewBuilder
    private func figure(_ snapshot: BodySnapshot, now: Date) -> some View {
        let average = snapshot.summary.currentAverageKg
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Text(verbatim: BodyText.averageNumber(average, unit: unit))
                .typeStyle(.bigNumber)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if average != nil {
                Text(verbatim: unit.shortName())
                    .typeStyle(.heading)
                    .foregroundStyle(Theme.sub)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("7-day average", comment: "Body: the big number"))
        .accessibilityValue(Text(verbatim: BodyText.spokenAverage(average, unit: unit)))
        .accessibilityIdentifier("body.average")
        if let headline = BodyWords.headline(snapshot.summary.judgement) {
            Text(verbatim: headline)
                .typeStyle(.heading)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("body.headline")
        }
        if let sentence = BodyWords.sentence(for: snapshot, unit: unit, now: now) {
            Text(verbatim: sentence)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .padding(.top, Theme.Spacing.xxs)
                .accessibilityIdentifier("body.sentence")
        }
        if snapshot.summary.insufficiency == .targetDatePassed {
            TextButton("New date") { sheet = .goal }
                .accessibilityIdentifier("body.newDate")
        }
    }

    private func rows(_ snapshot: BodySnapshot, now: Date) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(snapshot.weights.prefix(2))) { measurement in
                Button { sheet = .edit(measurement) } label: {
                    AdaptiveStack(spacing: Theme.Spacing.xxs) {
                        Text(verbatim: Self.day(measurement.date, now: now))
                            .typeStyle(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: BodyText.value(of: measurement, unit: unit))
                            .typeStyle(.rowTitle)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 46)
                    .contentShape(.rect)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityLabel(Text(verbatim: BodyText.spokenEntry(measurement, unit: unit, now: now)))
                .accessibilityIdentifier("body.entry.\(measurement.id.uuidString)")
                RowLine()
            }
            NavigationLink(value: BodyRoute.waist) {
                FactRow(
                    verbatim: snapshot.waist.latestCm.map {
                        String(localized: "Waist \(BodyText.centimetres($0))", bundle: .appLanguage, comment: "Body: the latest waist measurement")
                    } ?? String(localized: "Waist", bundle: .appLanguage, comment: "Body: the waist measurement"),
                    second: BodyWords.waistChange(snapshot.waist, now: now)
                )
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("body.waist")
            if snapshot.weights.count > 2 {
                RowLine()
                NavigationLink(value: BodyRoute.entries(.weight)) {
                    FactRow(
                        verbatim: String(localized: "All weigh-ins", bundle: .appLanguage, comment: "Body: title of the list of logged body weights"),
                        value: String(snapshot.weights.count)
                    )
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("body.entries.all")
            }
        }
    }

    /// "Today", "Friday, March 13".
    static func day(_ date: Date, now: Date, language: DisplayLanguage = .app) -> String {
        let calendar = Calendar.current
        let days = DayKey(date, calendar: calendar).days(to: DayKey(now, calendar: calendar))
        return days == 0 || days == 1
            ? DateText.relativeDay(date, now: now, language: language)
            : date.formatted(Date.FormatStyle(locale: language.locale).weekday(.wide).month(.abbreviated).day())
    }

    private func load() {
        do {
            snapshot = try BodySnapshot.load(from: services.body, now: services.now(), calendar: .current)
            failure = nil
        } catch {
            failure = error
        }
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
