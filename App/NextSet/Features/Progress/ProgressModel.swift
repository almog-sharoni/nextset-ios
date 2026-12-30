import Foundation
import LiftCore

// The numbers behind the Progress screens (docs/DESIGN.md 4.4). Everything in this file is a pure
// function of LiftCore records: no store, no view, no localized text. The texts are in
// `ProgressText.swift`, the screens in `ProgressRootView.swift` and `ExerciseDetailView.swift`.

// MARK: - Metric

/// What the chart of an exercise plots.
enum ProgressMetric: String, CaseIterable, Identifiable, Sendable {
    /// The best weight of the session: the heaviest; for an assistance exercise the least assistance.
    case topWeight
    /// The best estimated one-rep max of the session.
    case estimatedOneRepMax
    /// Weight × reps over the sets of the session that count.
    case volume

    var id: String { rawValue }

    /// The session's figure in kg as LiftCore reports it; `nil` when it is not known.
    func kilograms(of point: ExerciseSeriesPoint) -> Double? {
        let value: Double? = switch self {
        case .topWeight: point.topWeightKg
        case .estimatedOneRepMax: point.bestE1RMKg
        case .volume: point.volumeKg
        }
        guard let value, value.isFinite else { return nil }
        return value
    }

    /// The number shown and plotted for a stored value: converted to `unit` and rounded the way the
    /// metric is read. A top weight is rounded like every logged weight (0.01 kg, 0.5 lb), an estimate
    /// to one decimal (it is an estimate; more digits would claim a precision it does not have) and a
    /// volume to a whole number.
    func displayValue(kilograms: Double, in unit: WeightUnit) -> Double {
        switch self {
        case .topWeight:
            return Units.displayValue(kilograms: kilograms, in: unit)
        case .estimatedOneRepMax:
            return (Units.convert(kilograms, from: .kg, to: unit) * 10).rounded(.toNearestOrAwayFromZero) / 10
        case .volume:
            return Units.convert(kilograms, from: .kg, to: unit).rounded(.toNearestOrAwayFromZero)
        }
    }

    /// `true` when a lower value is the better one: only the logged weight of an assistance exercise.
    func lowerIsBetter(loadType: LoadType) -> Bool {
        self == .topWeight && loadType.lessWeightIsProgress
    }

    /// The metrics an exercise can show: the top weight always, the others only when at least one
    /// session has a value (LiftCore reports no estimate and no volume for assistance exercises, and
    /// no estimate for sets of more than 15 reps).
    static func available(in series: [ExerciseSeriesPoint]) -> [ProgressMetric] {
        allCases.filter { metric in
            metric == .topWeight || series.contains { metric.kilograms(of: $0) != nil }
        }
    }
}

// MARK: - Range

/// The time span of the chart, counted back from today.
enum ProgressRange: String, CaseIterable, Identifiable, Sendable {
    case threeMonths
    case sixMonths
    case year
    case all

    var id: String { rawValue }

    /// The length in months; `nil` for everything.
    var months: Int? {
        switch self {
        case .threeMonths: 3
        case .sixMonths: 6
        case .year: 12
        case .all: nil
        }
    }

    /// The first moment that belongs to the range: the start of the day `months` months before
    /// `now`. `nil` for ``all``.
    func start(now: Date, calendar: Calendar) -> Date? {
        guard let months else { return nil }
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .month, value: -months, to: today)
    }

    /// Whether a session of `date` is shown.
    func contains(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        guard let start = start(now: now, calendar: calendar) else { return true }
        return date >= start
    }

    /// The range a chart opens with: the shortest one that holds at least two sessions, so that there
    /// is a line to look at; everything when none does.
    /// - Parameter series: The sessions of the exercise.
    static func initial(for series: [ExerciseSeriesPoint], now: Date, calendar: Calendar) -> ProgressRange {
        for range in [ProgressRange.threeMonths, .sixMonths, .year] {
            let count = series.count { range.contains($0.date, now: now, calendar: calendar) }
            if count >= 2 { return range }
        }
        return .all
    }
}

// MARK: - Number formatting

