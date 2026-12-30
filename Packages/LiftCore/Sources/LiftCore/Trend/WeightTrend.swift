import Foundation

// Trend: body-weight averages, weekly rate, needed rate and judgement (ARCHITECTURE 3.2).
//
// How the numbers are made (SPEC: "Judge the trend on averages, never on one weigh-in"):
//
// 1. Day value. Weigh-ins are grouped by local calendar day (`DayKey`). Several weigh-ins on one day
//    are averaged first, so a day never counts more than once.
// 2. Seven-day average at day D = the mean of the day values of the 7 calendar days D-6 … D that have
//    a weigh-in. Days without a weigh-in are left out; no value is carried forward or interpolated.
//    With no weigh-in in those 7 days there is no average (`nil`).
// 3. Current weekly rate = (average of the 7 days ending today) - (average of the 7 days before
//    that), divided by the time between the two averages, in kg per week. The time between them is
//    the distance between the mean day of the weigh-in days of each window: 7 days when both weeks
//    are weighed evenly, less when the weigh-ins sit close to the border between the windows, more
//    when they sit at the far ends. Without this division an exactly steady loss would read as
//    slower or faster depending only on which days were weighed. The rate needs at least
//    `Trend.minimumDaysPerWindow` (2) days with a weigh-in in *each* of the two windows; otherwise
//    it is `nil`. A raw weigh-in is never compared with another raw weigh-in.
// 4. Needed weekly rate = (nearest edge of the goal range - current average) / (weeks until the goal
//    date). It is `0` inside the range and `nil` without a usable current average (at least
//    `Trend.minimumDaysPerWindow` days with a weigh-in in the last 7 days: no goal number is derived
//    from a single weigh-in), a goal range or a goal date in the future.
// 5. Approximate weigh-ins are used like any other value. Every result says how many of the
//    weigh-ins it used were approximate.
//
// 6. A weigh-in that is not a positive finite number (0, negative, NaN) is not a body weight and is
//    left out everywhere.
//
// "Today" is the local day of `now`. Weigh-ins dated after today never enter the current numbers.

// MARK: - Values

/// The body weight of one calendar day: the mean of that day's weigh-ins.
public struct DailyWeight: Hashable, Sendable, Identifiable {
    /// The local day.
    public var day: DayKey
    /// The mean of the day's weigh-ins, in kg.
    public var valueKg: Double
    /// How many weigh-ins the day has.
    public var measurementCount: Int
    /// How many of them are marked approximate.
    public var approximateCount: Int

    /// The day.
    public var id: DayKey { day }

    /// `true` when at least one of the day's weigh-ins is approximate.
    public var isApproximate: Bool { approximateCount > 0 }

    /// Creates a day value.
    public init(day: DayKey, valueKg: Double, measurementCount: Int, approximateCount: Int) {
        self.day = day
        self.valueKg = valueKg
        self.measurementCount = measurementCount
        self.approximateCount = approximateCount
    }
}

/// The average body weight over a window of calendar days.
public struct WeightWindow: Hashable, Sendable {
    /// The last day of the window.
    public var lastDay: DayKey
    /// The length of the window in calendar days (7 for the app's averages).
    public var lengthInDays: Int
    /// The mean of the day values in the window, in kg; `nil` when no day of the window has a
    /// weigh-in.
    public var averageKg: Double?
    /// How many days of the window have a weigh-in.
    public var daysWithData: Int
    /// How many weigh-ins the window holds.
    public var measurementCount: Int
    /// How many of them are marked approximate.
    public var approximateCount: Int

    /// The first day of the window.
    public var firstDay: DayKey { lastDay.adding(days: -(lengthInDays - 1)) }

