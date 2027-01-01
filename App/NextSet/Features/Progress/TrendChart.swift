import LiftCore
import SwiftUI

/// The values of a ``TrendChart``: every point stands at its real time.
struct TrendData {
    enum Dot: Equatable {
        /// A ring: a point of a line.
        case hollow
        /// The newest point of a line.
        case last
        /// A weigh-in beside the line of the average.
        case grey
        /// A weigh-in that is not exact.
        case greyHollow
    }

    struct Point: Identifiable, Equatable {
        let id: Int
        let date: Date
        let value: Double
        let dot: Dot
        /// "Mar 1 · 40 kg": shown above the chart when the point is touched.
        let callout: String
        /// What VoiceOver reads for the point.
        let spoken: String
    }

    var points: [Point]
    /// The line, in pieces; `nil` joins the points.
    var line: [[(date: Date, value: Double)]]?
    var dates: ClosedRange<Date>
    /// Gridlines, lowest first. The first and the last are the ends of the scale.
    var ticks: [Double]
    var band: ClosedRange<Double>?
    var bandText: String?
    /// Under the chart: the first at the start, the last at the end, one in between centred.
    var labels: [String]

    /// Gridlines that hold every value, at most five, on round numbers.
    static func ticks(for values: [Double]) -> [Double] {
        let finite = values.filter(\.isFinite)
        guard var low = finite.min(), var high = finite.max() else { return [0, 1] }
        if high - low < 0.0001 {
            low -= 1
            high += 1
        }
        let step = ProgressAxis.niceStep((high - low) / 3)
        let first = (low / step + 1e-6).rounded(.down)
        let last = (high / step - 1e-6).rounded(.up)
        return stride(from: first, through: last, by: 1).map { ($0 * step * 1_000_000).rounded() / 1_000_000 }
    }

    /// Gridlines on whole numbers that hold every value, at most six: 78, 80, 82, 84. For a body weight, where a step of
    /// 2.5 is hard to read.
    static func wholeTicks(for values: [Double]) -> [Double] {
        let finite = values.filter(\.isFinite)
        guard let low = finite.min(), let high = finite.max() else { return [0, 1] }
        var step = 1.0
        for candidate in [1.0, 2, 5, 10, 20, 50, 100] {
            step = candidate
            if (high / candidate).rounded(.up) - (low / candidate).rounded(.down) <= 4 { break }
        }
        let first = (low / step).rounded(.down)
        let last = max((high / step).rounded(.up), first + 2)
        return stride(from: first, through: last, by: 1).map { $0 * step }
    }
}

/// The chart of the app (docs/DESIGN.md 4.2): thin gridlines with their numbers at the end, one line, dots, the first
/// and the last date below. A chart of one line of results has a pale area under it (D-628). Time runs from left to
/// right in every language.
struct TrendChart: View {
    let data: TrendData
    var height: CGFloat = 112
    /// What VoiceOver calls the chart.
    let title: String
    var identifier = "chart"

    @State private var selected: Int?

    private var tickTexts: [String] {
        data.ticks.map { $0 >= 1_000 ? ProgressFormat.grouped($0) : Formatting.number($0, maxDecimals: 2) }
    }