/// Numbers of the Progress screens as text. Digits are Latin and the decimal separator is a point
/// in every language, as everywhere in the app (LiftCore `Formatting`).
enum ProgressFormat {
    /// A whole number with a comma between groups of three digits: `12500` → `"12,500"`.
    static func grouped(_ value: Double) -> String {
        guard value.isFinite else { return Formatting.blank }
        let digits = Formatting.number(abs(value).rounded(.toNearestOrAwayFromZero), maxDecimals: 0)
        guard digits.allSatisfy(\.isNumber) else { return digits }
        var result = ""
        for (offset, digit) in digits.enumerated() {
            if offset > 0, (digits.count - offset) % 3 == 0 {
                result.append(",")
            }
            result.append(digit)
        }
        return value < 0 && result != "0" ? "-" + result : result
    }

    /// A value that is already in its display unit (``ProgressMetric/displayValue(kilograms:in:)``).
    static func number(_ displayValue: Double, metric: ProgressMetric) -> String {
        switch metric {
        case .topWeight: Formatting.number(displayValue, maxDecimals: 2)
        case .estimatedOneRepMax: Formatting.number(displayValue, maxDecimals: 1)
        case .volume: grouped(displayValue)
        }
    }

    /// A stored value as a number in the display unit; `"–"` when it is not known.
    static func number(kilograms: Double?, metric: ProgressMetric, unit: WeightUnit) -> String {
        guard let kilograms, kilograms.isFinite else { return Formatting.blank }
        return number(metric.displayValue(kilograms: kilograms, in: unit), metric: metric)
    }

    /// A label of the value axis. The ticks are round numbers, so two decimals are enough for a
    /// step of 0.25.
    static func axis(_ tick: Double, metric: ProgressMetric) -> String {
        switch metric {
        case .topWeight, .estimatedOneRepMax: Formatting.number(tick, maxDecimals: 2)
        case .volume: grouped(tick)
        }
    }

    /// A difference of two displayed values with its sign: `"+5"`, `"−2.5"`, `"0"`.
    static func signed(_ difference: Double, metric: ProgressMetric) -> String {
        guard difference.isFinite else { return Formatting.blank }
        let magnitude = number(abs(difference), metric: metric)
        if magnitude == "0" { return magnitude }
        return (difference < 0 ? "\u{2212}" : "+") + magnitude
    }
}

// MARK: - Value axis

/// The scale of the value axis: a domain around the data (never forced down to zero, so that a change
/// of one weight step can be seen) and round tick values inside it.
struct ProgressAxis: Hashable, Sendable {
    /// Lowest and highest value of the axis.
    let domain: ClosedRange<Double>
    /// The labelled values, lowest first; the first and the last are the ends of the domain.
    let ticks: [Double]

    /// The axis for the given values (in the display unit).
    ///
    /// The step is a round number that divides the spread of the values into about four parts. The
    /// axis runs from the tick below the lowest value to the tick above the highest; a value that
    /// would sit on or very near an end gets one more step of room, so that its point is not cut off.
    /// The axis never goes below zero when no value does.
    /// - Parameter values: The plotted values. Without any the axis is 0 to 1.
    init(values: [Double]) {
        let finite = values.filter(\.isFinite)
        guard let low = finite.min(), let high = finite.max() else {
            domain = 0...1
            ticks = [0, 1]
            return
        }
        // All values equal: spread them by a tenth of the value on both sides, at least 1.
        let spread = high > low ? 0 : Swift.max(abs(high) * 0.1, 1)
        let step = Self.niceStep((high - low + 2 * spread) / 4)
        var first = ((low - spread) / step).rounded(.down)
        var last = ((high + spread) / step).rounded(.up)
        if low - first * step < step * 0.25 { first -= 1 }
        if last * step - high < step * 0.25 { last += 1 }
        if low >= 0 { first = Swift.max(0, first) }
        let count = Swift.max(1, Int(last - first))
        ticks = (0...count).map { Self.clean((first + Double($0)) * step) }
        domain = Self.clean(first * step)...Self.clean(first * step + Double(count) * step)
    }

