import Accessibility
import Charts
import LiftCore
import SwiftUI

/// The chart of one exercise (docs/DESIGN.md 4.4): metric picker, the values of one session, a line
/// with one point per session, range picker, and below the card the best value and the change in the
/// range.
///
/// - One point per session that has a value. A session without one is left out and breaks the line:
///   nothing is drawn where nothing was recorded, and nothing is drawn as 0.
/// - A session of a planned lighter week is a hollow point; the legend under the chart says so.
/// - A tap on the chart selects the nearest session, and so does a drag after holding a finger on it
///   for a moment (a plain swipe scrolls the screen); its values replace those of the last session
///   above the chart until the selection is cleared.
/// - Time runs from left to right in every language; the labels are in the app's language.
/// - The time axis has as many date labels as fit at the current text size, none of them cut off.
///
/// Identifiers for UI tests: `exerciseDetail.metric.<metric>`, `exerciseDetail.range.<range>`,
/// `exerciseDetail.chart` (the plot), `exerciseDetail.chart.empty`, `exerciseDetail.chart.header`,
/// `exerciseDetail.chart.clear`, `exerciseDetail.chart.legend`, `exerciseDetail.chart.missing`,
/// `exerciseDetail.chart.best`, `exerciseDetail.chart.change`.
struct ExerciseChartCard: View {
    let progress: ExerciseProgress
    /// The current time (`services.now()`).
    let now: Date
    let unit: WeightUnit
    @Binding var metric: ProgressMetric
    @Binding var range: ProgressRange
    /// The workout of the selected session; `nil` shows the last session of the range.
    @Binding var selectedID: UUID?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The width of the chart with its axis labels, measured on screen.
    @State private var chartWidth: CGFloat = 320

    /// The metric that is shown: the chosen one, or the top weight when the exercise no longer has it.
    private var shownMetric: ProgressMetric {
        progress.metrics.contains(metric) ? metric : .topWeight
    }

    var body: some View {
        let chart = progress.chart(metric: shownMetric, range: range, unit: unit, now: now, calendar: .current)
        let selected = chart.point(id: selectedID)
        VStack(spacing: Theme.Spacing.s) {
            Card {
                if progress.metrics.count > 1 {
                    metricPicker
                }
                header(selected ?? chart.points.last, in: chart, isSelection: selected != nil)
                if chart.points.isEmpty {
                    emptyPlot(chart)
                } else {
                    plot(chart, selected: selected)
                    notes(chart)
                }
                rangePicker
            }
            AdaptiveStack(spacing: Theme.Spacing.s) {
                StatTile(
                    value: chart.best.map { ProgressText.value(kilograms: $0.kilograms, metric: chart.metric, unit: unit) },
                    caption: "Best in range",
                    systemImage: Theme.Symbol.record
                )
                .accessibilityIdentifier("exerciseDetail.chart.best")
                StatTile(
                    value: ProgressText.change(chart.change, metric: chart.metric, unit: unit),
                    caption: "Change in range",
                    systemImage: "plusminus"
                )
                .accessibilityIdentifier("exerciseDetail.chart.change")
            }
        }
    }

    // MARK: Pickers

    private var metricPicker: some View {
        ChipFlow {
            ForEach(progress.metrics) { item in
                Chip(
                    // In Hebrew "Est. 1RM" starts with "1RM".
                    verbatim: ProgressText.inReadingDirection(ProgressText.name(of: item, loadType: progress.loadType)),
                    isSelected: item == shownMetric
                ) {
                    metric = item
                }
                .accessibilityLabel(Text(verbatim: ProgressText.spokenName(of: item, loadType: progress.loadType)))
                .accessibilityIdentifier("exerciseDetail.metric.\(item.rawValue)")
            }
        }
    }

    private var rangePicker: some View {
        ChipFlow {
            ForEach(ProgressRange.allCases) { item in
                Chip(verbatim: ProgressText.name(of: item), isSelected: item == range) {
                    range = item
                }
                .accessibilityLabel(Text(verbatim: ProgressText.spokenName(of: item)))
                .accessibilityIdentifier("exerciseDetail.range.\(item.rawValue)")
            }
        }
    }

    // MARK: Header

