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

/// Two or three choices in a capsule, the chosen one on a light pill (docs/DESIGN.md 4.1).
struct SegmentBar<Value: Hashable>: View {
    let choices: [(value: Value, title: String, identifier: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.value) { choice in
                Button {
                    selection = choice.value
                } label: {
                    Text(verbatim: choice.title)
                        .typeStyle(.body)
                        .foregroundStyle(choice.value == selection ? Theme.ink : Theme.sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(choice.value == selection ? Theme.chosenSegment : .clear, in: Capsule())
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
                .accessibilityIdentifier(choice.identifier)
            }
        }
        .padding(2)
        .background(Theme.soft, in: Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
            let value = LTR.isolate("\(ProgressFormat.number(point.value, metric: point.value >= 1_000 ? .volume : .topWeight)) \(unit)")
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