    /// The smallest of 1, 2, 2.5, 5 and 10 times a power of ten that is not below `raw`.
    static func niceStep(_ raw: Double) -> Double {
        guard raw.isFinite, raw > 0 else { return 1 }
        let exponent = (log10(raw)).rounded(.down)
        let power = pow(10, exponent)
        let fraction = raw / power
        for candidate in [1, 2, 2.5, 5, 10] where fraction <= candidate + 1e-9 {
            return candidate * power
        }
        return 10 * power
    }

    /// Removes the noise of binary floating point from a multiple of a round step.
    private static func clean(_ value: Double) -> Double {
        (value * 1_000_000).rounded() / 1_000_000
    }
}

// MARK: - Time axis

/// The time axis of a chart: where the date labels stand and what they name.
///
/// A label starts at its tick and runs to the right. Every tick therefore has room for one label
/// before the next tick and before the end of the axis: no label is cut off and none runs into its
/// neighbour. The ticks are whole days, weeks, months or years, as many as fit.
struct ProgressDateAxis: Hashable, Sendable {
    /// What the labels name.
    enum Labels: Hashable, Sendable, CaseIterable {
        /// "8 Mar": the ticks are days or weeks.
        case dayAndMonth
        /// "Mar": the ticks are months of a chart that spans less than about ten months.
        case month
        /// "Mar 2026": the ticks are months of a longer chart.
        case monthAndYear
        /// "2026": the ticks are years.
        case year
    }

    /// The least room a label gets, as a share of the axis: more than six labels are too many.
    static let smallestLabelShare = 0.16

    /// The labelled moments, oldest first. Each is the start of a day.
    let ticks: [Date]
    let labels: Labels

    /// - Parameters:
    ///   - dates: The time span of the chart.
    ///   - calendar: Decides where days, weeks and months start.
    ///   - labelShare: How much of the axis one label of a kind needs, between 0 and 1 (0.25: four
    ///     labels fit). "Mar 2026" needs more than "Mar".
    init(dates: ClosedRange<Date>, calendar: Calendar, labelShare: (Labels) -> Double) {
        let found = Self.layout(of: dates, calendar: calendar, labelShare: labelShare)
        ticks = found.ticks
        labels = found.labels
    }

    private static func layout(
        of dates: ClosedRange<Date>,
        calendar: Calendar,
        labelShare: (Labels) -> Double
    ) -> (ticks: [Date], labels: Labels) {
        let span = dates.upperBound.timeIntervalSince(dates.lowerBound)
        guard span > 0 else { return ([], .dayAndMonth) }
        // The room one label of each step needs, in seconds.
        let rooms = Step.all.map { step in
            span * Swift.min(Swift.max(labelShare(step.labels(span: span)), smallestLabelShare), 1)
        }
        guard let chosen = Step.all.indices.first(where: { Step.all[$0].seconds >= rooms[$0] }) else {
            return ([], .dayAndMonth)
        }
        // The smallest step that leaves room for a label; when fewer than two of its ticks are in the
        // span, a smaller step with ticks left out.
        var single: (ticks: [Date], labels: Labels)?
        for index in stride(from: chosen, through: 0, by: -1) {
            let step = Step.all[index]
            let room = rooms[index]
            let last = dates.upperBound.addingTimeInterval(-room)
            var kept: [Date] = []
            for tick in step.ticks(from: dates.lowerBound, through: last, calendar: calendar) {
                // Months differ in length: a little less than the room is still far enough.
                if let previous = kept.last, tick.timeIntervalSince(previous) < room * 0.9 { continue }
                kept.append(tick)
            }
            if kept.count > 1 {
                return (kept, step.labels(span: span))
            }
            if single == nil, !kept.isEmpty {
                single = (kept, step.labels(span: span))
            }
        }
        return single ?? ([], .dayAndMonth)
    }

    /// The distance between two ticks.
    private enum Step: Sendable {
        case days(Int)
        case weeks(Int)
        case months(Int)

        /// From a day to ten years, shortest first.
        static let all: [Step] = [
            .days(1), .days(2), .weeks(1), .weeks(2),
            .months(1), .months(2), .months(3), .months(6),
            .months(12), .months(24), .months(60), .months(120),
        ]