    /// Creates a window average.
    public init(
        lastDay: DayKey,
        lengthInDays: Int,
        averageKg: Double?,
        daysWithData: Int,
        measurementCount: Int,
        approximateCount: Int
    ) {
        self.lastDay = lastDay
        self.lengthInDays = lengthInDays
        self.averageKg = averageKg
        self.daysWithData = daysWithData
        self.measurementCount = measurementCount
        self.approximateCount = approximateCount
    }
}

/// One day of the body-weight chart: the day's own value and the seven-day average ending that day.
public struct WeightTrendPoint: Hashable, Sendable, Identifiable {
    /// The local day.
    public var day: DayKey
    /// The day's own value; `nil` on a day without a weigh-in.
    public var daily: DailyWeight?
    /// The seven-day average ending on ``day``.
    public var window: WeightWindow

    /// The day.
    public var id: DayKey { day }

    /// The day's own value in kg; `nil` on a day without a weigh-in.
    public var valueKg: Double? { daily?.valueKg }

    /// The seven-day average ending on this day, in kg; `nil` when the 7 days hold no weigh-in.
    public var averageKg: Double? { window.averageKg }

    /// Creates a chart point.
    public init(day: DayKey, daily: DailyWeight?, window: WeightWindow) {
        self.day = day
        self.daily = daily
        self.window = window
    }
}

// MARK: - Judgement

/// How the current weekly rate compares with the rate needed to reach the goal range by the goal
/// date. Always derived from seven-day averages.
public enum TrendJudgement: String, Codable, CaseIterable, Hashable, Sendable {
    /// The current rate is within the tolerance of the needed rate.
    case onTrack
    /// The weight moves towards the goal faster than needed.
    case fasterThanNeeded
    /// The weight moves towards the goal slower than needed, stands still or moves away from it.
    case slowerThanNeeded
    /// The current seven-day average is inside the goal range.
    case inRange
    /// There is not enough to judge on; ``WeightTrendSummary/insufficiency`` says what is missing.
    case insufficientData
}

/// What is missing when the judgement is ``TrendJudgement/insufficientData``.
public enum TrendInsufficiency: String, Codable, CaseIterable, Hashable, Sendable {
    /// No weigh-in in the 7 days ending today.
    case noRecentWeighIns
    /// Fewer than ``Trend/minimumDaysPerWindow`` days with a weigh-in in the last 7 days or in the
    /// 7 days before. A single weigh-in is never judged.
    case tooFewWeighIns
    /// The goal has no target weight.
    case noGoal
    /// The goal has a target weight but no target date, so there is no needed rate.
    case noTargetDate
    /// The target date is today or in the past, so there is no needed rate.
    case targetDatePassed
}

/// The current state of the body-weight trend.
public struct WeightTrendSummary: Hashable, Sendable {
    /// Today's local day.
    public var today: DayKey
    /// The 7 days ending today.
    public var current: WeightWindow
    /// The 7 days before ``current``.
    public var previous: WeightWindow
    /// The current weekly rate in kg per week (negative = losing): ``current`` average minus
    /// ``previous`` average, divided by the weeks between the two averages (the distance between
    /// the mean weigh-in day of each window; exactly one week when both are weighed evenly). `nil`
    /// unless both windows have at least ``Trend/minimumDaysPerWindow`` days with a weigh-in.
    public var weeklyRateKg: Double?
    /// The lower end of the goal range in kg; `nil` without a target weight. When the goal sets
    /// only one end, both ends are that value.
    public var goalMinKg: Double?
    /// The upper end of the goal range in kg; `nil` without a target weight.
    public var goalMaxKg: Double?
    /// The signed distance from the current average to the nearest edge of the goal range, in kg
    /// (negative = weight to lose, `0` inside the range). `nil` without a goal range, and `nil`
    /// unless the last 7 days have at least ``Trend/minimumDaysPerWindow`` days with a weigh-in: a
    /// distance to the goal is never derived from a single weigh-in.
    public var kgToGoal: Double?
    /// Calendar days from today to the goal date (negative when it has passed); `nil` without one.
    public var daysToTargetDate: Int?
    /// The weekly rate needed to reach the goal range by the goal date, in kg per week (negative =
    /// lose). `0` inside the range. `nil` without ``kgToGoal`` (see there), or without a goal date
    /// after today.
    public var neededWeeklyRateKg: Double?
    /// The judgement.
    public var judgement: TrendJudgement
    /// What is missing when ``judgement`` is ``TrendJudgement/insufficientData``; otherwise `nil`.
    public var insufficiency: TrendInsufficiency?
    /// The most recent day, up to today, that has a weigh-in.
    public var lastWeighInDay: DayKey?

