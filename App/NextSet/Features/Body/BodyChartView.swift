import Charts
import LiftCore
import LiftData
import SwiftUI
import UIKit

/// The weight chart (docs/DESIGN.md 4.5): weigh-ins as points (approximate ones hollow), the seven-day
/// average as a line, the goal range as a band and the goal date as a dashed rule.
///
/// Time runs from left to right in every language, like the numbers of the app; the weight axis is on
/// the right (docs/decisions/body.md). A tap selects the nearest day with a weigh-in, and so does a
/// touch that is held and then moved; the selection stays after the finger lifts, so the numbers under
/// the chart can be read. A swipe that starts on the chart still scrolls the screen.
struct BodyChartView: View {
    let model: BodyChartModel
    let unit: WeightUnit
    /// The selected day; `nil` for none.
    @Binding var selectedDay: DayKey?

    @ScaledMetric(relativeTo: .body) private var scaledHeight: CGFloat = 220

    private var height: CGFloat {
        min(max(scaledHeight, 220), 340)
    }

    var body: some View {
        // Axis names for the audio graph and VoiceOver. Passed as strings: a literal here would become a
        // key of the String Catalog of its own.
        let dateName = String(localized: "Date", comment: "Goal editor: label of a date picker")
        let weightName = MeasurementKind.weight.displayName()
        let averageName = String(localized: "7-day average", comment: "Body: the mean of the weigh-ins of the last seven days")
        let segmentName = "segment"

        Chart {
            if let band = model.goalBand {
                if band.upperBound > band.lowerBound {
                    RectangleMark(
                        xStart: .value(dateName, model.xDomain.lowerBound),
                        xEnd: .value(dateName, model.xDomain.upperBound),
                        yStart: .value(weightName, band.lowerBound),
                        yEnd: .value(weightName, band.upperBound)
                    )
                    .foregroundStyle(Theme.positive.opacity(0.16))
                    .accessibilityHidden(true)
                }
                // The edges make the band readable without its fill colour.
                ForEach(Array(Set([band.lowerBound, band.upperBound])).sorted(), id: \.self) { edge in
                    RuleMark(y: .value(weightName, edge))
                        .foregroundStyle(Theme.positive.opacity(0.75))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .accessibilityHidden(true)
                }
            }

            if let goalDate = model.goalDate {
                RuleMark(x: .value(dateName, goalDate))
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .annotation(
                        position: .top,
                        alignment: .center,
                        spacing: 2,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) {
                        Image(systemName: "flag.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .accessibilityHidden(true)
            }

            ForEach(model.averages) { average in
                LineMark(
                    x: .value(dateName, average.date),
                    y: .value(averageName, average.value),
                    series: .value(segmentName, average.segment)
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .foregroundStyle(Theme.ink)
                // The average of a day is spoken with the day's weigh-in.
                .accessibilityHidden(true)
            }

            ForEach(model.points) { point in
                PointMark(
                    x: .value(dateName, point.date),
                    y: .value(weightName, point.value)
                )
                .symbol {
                    if point.isApproximate {
                        Circle()
                            .strokeBorder(Theme.ink.opacity(0.75), lineWidth: 1.5)
                            .background(Circle().fill(Theme.cardBackground))
                            .frame(width: 9, height: 9)
                    } else {
                        Circle()
                            .fill(Color.secondary)
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityLabel(Text(verbatim: DateText.fullDay(point.date)))
                .accessibilityValue(Text(verbatim: Self.spoken(point, unit: unit)))
            }

            if let selected = model.point(on: selectedDay) {
                RuleMark(x: .value(dateName, selected.date))
                    .foregroundStyle(Theme.ink.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .accessibilityHidden(true)
                PointMark(
                    x: .value(dateName, selected.date),
                    y: .value(weightName, selected.value)
                )
                .symbol {
                    Circle()
                        .strokeBorder(Theme.ink, lineWidth: 2)
                        .background(Circle().fill(Theme.cardBackground))
                        .frame(width: 13, height: 13)
                }
                .accessibilityHidden(true)
            }
        }
        .chartXScale(domain: model.xDomain)
        .chartYScale(domain: model.yDomain)
        .chartXAxis {
            AxisMarks(values: BodyChartModel.axisDates(in: model.xDomain, calendar: .current)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.day().month(.abbreviated), anchor: .topLeading)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 5))
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(tap(proxy: proxy, geometry: geometry))
                    .gesture(HoldAndDrag { location in
                        select(at: location, proxy: proxy, geometry: geometry)
                    })
            }
        }
        .padding(.top, Theme.Spacing.m)
        .frame(height: height)
        .overlay {
            if model.points.isEmpty {
                Text("No weigh-ins in this period", comment: "Weight chart: the chosen period has no weigh-in")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(Theme.Spacing.xs)
                    .background(Theme.cardBackground.opacity(0.9), in: Capsule())
                    .accessibilityIdentifier("body.chart.empty")
            }
        }
        // The axis labels stop growing where three dates still fit side by side; the values are also
        // spoken and are written in full in the list below.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .numbersLeftToRight()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Weight chart", comment: "VoiceOver: name of the body-weight chart"))
        .accessibilityIdentifier("body.chart")
    }

    // MARK: Selection

    /// A tap selects the day nearest to it.
    private func tap(proxy: ChartProxy, geometry: GeometryProxy) -> some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                select(at: value.location, proxy: proxy, geometry: geometry)
            }
    }

    /// Selects the day with a weigh-in that is nearest to a place in the chart.
    private func select(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let x = location.x - geometry[plotFrame].origin.x
        guard let date: Date = proxy.value(atX: x), let point = model.point(nearest: date) else { return }
        if selectedDay != point.day {
            selectedDay = point.day
        }
    }

    /// What VoiceOver says for the point of a day: the weigh-in, "Approximate", the seven-day average.
    static func spoken(_ point: BodyChartModel.Point, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        var parts = [spokenDisplayValue(point.value, unit: unit, language: language)]
        if point.isApproximate {
            parts.append(String(localized: "Approximate", bundle: language.bundle))
        }
        if let average = point.average {
            let spokenAverage = spokenDisplayValue(average, unit: unit, language: language)
            parts.append(String(localized: "7-day average: \(spokenAverage)", bundle: language.bundle))
        }
        return parts.joined(separator: ", ")
    }

    /// A value that is already in the display unit, to one decimal, with the unit in words.
    private static func spokenDisplayValue(_ value: Double, unit: WeightUnit, language: DisplayLanguage) -> String {
        let number = Formatting.number(value, maxDecimals: 1)
        switch unit {
        case .kg: return String(localized: "\(number) kilograms", bundle: language.bundle)
        case .lb: return String(localized: "\(number) pounds", bundle: language.bundle)
        }
    }
}

// MARK: - Hold and move

/// Hold, then move: the selection follows the finger. This is UIKit's long press, which gives way to the
/// scroll view as soon as a finger moves before the hold is over. A SwiftUI `LongPressGesture` followed
/// by a `DragGesture` kept the screen from scrolling when the swipe started on the chart.
private struct HoldAndDrag: UIGestureRecognizerRepresentable {
    /// Called with the place of the finger, in the coordinates of the view the gesture is on.
    let onMove: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.2
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        onMove(context.converter.localLocation)
    }
}