    /// The values of one session: the selected one, otherwise the last of the range.
    private func header(_ point: ProgressChartPoint?, in chart: ProgressChart, isSelection: Bool) -> some View {
        let name = ProgressText.spokenName(of: chart.metric, loadType: progress.loadType)
        var headline = Formatting.blank
        var caption = ""
        var spoken = name
        if let point {
            headline = ProgressText.headline(of: point, metric: chart.metric, unit: unit)
            caption = self.caption(of: point)
            let parts: [String] = [
                name,
                ProgressText.spokenHeadline(of: point, metric: chart.metric, unit: unit),
                DateText.fullDay(point.date),
                progress.session(of: point.id)?.workoutName ?? "",
            ]
            spoken = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        }
        return HStack(alignment: .top, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: headline)
                    .font(.numberL)
                    .foregroundStyle(.primary)
                if !caption.isEmpty {
                    Text(verbatim: caption)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityIdentifier("exerciseDetail.chart.header")
            if isSelection {
                Button {
                    selectedID = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .minimumHitTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear selection", comment: "Exercise chart: button that goes back from a selected session to the last one"))
                .accessibilityIdentifier("exerciseDetail.chart.clear")
            }
        }
    }

    /// "Sun, 8 Mar · Upper A · Lighter week".
    private func caption(of point: ProgressChartPoint) -> String {
        var parts = [DateText.relativeDay(point.date, now: now, includesWeekday: true)]
        if let name = progress.session(of: point.id)?.workoutName, !name.isEmpty {
            parts.append(name)
        }
        if point.isDeload {
            parts.append(String(localized: "Lighter week", comment: "A session of a planned lighter (deload) week"))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Plot

    private func plot(_ chart: ProgressChart, selected: ProgressChartPoint?) -> some View {
        let dateLabel = String(localized: "Date", comment: "Exercise chart, VoiceOver: name of the time axis")
        let valueLabel = ProgressText.spokenName(of: chart.metric, loadType: progress.loadType)
        let segmentLabel = "segment"
        // Many sessions: smaller points, so that they do not run into each other.
        let diameter: CGFloat = chart.points.count > 30 ? 6 : 9
        let dateAxis = chart.dateAxis(calendar: .current) { labels in
            dateLabelShare(labels, in: chart)
        }
        return Chart {
            ForEach(chart.points) { point in
                LineMark(
                    x: .value(dateLabel, point.date),
                    y: .value(valueLabel, point.value),
                    series: .value(segmentLabel, point.segment)
                )
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .foregroundStyle(Theme.ink)
                .accessibilityHidden(true)
            }
            if let selected {
                RuleMark(x: .value(dateLabel, selected.date))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
            ForEach(chart.points) { point in
                PointMark(
                    x: .value(dateLabel, point.date),
                    y: .value(valueLabel, point.value)
                )
                .symbol {
                    ChartPointSymbol(isHollow: point.isDeload, diameter: point.id == selected?.id ? diameter + 6 : diameter)
                }
                .accessibilityLabel(DateText.fullDay(point.date))
                .accessibilityValue(ProgressText.spokenHeadline(of: point, metric: chart.metric, unit: unit))
            }
        }
        .chartXScale(domain: chart.dates)
        .chartYScale(domain: chart.axis.domain)
        .chartXAxis {
            AxisMarks(values: dateAxis.ticks) { value in
                AxisGridLine()
                AxisTick()
                // A label starts at its tick; `dateAxis` left room for it.
                AxisValueLabel(anchor: .topLeading) {
                    if let date = value.as(Date.self) {
                        Text(verbatim: ProgressText.axisDate(date, labels: dateAxis.labels))
                            .font(.caption)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: chart.axis.ticks) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(verbatim: ProgressFormat.axis(number, metric: chart.metric))
                            .font(.caption)
                            .monospacedDigit()
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear
                    .contentShape(.rect)
                    .gesture(
                        SpatialTapGesture().onEnded { tap in
                            select(at: tap.location, in: chart, proxy: proxy, geometry: geometry)
                        }
                    )
                    // Hold, then drag: a plain swipe stays with the scroll view around the chart.
                    .gesture(
                        HoldAndDragGesture { location in
                            select(at: location, in: chart, proxy: proxy, geometry: geometry)
                        }
                    )
                    // VoiceOver reads the points themselves and the Audio Graph.
                    .accessibilityHidden(true)
            }
        }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? 260 : 220)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            chartWidth = width
        }
        // The axis labels grow with the text size up to the second accessibility size; beyond that
        // they would leave no room for the plot. The values above the chart grow without a limit.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        // Time runs from left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityChartDescriptor(ProgressChartDescriptor(
            title: valueLabel,
            dateTitle: dateLabel,
            summary: ProgressText.sessionCount(chart.points.count),
            chart: chart
        ))
        // A container around the points, so that a UI test finds the plot as one element.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exerciseDetail.chart")
    }

    /// The point size of the axis labels (`Font.caption`) at the current text size. The labels stop
    /// growing at the second accessibility size.
    private var axisLabelSize: Double {
        switch dynamicTypeSize {
        case .xSmall, .small, .medium: 11
        case .large: 12
        case .xLarge: 14
        case .xxLarge: 16
        case .xxxLarge: 18
        case .accessibility1: 22
        default: 26
        }
    }

    /// How much of the time axis one date label needs: an estimate from the length of the label in
    /// the app's language, the text size and the width that the value labels leave for the plot.
    private func dateLabelShare(_ labels: ProgressDateAxis.Labels, in chart: ProgressChart) -> Double {
        // A letter or digit of the label font is about 0.55 of the point size wide; one more for room.
        let characters = [chart.dates.lowerBound, chart.dates.upperBound]
            .map { ProgressText.axisDate($0, labels: labels).count }
            .max() ?? 6
        let label = Double(characters + 1) * 0.55 * axisLabelSize
        let widestValue = chart.axis.ticks
            .map { ProgressFormat.axis($0, metric: chart.metric).count }
            .max() ?? 3
        let valueLabels = Double(widestValue) * 0.62 * axisLabelSize + 8
        let plot = Swift.max(Double(chartWidth) - valueLabels, 120)
        return label / plot
    }

    /// Selects the session nearest in time to a touch.
    /// - Parameter location: The touch in the coordinates of the chart.
    private func select(at location: CGPoint, in chart: ProgressChart, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let plot = proxy.plotFrame else { return }
        let x = location.x - geometry[plot].origin.x
        guard let date: Date = proxy.value(atX: x), let point = chart.point(nearest: date) else { return }
        if selectedID != point.id {
            selectedID = point.id
        }
    }

    /// Shown instead of the plot when the range has no session with a value.
    private func emptyPlot(_ chart: ProgressChart) -> some View {
        let hasValues = progress.series.contains { chart.metric.kilograms(of: $0) != nil }
        return Group {
            if hasValues {
                Text("No sessions in this range", comment: "Exercise chart: the chosen time range has no session")
            } else {
                Text("No weight was recorded for this exercise yet.", comment: "Exercise chart: every session of the exercise was logged without a weight")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
        .multilineTextAlignment(.center)
        .accessibilityIdentifier("exerciseDetail.chart.empty")
    }

    /// The legend and the small print under the plot.
    @ViewBuilder
    private func notes(_ chart: ProgressChart) -> some View {
        if chart.points.contains(where: \.isDeload) {
            HStack(spacing: Theme.Spacing.xs) {
                ChartPointSymbol(isHollow: true, diameter: 9)
                    .accessibilityHidden(true)
                Text("Lighter week", comment: "A session of a planned lighter (deload) week")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("exerciseDetail.chart.legend")
        }
        if chart.sessionsWithoutValue > 0 {
            Text(
                "Sessions without a value are not drawn: \(chart.sessionsWithoutValue)",
                comment: "Exercise chart: how many sessions of the range have no value for the metric and are left out"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("exerciseDetail.chart.missing")
        }
        if let explanation = ProgressText.explanation(of: chart.metric, loadType: progress.loadType) {
            Text(verbatim: explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Holding a finger on a view for a moment and then dragging it: reports where the finger is, in the
/// coordinates of the view, when the hold is recognized and whenever the finger moves after that.
///
/// A UIKit recognizer, because it leaves a plain swipe to the scroll view around the view: a SwiftUI
/// long press followed by a drag kept the screen from scrolling when a swipe started on the chart.
struct HoldAndDragGesture: UIGestureRecognizerRepresentable {
    let onChange: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.2
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            onChange(context.converter.localLocation)
        default:
            break
        }
    }
}

/// A point of the chart: filled for an ordinary session, a ring for a session of a lighter week.
struct ChartPointSymbol: View {
    let isHollow: Bool
    let diameter: CGFloat

    var body: some View {
        Circle()
            .fill(isHollow ? Theme.cardBackground : Theme.ink)
            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: diameter > 7 ? 2 : 1.5))
            .frame(width: diameter, height: diameter)
    }
}

/// The chart for the Audio Graph of VoiceOver: a title, the two axes with spoken values and the
/// points of the range.
struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let dateTitle: String
    let summary: String
    let chart: ProgressChart

    func makeChartDescriptor() -> AXChartDescriptor {
        let metric = chart.metric
        let symbol = chart.unit.symbol
        let dates = AXNumericDataAxisDescriptor(
            title: dateTitle,
            range: chart.dates.lowerBound.timeIntervalSinceReferenceDate...chart.dates.upperBound.timeIntervalSinceReferenceDate,
            gridlinePositions: []
        ) { value in
            DateText.fullDay(Date(timeIntervalSinceReferenceDate: value))
        }
        let values = AXNumericDataAxisDescriptor(
            title: title,
            range: chart.axis.domain,
            gridlinePositions: chart.axis.ticks
        ) { value in
            "\(ProgressFormat.number(value, metric: metric)) \(symbol)"
        }
        let series = AXDataSeriesDescriptor(
            name: title,
            isContinuous: true,
            dataPoints: chart.points.map { point in
                AXDataPoint(x: point.date.timeIntervalSinceReferenceDate, y: point.value)
            }
        )
        return AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: dates,
            yAxis: values,
            additionalAxes: [],
            series: [series]
        )
    }
}