    /// The current seven-day average in kg; `nil` without a weigh-in in the last 7 days.
    public var currentAverageKg: Double? { current.averageKg }

    /// How many weigh-ins the two windows hold together.
    public var measurementsUsed: Int { current.measurementCount + previous.measurementCount }

    /// How many of the weigh-ins used are marked approximate. Show a hint when this is not `0`.
    public var approximateMeasurementsUsed: Int { current.approximateCount + previous.approximateCount }

    /// Calendar days since the last weigh-in (`0` = today); `nil` without one.
    public var daysSinceLastWeighIn: Int? { lastWeighInDay.map { $0.days(to: today) } }

    /// Creates a summary. Normally produced by ``Trend/weightSummary(measurements:goal:now:calendar:)``.
    public init(
        today: DayKey,
        current: WeightWindow,
        previous: WeightWindow,
        weeklyRateKg: Double?,
        goalMinKg: Double?,
        goalMaxKg: Double?,
        kgToGoal: Double?,
        daysToTargetDate: Int?,
        neededWeeklyRateKg: Double?,
        judgement: TrendJudgement,
        insufficiency: TrendInsufficiency?,
        lastWeighInDay: DayKey?
    ) {
        self.today = today
        self.current = current
        self.previous = previous
        self.weeklyRateKg = weeklyRateKg
        self.goalMinKg = goalMinKg
        self.goalMaxKg = goalMaxKg
        self.kgToGoal = kgToGoal
        self.daysToTargetDate = daysToTargetDate
        self.neededWeeklyRateKg = neededWeeklyRateKg
        self.judgement = judgement
        self.insufficiency = insufficiency
        self.lastWeighInDay = lastWeighInDay
    }
}

// MARK: - Trend

/// Body-weight and waist trend calculations. All functions are pure: they take `now` and `calendar`
/// and never read the clock. See the top of this file for the method.
public enum Trend {
    /// The length of the averaging window in calendar days.
    public static let windowDays = 7

    /// The least number of days with a weigh-in a seven-day window needs before it is used for the
    /// weekly rate or the judgement. With 2, a single weigh-in can never decide anything.
    public static let minimumDaysPerWindow = 2

    /// The current rate is "on track" when it is within this fraction of the needed rate …
    public static let onTrackToleranceFraction = 0.25

    /// … and the tolerance is never tighter than this many kg per week.
    public static let onTrackMinimumToleranceKg = 0.1

    // MARK: Day values and averages

    /// The body weight per calendar day, oldest first: the mean of each day's weigh-ins.
    ///
    /// Only measurements of kind ``MeasurementKind/weight`` with a positive, finite value are read
    /// (a weigh-in of 0 kg or less is not a body weight). The day of a weigh-in is the local day of
    /// its `date` in the time zone of `calendar`.
    public static func dailyWeights(_ measurements: [BodyMeasurementRecord], calendar: Calendar) -> [DailyWeight] {
        let gregorian = DayKey.gregorian(matching: calendar)
        var groups: [DayKey: (sum: Double, count: Int, approximate: Int)] = [:]
        for measurement in sortedByDate(measurements)
        where measurement.kind == .weight && measurement.value.isFinite && measurement.value > 0 {
            let day = DayKey(measurement.date, gregorian: gregorian)
            var group = groups[day] ?? (0, 0, 0)
            group.sum += measurement.value
            group.count += 1
            group.approximate += measurement.isApproximate ? 1 : 0
            groups[day] = group
        }
        return groups
            .map { day, group in
                DailyWeight(
                    day: day,
                    valueKg: group.sum / Double(group.count),
                    measurementCount: group.count,
                    approximateCount: group.approximate
                )
            }
            .sorted { $0.day < $1.day }
    }