// MARK: - Legend

/// The legend of the weight chart: a drawn sample and words for everything that is in the chart.
struct BodyChartLegend: View {
    let model: BodyChartModel

    var body: some View {
        FlowLayout(spacing: Theme.Spacing.m, lineSpacing: Theme.Spacing.xs) {
            item("body.chart.legend.weighIn") {
                Circle().fill(Color.secondary).frame(width: 7, height: 7)
            } title: {
                Text("Weigh-in", comment: "Weight chart legend: one measured body weight")
            }
            if model.hasApproximatePoints {
                item("body.chart.legend.approximate") {
                    Circle().strokeBorder(Theme.ink.opacity(0.75), lineWidth: 1.5).frame(width: 9, height: 9)
                } title: {
                    Text("Approximate weigh-in", comment: "Weight chart legend: a weigh-in marked approximate, drawn hollow")
                }
            }
            item("body.chart.legend.average") {
                Capsule().fill(Theme.ink).frame(width: 16, height: 3)
            } title: {
                Text("7-day average", comment: "Body: the mean of the weigh-ins of the last seven days")
            }
            if model.goalBand != nil {
                item("body.chart.legend.goalRange") {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.positive.opacity(0.16))
                        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.positive.opacity(0.75), lineWidth: 1))
                        .frame(width: 16, height: 10)
                } title: {
                    Text("Goal range", comment: "Weight chart legend: the band between the lowest and highest target weight")
                }
            }
            if model.goalDate != nil {
                item("body.chart.legend.goalDate") {
                    Image(systemName: "flag.fill").font(.caption2).foregroundStyle(.secondary)
                } title: {
                    Text("Goal date", comment: "Weight chart legend: the dashed line at the target date")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func item<Sample: View>(
        _ identifier: String,
        @ViewBuilder sample: () -> Sample,
        title: () -> Text
    ) -> some View {
        HStack(spacing: Theme.Spacing.xxs + 2) {
            sample()
                .frame(minWidth: 16)
                .accessibilityHidden(true)
            title()
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// Lays its views out in rows, starting a new row when the next view does not fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = Theme.Spacing.xs
    var lineSpacing: CGFloat = Theme.Spacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, in: width)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: width.isFinite ? width : widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, in: bounds.width) {
            for entry in row.entries {
                subviews[entry.index].place(
                    at: CGPoint(x: bounds.minX + entry.x, y: bounds.minY + row.y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: entry.size.width, height: entry.size.height)
                )
            }
        }
    }

    private struct Row {
        struct Entry {
            let index: Int
            let x: CGFloat
            let size: CGSize
        }

        var entries: [Entry] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, in width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            let x = current.entries.isEmpty ? 0 : current.width + spacing
            if !current.entries.isEmpty, x + size.width > width {
                rows.append(current)
                let nextY = current.y + current.height + lineSpacing
                current = Row()
                current.y = nextY
                current.entries.append(Row.Entry(index: index, x: 0, size: size))
                current.width = size.width
                current.height = size.height
            } else {
                current.entries.append(Row.Entry(index: index, x: x, size: size))
                current.width = x + size.width
                current.height = max(current.height, size.height)
            }
        }
        if !current.entries.isEmpty {
            rows.append(current)
        }
        return rows
    }
}
