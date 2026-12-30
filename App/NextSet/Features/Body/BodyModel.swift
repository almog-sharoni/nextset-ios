import Foundation
import LiftCore
import LiftData

/// Everything the Body tab shows, read once from the store (docs/DESIGN.md 4.5). The numbers of the
/// trend come from LiftCore `Trend`; nothing is computed a second time here.
struct BodySnapshot: Equatable {
    /// Every weigh-in, newest first.
    var weights: [BodyMeasurementRecord]
    /// Every waist measurement, newest first.
    var waists: [BodyMeasurementRecord]
    /// The goal, if one is set.
    var goal: GoalRecord?
    /// Seven-day average, weekly rate, needed rate and judgement.
    var summary: WeightTrendSummary
    /// The latest waist value, its change and whether the weekly measurement is due.
    var waist: WaistSummary
    /// One point per calendar day from the first weigh-in through today: the chart.
    var series: [WeightTrendPoint]

    /// The most recent weigh-in: where the log sheet starts from.
    var lastWeight: BodyMeasurementRecord? { weights.first }
    /// The most recent waist measurement.
    var lastWaist: BodyMeasurementRecord? { waists.first }

    /// Builds the snapshot from records.
    /// - Parameters:
    ///   - measurements: All body measurements, in any order.
    ///   - goal: The goal, if one is set.
    ///   - now: The current time (`services.now()`).
    ///   - calendar: The calendar that decides which day a measurement belongs to.
    static func make(
        measurements: [BodyMeasurementRecord],
        goal: GoalRecord?,
        now: Date,
        calendar: Calendar
    ) -> BodySnapshot {
        func newestFirst(_ kind: MeasurementKind) -> [BodyMeasurementRecord] {
            measurements
                .filter { $0.kind == kind }
                .sorted { lhs, rhs in
                    lhs.date != rhs.date ? lhs.date > rhs.date : lhs.id.uuidString > rhs.id.uuidString
                }
        }
        return BodySnapshot(
            weights: newestFirst(.weight),
            waists: newestFirst(.waist),
            goal: goal,
            summary: Trend.weightSummary(measurements: measurements, goal: goal, now: now, calendar: calendar),
            waist: Trend.waistSummary(measurements: measurements, now: now, calendar: calendar),
            series: Trend.rollingAverages(measurements, now: now, calendar: calendar)
        )
    }

    /// Reads the snapshot from the store.
    @MainActor
    static func load(from store: BodyStore, now: Date, calendar: Calendar) throws(StoreError) -> BodySnapshot {
        make(
            measurements: try store.measurements(),
            goal: try store.goal(),
            now: now,
            calendar: calendar
        )
    }
}

// MARK: - Chart

/// How far back the weight chart looks.
enum BodyChartRange: String, CaseIterable, Identifiable, Sendable {
    case month
    case threeMonths
    case sixMonths
    case all

    var id: String { rawValue }

    /// The number of days before today the chart starts at; `nil` for everything.
    var days: Int? {
        switch self {
        case .month: 30
        case .threeMonths: 91
        case .sixMonths: 182
        case .all: nil
        }
    }
}

/// The weight chart as plain values in the display unit: what is drawn, and nothing that was not
/// measured. Days without a weigh-in have no point; the average line is the seven-day average of
/// LiftCore and breaks where there is none.
struct BodyChartModel: Equatable {
    /// The value of one day with at least one weigh-in.
    struct Point: Identifiable, Equatable {
        let day: DayKey
        /// The start of the day: the x position.
        let date: Date
        /// The day's value in the display unit (the mean of that day's weigh-ins).
        let value: Double
        /// Whether one of the day's weigh-ins is marked approximate.
        let isApproximate: Bool
        /// The seven-day average ending that day, in the display unit.
        let average: Double?

        var id: DayKey { day }
    }

    /// The seven-day average ending on one day.
    struct Average: Identifiable, Equatable {
        let day: DayKey
        let date: Date
        /// In the display unit.
        let value: Double
        /// Days that follow each other without a gap share a number: one stretch of the line.
        let segment: Int

        var id: DayKey { day }
    }

    /// The least number of days the x axis spans, so that a first weigh-in is not a lone dot on an
    /// axis of one day.
    static let minimumDays = 14
    /// The least height of the y axis, in the display unit.
    static let minimumSpan = 2.0

    var points: [Point]
    var averages: [Average]
    /// The goal range in the display unit; a single target weight is a range of zero height.
    var goalBand: ClosedRange<Double>?
    /// The goal date, when it lies inside the x axis.
    var goalDate: Date?
    var xDomain: ClosedRange<Date>
    var yDomain: ClosedRange<Double>

    /// Whether a day with an approximate weigh-in is drawn (the legend then explains the hollow point).
    var hasApproximatePoints: Bool { points.contains(where: \.isApproximate) }