    private var gutter: CGFloat {
        max(44, CGFloat(tickTexts.map(\.count).max() ?? 0) * 8 + 20)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: callout ?? " ")
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("\(identifier).callout")
                .accessibilityHidden(callout == nil)
            GeometryReader { geometry in
                plot(size: geometry.size)
            }
            .frame(height: height)
            dateLabels
                .padding(.trailing, gutter - 12)
        }
        .environment(\.layoutDirection, .leftToRight)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onChange(of: data.points) { selected = nil }
    }

    private var callout: String? {
        data.points.first { $0.id == selected }?.callout
    }

    @ViewBuilder
    private var dateLabels: some View {
        if data.labels.count == 1 {
            label(data.labels[0]).frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 4) {
                ForEach(Array(data.labels.enumerated()), id: \.offset) { index, text in
                    if index > 0 { Spacer(minLength: 0) }
                    label(text)
                }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text)
            .typeStyle(.small)
            .foregroundStyle(Theme.sub)
            .lineLimit(1)
            .fixedSize()
    }

    private func plot(size: CGSize) -> some View {
        let width = max(size.width - gutter, 1)
        let low = data.ticks.first ?? 0
        let high = data.ticks.last ?? 1
        let span = max(data.dates.upperBound.timeIntervalSince(data.dates.lowerBound), 1)
        let x: (Date) -> CGFloat = { date in
            8 + (width - 20) * CGFloat(date.timeIntervalSince(data.dates.lowerBound) / span)
        }
        let y: (Double) -> CGFloat = { value in
            8 + (size.height - 16) * CGFloat(1 - (value - low) / max(high - low, 0.0001))
        }
        let line = data.line ?? [data.points.map { (date: $0.date, value: $0.value) }]
        return ZStack(alignment: .topLeading) {
            ForEach(Array(data.ticks.enumerated()), id: \.offset) { index, tick in
                Rectangle()
                    .fill(Theme.line)
                    .frame(width: width, height: 1)
                    .position(x: width / 2, y: y(tick))
                Text(verbatim: tickTexts[index])
                    .typeStyle(.small)
                    .foregroundStyle(Theme.sub)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: gutter, alignment: .trailing)
                    .position(x: size.width - gutter / 2, y: y(tick))
            }
            if let band = data.band {
                let top = y(min(band.upperBound, high)), bottom = y(max(band.lowerBound, low))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(WorkoutColors.plain.disc)
                    .frame(width: width, height: max(bottom - top, 22))
                    .overlay(alignment: .leading) {
                        if let text = data.bandText {
                            Text(verbatim: text)
                                .typeStyle(.small)
                                .fontWeight(.medium)
                                .foregroundStyle(WorkoutColors.plain.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, 10)
                        }
                    }
                    .position(x: width / 2, y: (top + bottom) / 2)
            }
            // One line of results stands on a pale area, down to the lowest gridline (D-628). A chart with an average
            // or a goal band has none: the area would hide what it is compared with.
            if data.line == nil, data.band == nil, let first = data.points.first, let last = data.points.last {
                Path { path in
                    path.move(to: CGPoint(x: x(first.date), y: y(low)))
                    for point in data.points {
                        path.addLine(to: CGPoint(x: x(point.date), y: y(point.value)))
                    }
                    path.addLine(to: CGPoint(x: x(last.date), y: y(low)))
                    path.closeSubpath()
                }
                .fill(WorkoutColors.plain.tint)
            }
            ForEach(data.points.filter { $0.dot == .grey || $0.dot == .greyHollow }) { point in
                dot(point, isSelected: point.id == selected)
                    .position(x: x(point.date), y: y(point.value))
            }
            Path { path in
                for piece in line where !piece.isEmpty {
                    path.move(to: CGPoint(x: x(piece[0].date), y: y(piece[0].value)))
                    for next in piece.dropFirst() {
                        path.addLine(to: CGPoint(x: x(next.date), y: y(next.value)))
                    }
                }
            }
            .stroke(WorkoutColors.plain.edge, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            ForEach(data.points.filter { $0.dot == .hollow || $0.dot == .last }) { point in
                dot(point, isSelected: point.id == selected)
                    .position(x: x(point.date), y: y(point.value))
            }
            if data.line != nil, let end = line.last?.last {
                Circle()
                    .fill(WorkoutColors.plain.edge)
                    .frame(width: 11, height: 11)
                    .position(x: x(end.date), y: y(end.value))
            }
        }
        .contentShape(.rect)
        .onTapGesture { location in select(at: location.x, x: x) }
        .gesture(HoldAndDrag { location in select(at: location.x, x: x) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: data.points.last?.spoken ?? Formatting.blank))
        .accessibilityChartDescriptor(TrendDescriptor(data: data, title: title))
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func dot(_ point: TrendData.Point, isSelected: Bool) -> some View {
        let size: CGFloat = isSelected ? 12 : point.dot == .last ? 11 : point.dot == .hollow ? 8 : 7
        switch point.dot {
        case .hollow, .last:
            Circle()
                .fill(point.dot == .last || isSelected ? WorkoutColors.plain.edge : Theme.page)
                .overlay(Circle().strokeBorder(WorkoutColors.plain.edge, lineWidth: 2))
                .frame(width: size, height: size)
        case .grey:
            Circle().fill(isSelected ? Theme.ink : Theme.faint).frame(width: size, height: size)
        case .greyHollow:
            Circle()
                .strokeBorder(isSelected ? Theme.ink : Theme.faint, lineWidth: 1.5)
                .frame(width: size + 1, height: size + 1)
        }
    }

    private func select(at position: CGFloat, x: (Date) -> CGFloat) {
        selected = data.points.min { abs(x($0.date) - position) < abs(x($1.date) - position) }?.id
    }
}

/// The place of a chart before there is anything to show: its gridlines and an open dot where the first value will stand.
/// It names no number, so nothing is invented.
struct EmptyChartFrame: View {
    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .trailing) {
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { index in
                        Rectangle().fill(Theme.line).frame(height: 1)
                        if index < 3 { Spacer(minLength: 0) }
                    }
                }
                Circle()
                    .fill(Theme.page)
                    .overlay(Circle().strokeBorder(WorkoutColors.plain.edge, lineWidth: 2.5))
                    .frame(width: 14, height: 14)
                    .background(Circle().fill(WorkoutColors.plain.disc).frame(width: 34, height: 34))
                    .padding(.trailing, Theme.Spacing.l)
            }
            .frame(height: 150)
            Text("Today", comment: "The current day")
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, Theme.Spacing.xs)
        }
        // Time runs from left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityHidden(true)
    }
}

private struct TrendDescriptor: AXChartDescriptorRepresentable {
    let data: TrendData
    let title: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let first = data.dates.lowerBound.timeIntervalSinceReferenceDate
        let last = max(data.dates.upperBound.timeIntervalSinceReferenceDate, first + 1)
        let low = data.ticks.first ?? 0
        let high = max(data.ticks.last ?? 1, low + 1)
        let x = AXNumericDataAxisDescriptor(
            title: String(localized: "Date", bundle: .appLanguage, comment: "Name of the date of something"),
            range: first...last,
            gridlinePositions: []
        ) { seconds in
            DateText.fullDay(Date(timeIntervalSinceReferenceDate: seconds))
        }
        let y = AXNumericDataAxisDescriptor(title: title, range: low...high, gridlinePositions: data.ticks) { value in
            Formatting.number(value, maxDecimals: 2)
        }
        let series = AXDataSeriesDescriptor(
            name: title,
            isContinuous: true,
            dataPoints: data.points.map {
                AXDataPoint(x: $0.date.timeIntervalSinceReferenceDate, y: $0.value, label: $0.spoken)
            }
        )
        return AXChartDescriptor(title: title, summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

/// Hold, then move: the selection follows the finger. This is UIKit's long press, which gives way to the
/// scroll view as soon as a finger moves before the hold is over.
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
