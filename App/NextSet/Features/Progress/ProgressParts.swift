import LiftCore
import SwiftUI

/// A date as short as a chart and a list need it: "Mar 8", "8 במרץ"; with the year when it is not this one.
enum ShortDate {
    static func day(_ date: Date, now: Date, language: DisplayLanguage = .app) -> String {
        DateText.day(date, relativeTo: now, language: language)
    }

    /// "Today", "Mar 8".
    static func relative(_ date: Date, now: Date, language: DisplayLanguage = .app) -> String {
        Calendar.current.isDate(date, inSameDayAs: now)
            ? DateText.relativeDay(date, now: now, language: language)
            : day(date, now: now, language: language)
    }

    /// "January", "January 2025".
    static func month(_ date: Date, now: Date, language: DisplayLanguage = .app) -> String {
        var style = Date.FormatStyle(locale: language.locale).month(.wide)
        if Calendar.current.component(.year, from: date) != Calendar.current.component(.year, from: now) {
            style = style.year()
        }
        return date.formatted(style)
    }
}

/// How a weight is counted, where a bare number could mean two things: "per hand" may be 20 or 40 kg. `nil` for a
/// total weight, and for help, which the words beside it already name.
enum WeightCaption {
    static func text(_ loadType: LoadType, language: DisplayLanguage = .app) -> String? {
        switch loadType {
        case .perHand, .perLeg, .platesOnly: loadType.shortCaption(in: language)
        case .total, .assistance: nil
        }
    }
}

/// Two or three choices in a capsule, the chosen one on a light pill (docs/DESIGN.md 4.1). The titles keep their size:
/// one that does not fit wraps, and at accessibility text sizes the choices stand below each other.
struct SegmentBar<Value: Hashable>: View {
    let choices: [(value: Value, title: String, identifier: String)]
    @Binding var selection: Value

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return layout {
            ForEach(choices, id: \.value) { choice in
                Button {
                    selection = choice.value
                } label: {
                    Text(verbatim: choice.title)
                        .typeStyle(.body)
                        .foregroundStyle(choice.value == selection ? Theme.ink : Theme.sub)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: stacked ? nil : .infinity)
                        .background(choice.value == selection ? Theme.chosenSegment : .clear, in: shape)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
                .accessibilityIdentifier(choice.identifier)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(2)
        .background(Theme.soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

extension ShortDate {
    /// Under a chart: "Jan 18", "18.1".
    static func axis(_ date: Date, language: DisplayLanguage = .app) -> String {
        let style = Date.FormatStyle(locale: language.locale).day()
        return date.formatted(language == .hebrew ? style.month(.defaultDigits) : style.month(.abbreviated))
    }
}

extension TrendData {
    /// One line through the values of one exercise, at their real dates.
    static func line(_ points: [ProgressChartPoint], unit: String, now: Date) -> TrendData? {
        guard let first = points.first?.date, let last = points.last?.date else { return nil }
        let dates = first < last ? first...last : first.addingTimeInterval(-86_400)...first.addingTimeInterval(86_400)
        let items = points.enumerated().map { index, point in
            let value = LTR.measure(ProgressFormat.number(point.value, metric: point.value >= 1_000 ? .volume : .topWeight), unit: unit)
            let day = ShortDate.day(point.date, now: now)
            return Point(
                id: index, date: point.date, value: point.value, dot: index == points.count - 1 ? .last : .hollow,
                callout: "\(day) · \(value)", spoken: "\(DateText.fullDay(point.date)), \(value)"
            )
        }
        let labels = first < last ? [ShortDate.axis(first), ShortDate.axis(last)] : [ShortDate.axis(first)]
        return TrendData(points: items, dates: dates, ticks: ticks(for: points.map(\.value)), labels: labels)
    }
}