        /// What the labels of the step name in a chart that spans `span` seconds.
        func labels(span: TimeInterval) -> Labels {
            switch self {
            case .days, .weeks: .dayAndMonth
            case .months(let count) where count >= 12: .year
            case .months: span > 300 * 86_400 ? .monthAndYear : .month
            }
        }

        /// About how long the step is.
        var seconds: TimeInterval {
            switch self {
            case .days(let count): Double(count) * 86_400
            case .weeks(let count): Double(count) * 7 * 86_400
            case .months(let count): Double(count) * 30 * 86_400
            }
        }

        /// The ticks between `start` and `end`: days from the first day, weeks from the start of a
        /// week, months from the first of a month whose number is a multiple of the step (every
        /// third month: January, April, July, October).
        func ticks(from start: Date, through end: Date, calendar: Calendar) -> [Date] {
            let component: Calendar.Component
            let value: Int
            let first: Date
            switch self {
            case .days(let count):
                component = .day
                value = count
                first = calendar.startOfDay(for: start)
            case .weeks(let count):
                component = .day
                value = 7 * count
                first = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? calendar.startOfDay(for: start)
            case .months(let count):
                component = .month
                value = count
                let parts = calendar.dateComponents([.year, .month], from: start)
                let month = (parts.year ?? 0) * 12 + (parts.month ?? 1) - 1
                let aligned = month - month % count
                first = calendar.date(from: DateComponents(year: aligned / 12, month: aligned % 12 + 1, day: 1))
                    ?? calendar.startOfDay(for: start)
            }
            var ticks: [Date] = []
            // `first` is at most one step before `start`.
            for index in 0..<200 {
                guard let tick = calendar.date(byAdding: component, value: index * value, to: first), tick <= end else { break }
                if tick >= start { ticks.append(tick) }
            }
            return ticks
        }
    }
}

// MARK: - Chart

/// One session in the chart.
struct ProgressChartPoint: Identifiable, Hashable, Sendable {
    /// The workout (`ExerciseSeriesPoint.workoutID`).
    let id: UUID
    /// When the workout started.
    let date: Date
    /// The plotted value in the display unit.
    let value: Double
    /// The value as stored, in kg.
    let kilograms: Double
    /// The most reps of a set at the top weight; `nil` when not known.
    let repsAtTopWeight: Int?
    /// The session was part of a planned lighter week.
    let isDeload: Bool
    /// The line the point belongs to. A session whose value is not known breaks the line: the points
    /// before and after it get different numbers, so that nothing is drawn where nothing was recorded.
    let segment: Int
}

/// What the chart of one exercise shows for one metric, range and unit.
struct ProgressChart: Hashable, Sendable {
    let metric: ProgressMetric
    let unit: WeightUnit
    /// The sessions of the range that have a value, oldest first.
    let points: [ProgressChartPoint]
    /// How many sessions of the range have no value for the metric. They are not drawn.
    let sessionsWithoutValue: Int
    /// The value axis.
    let axis: ProgressAxis
    /// The time axis: from the first to the last drawn session with a little room on both sides.
    let dates: ClosedRange<Date>
    /// The best session of the range that was not in a lighter week: the highest value, for the
    /// weight of an assistance exercise the lowest. The first session that reached it.
    let best: ProgressChartPoint?
    /// The value of the last session minus the value of the first one (in the display unit), lighter
    /// weeks left out; `nil` with fewer than two such sessions.
    let change: Double?