    /// The point nearest to a date: what a touch on the chart selects.
    func point(nearest date: Date) -> Point? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }

    /// The point of a day, if that day has a weigh-in in the chart.
    func point(on day: DayKey?) -> Point? {
        guard let day else { return nil }
        return points.first { $0.day == day }
    }

    /// Builds the chart.
    ///
    /// The x axis starts `range` before today, or at the first weigh-in when that is later, and ends
    /// today. It runs on to the goal date when that date is ahead and no further away than the range
    /// looks back (always for `all`), so the rule of the goal date is in view without squeezing the
    /// weigh-ins into a corner. The y axis fits the drawn values and the goal range.
    /// - Parameters:
    ///   - series: `Trend.rollingAverages`: one point per calendar day.
    ///   - summary: The current trend (today and the goal range).
    ///   - goal: The goal, for its date.
    ///   - range: How far back to look.
    ///   - unit: The display unit.
    ///   - calendar: The calendar that decides where a day starts.
    static func make(
        series: [WeightTrendPoint],
        summary: WeightTrendSummary,
        goal: GoalRecord?,
        range: BodyChartRange,
        unit: WeightUnit,
        calendar: Calendar
    ) -> BodyChartModel {
        let today = summary.today
        let lastDay = max(today, series.last?.day ?? today)
        let firstDataDay = series.first?.day ?? today
        var firstDay = range.days.map { max(today.adding(days: -$0), firstDataDay) } ?? firstDataDay
        if firstDay > lastDay {
            firstDay = lastDay
        }

        var endDay = lastDay
        var goalDay: DayKey?
        if let targetDate = goal?.targetDate {
            let target = DayKey(targetDate, calendar: calendar)
            let daysAhead = today.days(to: target)
            let reach = range.days ?? Int.max
            if daysAhead > 0, daysAhead <= reach {
                goalDay = target
                endDay = max(endDay, target)
            } else if target >= firstDay, target <= lastDay {
                // A goal date that has passed but is still inside the period stays visible.
                goalDay = target
            }
        }
        if firstDay.days(to: endDay) < minimumDays - 1 {
            firstDay = endDay.adding(days: -(minimumDays - 1))
        }

        func display(_ kilograms: Double) -> Double {
            Units.convert(kilograms, from: .kg, to: unit)
        }

        var points: [Point] = []
        var averages: [Average] = []
        var segment = 0
        var previousAverageDay: DayKey?
        for entry in series where entry.day >= firstDay && entry.day <= endDay {
            let date = entry.day.startDate(in: calendar)
            let average = entry.averageKg.map(display)
            if let daily = entry.daily {
                points.append(
                    Point(
                        day: entry.day,
                        date: date,
                        value: display(daily.valueKg),
                        isApproximate: daily.isApproximate,
                        average: average
                    )
                )
            }
            if let average {
                if let previousAverageDay, previousAverageDay.days(to: entry.day) > 1 {
                    segment += 1
                }
                averages.append(Average(day: entry.day, date: date, value: average, segment: segment))
                previousAverageDay = entry.day
            }
        }

        var band: ClosedRange<Double>?
        if let low = summary.goalMinKg, let high = summary.goalMaxKg {
            band = display(low)...display(high)
        }

        // One day of air on both sides keeps the first and the last point clear of the edges.
        let xDomain = firstDay.adding(days: -1).startDate(in: calendar)...endDay.adding(days: 1).startDate(in: calendar)

        var values = points.map(\.value) + averages.map(\.value)
        if let band {
            values += [band.lowerBound, band.upperBound]
        }
        if values.isEmpty {
            // Nothing in this period: keep the axis where the weigh-ins are.
            values = series.compactMap { $0.valueKg.map(display) }
        }
        return BodyChartModel(
            points: points,
            averages: averages,
            goalBand: band,
            goalDate: goalDay.map { $0.startDate(in: calendar) },
            xDomain: xDomain,
            yDomain: yDomain(for: values)
        )
    }

    /// The days the time axis names: at most three, none so close to the right edge that its label,
    /// which starts at the day, would be cut off.
    static func axisDates(in domain: ClosedRange<Date>, calendar: Calendar) -> [Date] {
        let span = max(calendar.dateComponents([.day], from: domain.lowerBound, to: domain.upperBound).day ?? 0, 1)
        let step = max(Int((Double(span) * 0.3).rounded()), 1)
        return stride(from: 1, through: max(Int(Double(span) * 0.75), 1), by: step).compactMap {
            calendar.date(byAdding: .day, value: $0, to: domain.lowerBound)
        }
    }

    /// A y axis that holds every value with some air, on half units, at least ``minimumSpan`` high.
    static func yDomain(for values: [Double]) -> ClosedRange<Double> {
        let finite = values.filter(\.isFinite)
        guard var low = finite.min(), var high = finite.max() else { return 0...minimumSpan }
        let padding = max((high - low) * 0.12, 0.3)
        low -= padding
        high += padding
        if high - low < minimumSpan {
            let middle = (high + low) / 2
            low = middle - minimumSpan / 2
            high = middle + minimumSpan / 2
        }
        // The small allowance keeps 81.99999999 from becoming 81.5.
        low = max(0, (low * 2 + 1e-6).rounded(.down) / 2)
        high = (high * 2 - 1e-6).rounded(.up) / 2
        return low...max(high, low + minimumSpan)
    }
}
