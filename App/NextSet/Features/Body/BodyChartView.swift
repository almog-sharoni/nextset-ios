import LiftCore
import LiftData
import SwiftUI

/// The data of the weight chart and of the waist chart for ``TrendChart``.
enum BodyChartView {
    /// The weigh-ins as dots, the seven-day average as the line, the goal as a band. The time axis ends today: the
    /// date of the goal is text, not a place on the axis.
    static func weight(
        _ snapshot: BodySnapshot, range: BodyChartRange, unit: WeightUnit, now: Date, calendar: Calendar = .current
    ) -> TrendData? {
        let model = BodyChartModel.make(
            series: snapshot.series, summary: snapshot.summary, goal: nil,
            range: range, unit: unit, calendar: calendar
        )
        guard !model.points.isEmpty else { return nil }
        let points = model.points.enumerated().map { index, point in
            let number = unit.measure(Formatting.number(point.value, maxDecimals: 1))
            var callout = "\(ShortDate.day(point.date, now: now)) · \(number)"
            if let average = point.average {
                let value = LTR.isolate(Formatting.number(average, maxDecimals: 1))
                callout += " · " + String(localized: "average \(value)", bundle: .appLanguage, comment: "Weight chart: the 7-day average of a day")
            }
            return TrendData.Point(
                id: index, date: point.date, value: point.value,
                dot: point.isApproximate ? .greyHollow : .grey,
                callout: callout, spoken: "\(DateText.fullDay(point.date)), \(spoken(point, unit: unit))"
            )
        }
        var line: [[(date: Date, value: Double)]] = []
        var segment: Int?
        for average in model.averages {
            if average.segment != segment {
                line.append([])
                segment = average.segment
            }
            line[line.count - 1].append((date: average.date, value: average.value))
        }
        let today = snapshot.summary.today.startDate(in: calendar)
        let first = model.points[0].date
        let start = min(first, today.addingTimeInterval(-86_400 * 13))
        let end = max(today, model.points[model.points.count - 1].date)
        let middle = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        var data = TrendData(
            points: points, dates: start...end,
            ticks: TrendData.wholeTicks(
                for: model.points.map(\.value) + model.averages.map(\.value)
                    + (model.goalBand.map { [$0.lowerBound, $0.upperBound] } ?? [])
            ),
            labels: [start, middle, end].map { ShortDate.axis($0) }
        )
        data.line = line
        data.band = model.goalBand
        data.bandText = goalText(snapshot, unit: unit, now: now, calendar: calendar)
        return data
    }

    /// "Goal 77–79 kg by Jul 12".
    static func goalText(
        _ snapshot: BodySnapshot, unit: WeightUnit, now: Date, calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String? {
        guard snapshot.summary.goalMinKg != nil, snapshot.summary.goalMaxKg != nil else { return nil }
        let range = BodyText.goalRange(minKg: snapshot.summary.goalMinKg, maxKg: snapshot.summary.goalMaxKg, unit: unit, language: language)
        guard let target = snapshot.goal?.targetDate else {
            return String(localized: "Goal \(range)", bundle: language.bundle)
        }
        let date = DateText.day(target, relativeTo: now, calendar: calendar, language: language)
        return String(localized: "Goal \(range) by \(date)", bundle: language.bundle)
    }

    static func waist(_ waists: [BodyMeasurementRecord], now: Date) -> TrendData? {
        let ordered = waists.sorted { $0.date < $1.date }
        let points = ordered.map {
            ProgressChartPoint(
                id: $0.id, date: $0.date, value: $0.value, kilograms: $0.value,
                repsAtTopWeight: nil, isDeload: false, segment: 0
            )
        }
        return TrendData.line(points, unit: BodyText.centimetreSymbol(), now: now)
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