    /// The average of the day values in the ``windowDays`` calendar days ending on `day`.
    /// - Parameters:
    ///   - day: The last day of the window.
    ///   - dailyWeights: Day values from ``dailyWeights(_:calendar:)``, in any order.
    public static func window(endingOn day: DayKey, dailyWeights: [DailyWeight]) -> WeightWindow {
        let firstDay = day.adding(days: -(windowDays - 1))
        let values = dailyWeights.filter { firstDay <= $0.day && $0.day <= day }.sorted { $0.day < $1.day }
        return window(lastDay: day, values: values)
    }

    /// The chart series: one point per calendar day from `firstDay` through `lastDay`, each with the
    /// day's own value (if any) and the seven-day average ending that day.
    ///
    /// Days without a weigh-in are part of the series (their ``WeightTrendPoint/valueKg`` is `nil`);
    /// the average is `nil` on days whose 7-day window holds no weigh-in. Returns an empty list when
    /// `lastDay` is before `firstDay`.
    /// - Parameters:
    ///   - dailyWeights: Day values from ``dailyWeights(_:calendar:)``, in any order.
    ///   - firstDay: The first day of the series.
    ///   - lastDay: The last day of the series.
    public static func rollingAverages(
        dailyWeights: [DailyWeight],
        from firstDay: DayKey,
        through lastDay: DayKey
    ) -> [WeightTrendPoint] {
        let count = firstDay.days(to: lastDay) + 1
        guard count > 0 else { return [] }
        let sorted = dailyWeights.sorted { $0.day < $1.day }
        var points: [WeightTrendPoint] = []
        points.reserveCapacity(count)
        var lower = 0
        var upper = 0
        for offset in 0..<count {
            let day = firstDay.adding(days: offset)
            let windowStart = day.adding(days: -(windowDays - 1))
            while upper < sorted.count, sorted[upper].day <= day { upper += 1 }
            while lower < upper, sorted[lower].day < windowStart { lower += 1 }
            let values = sorted[lower..<upper]
            let own = values.last.flatMap { $0.day == day ? $0 : nil }
            points.append(WeightTrendPoint(day: day, daily: own, window: window(lastDay: day, values: values)))
        }
        return points
    }

    /// The chart series for all weigh-ins: from the day of the first weigh-in through today, or
    /// through the last weigh-in when that is later than today. Empty without weigh-ins.
    /// - Parameters:
    ///   - measurements: All body measurements; only weights are read.
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func rollingAverages(
        _ measurements: [BodyMeasurementRecord],
        now: Date,
        calendar: Calendar
    ) -> [WeightTrendPoint] {
        let daily = dailyWeights(measurements, calendar: calendar)
        guard let first = daily.first, let last = daily.last else { return [] }
        let today = DayKey(now, calendar: calendar)
        return rollingAverages(dailyWeights: daily, from: first.day, through: max(today, last.day))
    }

    // MARK: Summary