    /// - Parameters:
    ///   - series: `History.series(of:loadType:in:)` of the exercise, oldest first.
    ///   - metric: What to plot.
    ///   - range: The time span.
    ///   - unit: The display unit.
    ///   - loadType: The exercise's load type.
    ///   - now: The current time (`services.now()`).
    ///   - calendar: Decides where a day starts.
    init(
        series: [ExerciseSeriesPoint],
        metric: ProgressMetric,
        range: ProgressRange,
        unit: WeightUnit,
        loadType: LoadType,
        now: Date,
        calendar: Calendar
    ) {
        self.metric = metric
        self.unit = unit
        var points: [ProgressChartPoint] = []
        var missing = 0
        var segment = 0
        for session in series where range.contains(session.date, now: now, calendar: calendar) {
            guard let kilograms = metric.kilograms(of: session) else {
                missing += 1
                // The next point starts a new line, but only when a line was begun.
                if points.last?.segment == segment { segment += 1 }
                continue
            }
            points.append(ProgressChartPoint(
                id: session.workoutID,
                date: session.date,
                value: metric.displayValue(kilograms: kilograms, in: unit),
                kilograms: kilograms,
                repsAtTopWeight: session.repsAtTopWeight,
                isDeload: session.isDeload,
                segment: segment
            ))
        }
        self.points = points
        sessionsWithoutValue = missing
        axis = ProgressAxis(values: points.map(\.value))
        dates = Self.dates(of: points, range: range, now: now, calendar: calendar)

        let counted = points.filter { !$0.isDeload }
        let lowerIsBetter = metric.lowerIsBetter(loadType: loadType)
        var best: ProgressChartPoint?
        for point in counted {
            guard let current = best else {
                best = point
                continue
            }
            if lowerIsBetter ? point.value < current.value : point.value > current.value {
                best = point
            }
        }
        self.best = best
        if counted.count >= 2, let first = counted.first, let last = counted.last {
            change = last.value - first.value
        } else {
            change = nil
        }
    }

    /// The point closest in time to `date`; the earlier one when two are equally close.
    func point(nearest date: Date) -> ProgressChartPoint? {
        var nearest: ProgressChartPoint?
        var distance = Double.infinity
        for point in points {
            let candidate = abs(point.date.timeIntervalSince(date))
            if candidate < distance {
                nearest = point
                distance = candidate
            }
        }
        return nearest
    }

    /// The point of a workout, when it is drawn.
    func point(id: UUID?) -> ProgressChartPoint? {
        guard let id else { return nil }
        return points.first { $0.id == id }
    }

    /// The date labels of the time axis.
    /// - Parameters:
    ///   - calendar: Decides where days, weeks and months start.
    ///   - labelShare: How much of the axis one label of a kind needs, between 0 and 1.
    func dateAxis(calendar: Calendar, labelShare: (ProgressDateAxis.Labels) -> Double) -> ProgressDateAxis {
        ProgressDateAxis(dates: dates, calendar: calendar, labelShare: labelShare)
    }

    private static func dates(
        of points: [ProgressChartPoint],
        range: ProgressRange,
        now: Date,
        calendar: Calendar
    ) -> ClosedRange<Date> {
        guard let first = points.first?.date, let last = points.last?.date else {
            let start = range.start(now: now, calendar: calendar) ?? now.addingTimeInterval(-90 * 86_400)
            return Swift.min(start, now)...now
        }
        let span = last.timeIntervalSince(first)
        // One session, or all on one day: three days on both sides.
        let padding = span > 0 ? Swift.max(span * 0.04, 43_200) : 3 * 86_400
        return first.addingTimeInterval(-padding)...last.addingTimeInterval(padding)
    }
}

// MARK: - One exercise

/// Everything the detail screen of an exercise shows, read from the history once.
struct ExerciseProgress: Sendable {
    /// The exercise.
    let exercise: ExerciseRecord
    /// One point per session that has a set which is not a warm-up, oldest first.
    let series: [ExerciseSeriesPoint]
    /// Every session with a done set, newest first: the set history.
    let sessions: [ExerciseSession]
    /// The standing records.
    let records: ExercisePersonalRecords
    /// The metrics the chart offers.
    let metrics: [ProgressMetric]

    /// - Parameters:
    ///   - exercise: The exercise.
    ///   - history: The finished workouts (`WorkoutStore.history()`); other workouts are ignored.
    init(exercise: ExerciseRecord, history: [WorkoutRecord]) {
        self.exercise = exercise
        // Only the workouts that contain the exercise: the three queries below read them three times.
        let own = history.filter { workout in workout.exercises.contains { $0.exerciseID == exercise.id } }
        series = History.series(of: exercise.id, loadType: exercise.loadType, in: own)
        sessions = History.sessions(of: exercise.id, in: own).reversed()
        records = PersonalRecords.records(of: exercise.id, loadType: exercise.loadType, in: own)
        metrics = ProgressMetric.available(in: series)
    }

    /// How the logged weight is read.
    var loadType: LoadType { exercise.loadType }

    /// The chart for a metric, a range and a unit.
    func chart(
        metric: ProgressMetric,
        range: ProgressRange,
        unit: WeightUnit,
        now: Date,
        calendar: Calendar
    ) -> ProgressChart {
        ProgressChart(
            series: series,
            metric: metric,
            range: range,
            unit: unit,
            loadType: loadType,
            now: now,
            calendar: calendar
        )
    }

    /// The session of a workout.
    func session(of workoutID: UUID) -> ExerciseSession? {
        sessions.first { $0.workoutID == workoutID }
    }

    /// The best reps at each weight, the weight whose record is the most recent first; among records
    /// of one moment the better weight first.
    var repRecords: [PersonalRecord] {
        // `bestRepsAtWeight` is ordered best weight first; a stable sort keeps that order for ties.
        records.bestRepsAtWeight.enumerated().sorted { lhs, rhs in
            lhs.element.date != rhs.element.date ? lhs.element.date > rhs.element.date : lhs.offset < rhs.offset
        }.map(\.element)
    }
}

// MARK: - The list of exercises

/// How the last session of an exercise compares with the one before.
enum ProgressTrend: String, CaseIterable, Sendable {
    /// Better: a better top weight, more reps at the same top weight or a higher estimated 1RM.
    case improved
    /// Neither better nor worse.
    case same
    /// The session before was better.
    case declined

    /// The trend of a series (oldest first), judged on its last two sessions that were not in a
    /// lighter week and have a weight or an estimate. `nil` with fewer than two of them: one session
    /// is not a trend.
    static func of(_ series: [ExerciseSeriesPoint], loadType: LoadType) -> ProgressTrend? {
        let counted = series.filter { !$0.isDeload && ($0.topWeightKg != nil || $0.bestE1RMKg != nil) }
        guard counted.count >= 2 else { return nil }
        let last = counted[counted.count - 1]
        let before = counted[counted.count - 2]
        if WeeklyReview.isImprovement(last, over: before, loadType: loadType) { return .improved }
        if WeeklyReview.isImprovement(before, over: last, loadType: loadType) { return .declined }
        return .same
    }
}

/// One exercise in the Progress list.
struct ProgressListRow: Identifiable, Hashable, Sendable {
    /// The exercise.
    let exercise: ExerciseRecord
    /// When it was last trained.
    let lastDate: Date
    /// The top weight of that session in kg; `nil` when no weight was recorded.
    let lastTopWeightKg: Double?
    /// The most reps of a set at that weight; `nil` when not known.
    let lastReps: Int?
    /// How the last session compares with the one before; `nil` when there is nothing to compare.
    let trend: ProgressTrend?
    /// How many sessions the exercise has.
    let sessionCount: Int

    var id: UUID { exercise.id }
}

/// A record that was beaten in a recent workout.
struct RecentRecord: Identifiable, Hashable, Sendable {
    /// The record, with the value before and after.
    let event: PersonalRecordEvent
    /// The exercise.
    let exercise: ExerciseRecord
    /// When the workout started.
    let date: Date
    /// How many more records the same exercise set in that workout.
    let others: Int

    var id: String { "\(event.workoutID.uuidString)-\(event.exerciseID.uuidString)" }
}

/// What the Progress tab shows: the exercises that have history and the recent records.
struct ProgressOverview: Sendable {
    /// How far back "recent" reaches, in days.
    static let recentDays = 30
    /// The most records listed.
    static let recentLimit = 3