    /// The current trend: seven-day average, weekly rate, needed rate and judgement.
    ///
    /// The judgement is decided in this order:
    /// 1. Fewer than ``minimumDaysPerWindow`` days with a weigh-in in the last 7 days →
    ///    ``TrendJudgement/insufficientData`` (a single weigh-in is never judged).
    /// 2. No target weight → `insufficientData`.
    /// 3. Current average inside the goal range → ``TrendJudgement/inRange``.
    /// 4. No goal date, or the goal date is not after today → `insufficientData`.
    /// 5. Fewer than ``minimumDaysPerWindow`` days with a weigh-in in the 7 days before → no rate →
    ///    `insufficientData`.
    /// 6. Otherwise the rate towards the goal is compared with the needed rate
    ///    (``judge(rate:needed:)``). Standing still or moving away from the goal is always
    ///    ``TrendJudgement/slowerThanNeeded``. Otherwise it is ``TrendJudgement/onTrack`` within a
    ///    tolerance of ``onTrackToleranceFraction`` of the needed rate (at least
    ///    ``onTrackMinimumToleranceKg`` kg per week), ``TrendJudgement/fasterThanNeeded`` above it
    ///    and `slowerThanNeeded` below it.
    ///
    /// The goal range is `targetMinKg … targetMaxKg`. When only one of them is set the range is that
    /// single weight; when they are the wrong way round they are swapped.
    /// - Parameters:
    ///   - measurements: All body measurements; only weights are read.
    ///   - goal: The goal, if one is set.
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func weightSummary(
        measurements: [BodyMeasurementRecord],
        goal: GoalRecord?,
        now: Date,
        calendar: Calendar
    ) -> WeightTrendSummary {
        let gregorian = DayKey.gregorian(matching: calendar)
        let today = DayKey(now, gregorian: gregorian)
        let daily = dailyWeights(measurements, calendar: gregorian)
        let current = window(endingOn: today, dailyWeights: daily)
        let previous = window(endingOn: today.adding(days: -windowDays), dailyWeights: daily)

        let currentIsUsable = current.daysWithData >= minimumDaysPerWindow
        let previousIsUsable = previous.daysWithData >= minimumDaysPerWindow
        var rate: Double?
        if currentIsUsable, previousIsUsable, let latest = current.averageKg, let before = previous.averageKg,
           let currentMeanDay = meanDaysAgo(of: current, dailyWeights: daily, today: today),
           let previousMeanDay = meanDaysAgo(of: previous, dailyWeights: daily, today: today) {
            // The windows do not overlap, so the two mean days are at least one day apart.
            let daysBetween = previousMeanDay - currentMeanDay
            rate = (latest - before) / daysBetween * Double(windowDays)
        }

        let range = goalRange(goal)
        var kgToGoal: Double?
        if currentIsUsable, let range, let average = current.averageKg {
            if average > range.upperBound {
                kgToGoal = range.upperBound - average
            } else if average < range.lowerBound {
                kgToGoal = range.lowerBound - average
            } else {
                kgToGoal = 0
            }
        }
        let daysToTarget = goal?.targetDate.map { today.days(to: DayKey($0, gregorian: gregorian)) }
        var needed: Double?
        if let kgToGoal {
            if kgToGoal == 0 {
                needed = 0
            } else if let daysToTarget, daysToTarget > 0 {
                needed = kgToGoal / (Double(daysToTarget) / 7)
            }
        }

        let judgement: TrendJudgement
        var insufficiency: TrendInsufficiency?
        if !currentIsUsable {
            judgement = .insufficientData
            insufficiency = current.daysWithData == 0 ? .noRecentWeighIns : .tooFewWeighIns
        } else if range == nil {
            judgement = .insufficientData
            insufficiency = .noGoal
        } else if kgToGoal == 0 {
            judgement = .inRange
        } else if daysToTarget == nil {
            judgement = .insufficientData
            insufficiency = .noTargetDate
        } else if needed == nil {
            judgement = .insufficientData
            insufficiency = .targetDatePassed
        } else if let rate, let needed {
            judgement = judge(rate: rate, needed: needed)
        } else {
            judgement = .insufficientData
            insufficiency = .tooFewWeighIns
        }

        return WeightTrendSummary(
            today: today,
            current: current,
            previous: previous,
            weeklyRateKg: rate,
            goalMinKg: range?.lowerBound,
            goalMaxKg: range?.upperBound,
            kgToGoal: kgToGoal,
            daysToTargetDate: daysToTarget,
            neededWeeklyRateKg: needed,
            judgement: judgement,
            insufficiency: insufficiency,
            lastWeighInDay: daily.last { $0.day <= today }?.day
        )
    }