    /// The exercises with history, the one trained last first.
    let rows: [ProgressListRow]
    /// The records of the last ``recentDays`` days, newest first, at most ``recentLimit``: per workout
    /// and exercise the most important one (heaviest weight, then estimated 1RM, then reps at a weight).
    let recentRecords: [RecentRecord]
    /// The muscle groups that have a row, in the order of `MuscleGroup.allCases`.
    let muscleGroups: [MuscleGroup]

    /// - Parameters:
    ///   - history: The finished workouts (`WorkoutStore.history()`).
    ///   - exercises: The library by id, archived exercises included (`ExerciseStore.exercisesByID()`).
    ///     An exercise of the history that is not in the library has no name to show and is left out.
    ///   - now: The current time (`services.now()`).
    init(history: [WorkoutRecord], exercises: [UUID: ExerciseRecord], now: Date) {
        var workoutsByExercise: [UUID: [WorkoutRecord]] = [:]
        for workout in history where workout.isDone {
            var seen: Set<UUID> = []
            for entry in workout.exercises where seen.insert(entry.exerciseID).inserted {
                workoutsByExercise[entry.exerciseID, default: []].append(workout)
            }
        }

        var rows: [ProgressListRow] = []
        for (exerciseID, workouts) in workoutsByExercise {
            guard let exercise = exercises[exerciseID] else { continue }
            let series = History.series(of: exerciseID, loadType: exercise.loadType, in: workouts)
            guard let last = series.last else { continue }
            rows.append(ProgressListRow(
                exercise: exercise,
                lastDate: last.date,
                lastTopWeightKg: last.topWeightKg,
                lastReps: last.repsAtTopWeight,
                trend: ProgressTrend.of(series, loadType: exercise.loadType),
                sessionCount: series.count
            ))
        }
        rows.sort { lhs, rhs in
            if lhs.lastDate != rhs.lastDate { return lhs.lastDate > rhs.lastDate }
            if lhs.exercise.name != rhs.exercise.name { return lhs.exercise.name < rhs.exercise.name }
            return lhs.exercise.id.uuidString < rhs.exercise.id.uuidString
        }
        self.rows = rows
        let present = Set(rows.map(\.exercise.muscleGroup))
        muscleGroups = MuscleGroup.allCases.filter(present.contains)
        recentRecords = Self.recentRecords(history: history, exercises: exercises, now: now)
    }

    /// The rows that match the search text and the muscle group.
    /// - Parameters:
    ///   - search: Every word must occur in the name; letter case and accents are ignored.
    ///   - muscleGroup: `nil` for all.
    func rows(search: String, muscleGroup: MuscleGroup?) -> [ProgressListRow] {
        let words = Self.folded(search).split(separator: " ").map(String.init)
        return rows.filter { row in
            if let muscleGroup, row.exercise.muscleGroup != muscleGroup { return false }
            guard !words.isEmpty else { return true }
            let name = Self.folded(row.exercise.name)
            return words.allSatisfy { name.contains($0) }
        }
    }

    /// Lower case and without accents: the form names are searched in.
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func recentRecords(
        history: [WorkoutRecord],
        exercises: [UUID: ExerciseRecord],
        now: Date
    ) -> [RecentRecord] {
        let earliest = now.addingTimeInterval(-Double(recentDays) * 86_400)
        let loadTypes = LoadType.table(for: exercises.values)
        var result: [RecentRecord] = []
        let recent = History.chronological(history).reversed().prefix { $0.startedAt >= earliest }
        for workout in recent {
            let events = PersonalRecords.newRecords(in: workout, history: history, loadTypes: loadTypes)
            // The events come per exercise in workout order, the most important kind first.
            var order: [UUID] = []
            var byExercise: [UUID: [PersonalRecordEvent]] = [:]
            for event in events {
                if byExercise[event.exerciseID] == nil { order.append(event.exerciseID) }
                byExercise[event.exerciseID, default: []].append(event)
            }
            for exerciseID in order {
                guard let exercise = exercises[exerciseID], let all = byExercise[exerciseID], let first = all.first else {
                    continue
                }
                result.append(RecentRecord(event: first, exercise: exercise, date: workout.startedAt, others: all.count - 1))
                if result.count == recentLimit { return result }
            }
        }
        return result
    }
}