    /// Compares a weekly rate with the needed weekly rate (both in kg per week, negative = losing).
    ///
    /// The direction is checked first: when a rate is needed (`needed` is not `0`) and the weight
    /// stands still or moves away from the goal, the result is always
    /// ``TrendJudgement/slowerThanNeeded``, however small the needed rate is. Otherwise the result
    /// is ``TrendJudgement/onTrack`` when the rate towards the goal is within
    /// `max(onTrackMinimumToleranceKg, onTrackToleranceFraction × |needed|)` of the needed rate,
    /// ``TrendJudgement/fasterThanNeeded`` above that band and `slowerThanNeeded` below it.
    ///
    /// With `needed == 0` (nothing left to do) there is no direction: a rate within the tolerance
    /// of `0` is `onTrack`, a gain above it `fasterThanNeeded`, a loss below it `slowerThanNeeded`.
    /// - Parameters:
    ///   - rate: The current weekly rate, from seven-day averages.
    ///   - needed: The needed weekly rate. Its sign is the direction of the goal.
    public static func judge(rate: Double, needed: Double) -> TrendJudgement {
        let neededSize = abs(needed)
        let towardsGoal = needed < 0 ? -rate : rate
        if neededSize > 0, towardsGoal <= 0 { return .slowerThanNeeded }
        let tolerance = max(onTrackMinimumToleranceKg, onTrackToleranceFraction * neededSize)
        if towardsGoal > neededSize + tolerance { return .fasterThanNeeded }
        if towardsGoal < neededSize - tolerance { return .slowerThanNeeded }
        return .onTrack
    }

    // MARK: Internals

    /// The goal range in kg, or `nil` when the goal sets no finite target weight.
    static func goalRange(_ goal: GoalRecord?) -> ClosedRange<Double>? {
        let minimum = goal?.targetMinKg.flatMap { $0.isFinite ? $0 : nil }
        let maximum = goal?.targetMaxKg.flatMap { $0.isFinite ? $0 : nil }
        switch (minimum, maximum) {
        case let (minimum?, maximum?): return min(minimum, maximum)...max(minimum, maximum)
        case let (value?, nil), let (nil, value?): return value...value
        case (nil, nil): return nil
        }
    }

    /// Oldest first; equal dates are ordered by id so that sums never depend on the input order.
    static func sortedByDate(_ measurements: [BodyMeasurementRecord]) -> [BodyMeasurementRecord] {
        measurements.sorted {
            $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date
        }
    }

    /// How many days before `today` the weigh-in days of a window lie on average; `nil` when the
    /// window has none.
    private static func meanDaysAgo(of window: WeightWindow, dailyWeights: [DailyWeight], today: DayKey) -> Double? {
        let firstDay = window.firstDay
        let days = dailyWeights.filter { firstDay <= $0.day && $0.day <= window.lastDay }
        guard !days.isEmpty else { return nil }
        return Double(days.reduce(0) { $0 + $1.day.days(to: today) }) / Double(days.count)
    }

    private static func window<Values: Collection>(lastDay: DayKey, values: Values) -> WeightWindow
    where Values.Element == DailyWeight {
        let days = values.count
        let sum = values.reduce(0) { $0 + $1.valueKg }
        return WeightWindow(
            lastDay: lastDay,
            lengthInDays: windowDays,
            averageKg: days == 0 ? nil : sum / Double(days),
            daysWithData: days,
            measurementCount: values.reduce(0) { $0 + $1.measurementCount },
            approximateCount: values.reduce(0) { $0 + $1.approximateCount }
        )
    }
}
