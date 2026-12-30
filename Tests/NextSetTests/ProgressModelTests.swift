import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The numbers behind the Progress screens (`Features/Progress/ProgressModel.swift`): metrics, ranges,
/// the value axis, the chart points, the list rows and the recent records.
@Suite("Progress model")
struct ProgressModelTests {
    /// 2026-03-15 09:30:00 UTC, the frozen clock of the UI tests.
    static let now = Date(timeIntervalSince1970: 1_773_567_000)

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func chart(
        _ sample: ProgressSamples.Sample,
        _ metric: ProgressMetric,
        _ range: ProgressRange,
        unit: WeightUnit = .kg
    ) -> ProgressChart {
        ExerciseProgress(exercise: sample.exercise, history: sample.history)
            .chart(metric: metric, range: range, unit: unit, now: Self.now, calendar: Self.calendar)
    }

    // MARK: Metrics

    @Test("The top weight is always offered; an estimate and a volume only when a session has one")
    func availableMetrics() {
        let year = ProgressSamples.year(now: Self.now)
        #expect(ExerciseProgress(exercise: year.exercise, history: year.history).metrics == [.topWeight, .estimatedOneRepMax, .volume])

        let assistance = ProgressSamples.assistance(now: Self.now)
        #expect(ExerciseProgress(exercise: assistance.exercise, history: assistance.history).metrics == [.topWeight])

        let empty = ExerciseProgress(exercise: year.exercise, history: [])
        #expect(empty.metrics == [.topWeight])
        #expect(empty.series.isEmpty)
        #expect(empty.sessions.isEmpty)
        #expect(empty.records.isEmpty)
    }

    @Test("Values are converted and rounded the way each metric is read")
    func displayValues() {
        #expect(ProgressMetric.topWeight.displayValue(kilograms: 42.5, in: .kg) == 42.5)
        #expect(ProgressMetric.topWeight.displayValue(kilograms: 42.5, in: .lb) == 93.5)
        #expect(ProgressMetric.estimatedOneRepMax.displayValue(kilograms: 53.3333, in: .kg) == 53.3)
        #expect(ProgressMetric.estimatedOneRepMax.displayValue(kilograms: 50, in: .lb) == 110.2)
        #expect(ProgressMetric.volume.displayValue(kilograms: 1234.4, in: .kg) == 1234)
        #expect(ProgressMetric.volume.displayValue(kilograms: 1000, in: .lb) == 2205)

        #expect(ProgressMetric.topWeight.lowerIsBetter(loadType: .assistance))
        #expect(!ProgressMetric.topWeight.lowerIsBetter(loadType: .total))
        #expect(!ProgressMetric.volume.lowerIsBetter(loadType: .assistance))
    }

    @Test("Numbers: groups of three, at most one decimal for an estimate, a sign for a change")
    func formatting() {
        #expect(ProgressFormat.grouped(0) == "0")
        #expect(ProgressFormat.grouped(999) == "999")
        #expect(ProgressFormat.grouped(1000) == "1,000")
        #expect(ProgressFormat.grouped(12_500) == "12,500")
        #expect(ProgressFormat.grouped(1_234_567) == "1,234,567")
        #expect(ProgressFormat.grouped(.nan) == Formatting.blank)

        #expect(ProgressFormat.number(kilograms: 42.5, metric: .topWeight, unit: .kg) == "42.5")
        #expect(ProgressFormat.number(kilograms: 42.5, metric: .topWeight, unit: .lb) == "93.5")
        #expect(ProgressFormat.number(kilograms: 53.3333, metric: .estimatedOneRepMax, unit: .kg) == "53.3")
        #expect(ProgressFormat.number(kilograms: 16_000, metric: .volume, unit: .lb) == "35,274")
        #expect(ProgressFormat.number(kilograms: nil, metric: .volume, unit: .kg) == Formatting.blank)

        #expect(ProgressFormat.signed(5, metric: .topWeight) == "+5")
        #expect(ProgressFormat.signed(-2.5, metric: .topWeight) == "\u{2212}2.5")
        #expect(ProgressFormat.signed(0, metric: .topWeight) == "0")
        #expect(ProgressFormat.signed(-0.01, metric: .volume) == "0")
        #expect(ProgressFormat.signed(1500, metric: .volume) == "+1,500")

        #expect(ProgressFormat.axis(37.5, metric: .topWeight) == "37.5")
        #expect(ProgressFormat.axis(40, metric: .estimatedOneRepMax) == "40")
        #expect(ProgressFormat.axis(15_000, metric: .volume) == "15,000")
    }

    // MARK: Axis

    @Test("The value axis surrounds the data with round ticks and does not start at zero for weights")
    func valueAxis() {
        for values in [[40.0, 47.5], [100, 105], [60, 100], [93.5, 104.5], [3200, 4100], [0.5, 2], [380, 455], [12.5]] {
            let axis = ProgressAxis(values: values)
            let low = values.min() ?? 0
            let high = values.max() ?? 0
            #expect(axis.domain.lowerBound <= low, "\(values): \(axis.domain)")
            #expect(axis.domain.lowerBound < low || low == 0, "\(values): the lowest point is not on the edge")
            #expect(axis.domain.upperBound > high, "\(values): the highest point is not on the edge")
            // The data fills at least a third of the axis.
            #expect(axis.domain.upperBound - axis.domain.lowerBound <= Swift.max(3 * (high - low), 4), "\(values): \(axis.domain)")
            #expect(axis.domain.lowerBound >= 0, "\(values)")
            #expect(axis.ticks.first == axis.domain.lowerBound)
            #expect(axis.ticks.last == axis.domain.upperBound)
            #expect((3...8).contains(axis.ticks.count), "\(values): \(axis.ticks)")
            let steps = zip(axis.ticks, axis.ticks.dropFirst()).map { $1 - $0 }
            let step = steps.first ?? 0
            #expect(step > 0)
            #expect(steps.allSatisfy { abs($0 - step) < 1e-6 }, "\(values): \(axis.ticks)")
            // Round numbers: at most two decimals.
            #expect(axis.ticks.allSatisfy { abs($0 * 100 - ($0 * 100).rounded()) < 1e-6 }, "\(axis.ticks)")
        }
        // A weight axis is drawn around the data, not from zero.
        #expect(ProgressAxis(values: [100, 105]).domain.lowerBound >= 90)
        #expect(ProgressAxis(values: [60, 100]).domain == 50...110)
        #expect(ProgressAxis(values: [60, 100]).ticks == [50, 60, 70, 80, 90, 100, 110])
        #expect(ProgressAxis(values: [40, 47.5]).ticks == [38, 40, 42, 44, 46, 48])
        // One value: room on both sides.
        let single = ProgressAxis(values: [40])
        #expect(single.domain.lowerBound < 40 && single.domain.upperBound > 40)
        // Nothing to draw.
        #expect(ProgressAxis(values: []).domain == 0...1)
        #expect(ProgressAxis(values: [.nan]).domain == 0...1)
        // Values near zero never give a negative axis.
        #expect(ProgressAxis(values: [0, 2]).domain.lowerBound == 0)
    }

    @Test("A tick step is 1, 2, 2.5, 5 or 10 times a power of ten")
    func niceSteps() {
        #expect(ProgressAxis.niceStep(2.44) == 2.5)
        #expect(ProgressAxis.niceStep(2) == 2)
        #expect(ProgressAxis.niceStep(0.3) == 0.5)
        #expect(ProgressAxis.niceStep(7) == 10)
        #expect(ProgressAxis.niceStep(180) == 200)
        #expect(ProgressAxis.niceStep(1300) == 2000)
        #expect(ProgressAxis.niceStep(0) == 1)
        #expect(ProgressAxis.niceStep(.infinity) == 1)
    }

    // MARK: Ranges

    @Test("A range starts at the beginning of the day that many months ago")
    func ranges() throws {
        let calendar = Self.calendar
        let start = try #require(ProgressRange.threeMonths.start(now: Self.now, calendar: calendar))
        #expect(calendar.dateComponents([.year, .month, .day, .hour], from: start) == DateComponents(year: 2025, month: 12, day: 15, hour: 0))
        #expect(ProgressRange.all.start(now: Self.now, calendar: calendar) == nil)
        #expect(ProgressRange.threeMonths.contains(start, now: Self.now, calendar: calendar))
        #expect(!ProgressRange.threeMonths.contains(start.addingTimeInterval(-1), now: Self.now, calendar: calendar))
        #expect(ProgressRange.sixMonths.contains(start.addingTimeInterval(-1), now: Self.now, calendar: calendar))
        #expect(ProgressRange.all.contains(.distantPast, now: Self.now, calendar: calendar))
    }

    @Test("A chart opens with the shortest range that has two sessions")
    func initialRange() {
        func point(daysAgo: Double) -> ExerciseSeriesPoint {
            ExerciseSeriesPoint(
                workoutID: UUID(), date: Self.now.addingTimeInterval(-daysAgo * 86_400), topWeightKg: 40,
                repsAtTopWeight: 10, totalRepsAtTopWeight: 20, bestE1RMKg: 53, volumeKg: 800, setCount: 2, isDeload: false
            )
        }
        let calendar = Self.calendar
        #expect(ProgressRange.initial(for: [point(daysAgo: 20), point(daysAgo: 3)], now: Self.now, calendar: calendar) == .threeMonths)
        #expect(ProgressRange.initial(for: [point(daysAgo: 150), point(daysAgo: 3)], now: Self.now, calendar: calendar) == .sixMonths)
        #expect(ProgressRange.initial(for: [point(daysAgo: 300), point(daysAgo: 250)], now: Self.now, calendar: calendar) == .year)
        #expect(ProgressRange.initial(for: [point(daysAgo: 900), point(daysAgo: 3)], now: Self.now, calendar: calendar) == .all)
        #expect(ProgressRange.initial(for: [point(daysAgo: 3)], now: Self.now, calendar: calendar) == .all)
        #expect(ProgressRange.initial(for: [], now: Self.now, calendar: calendar) == .all)
    }

    // MARK: Chart

    @Test("The time axis has whole days, weeks, months or years, each with room for its label")
    func dateAxis() throws {
        let calendar = Self.calendar
        let sample = ProgressSamples.year(now: Self.now)

        // A year: every third month, named with its year; the last label has room before the end.
        let all = chart(sample, .topWeight, .all)
        let year = all.dateAxis(calendar: calendar) { _ in 0.2 }
        #expect(year.labels == .monthAndYear)
        #expect((2...5).contains(year.ticks.count))
        #expect(year.ticks == year.ticks.sorted())
        let span = all.dates.upperBound.timeIntervalSince(all.dates.lowerBound)
        for tick in year.ticks {
            let parts = calendar.dateComponents([.month, .day, .hour], from: tick)
            #expect(parts.day == 1 && parts.hour == 0, "A month tick is the first of a month")
            #expect([1, 4, 7, 10].contains(parts.month ?? 0), "Quarters start in January: \(tick)")
            #expect(all.dates.contains(tick))
            #expect(all.dates.upperBound.timeIntervalSince(tick) >= span * 0.2 - 1, "Room for the label of \(tick)")
        }
        for (earlier, later) in zip(year.ticks, year.ticks.dropFirst()) {
            #expect(later.timeIntervalSince(earlier) >= span * 0.2 * 0.9)
        }

        // Three months: months by their name when a label is short, fewer when it is long.
        let quarter = chart(sample, .topWeight, .threeMonths)
        let months = quarter.dateAxis(calendar: calendar) { labels in labels == .month ? 0.2 : 0.3 }
        #expect(months.labels == .month)
        #expect(months.ticks.count >= 2)
        let wide = quarter.dateAxis(calendar: calendar) { _ in 0.45 }
        #expect(wide.ticks.count == 1 || wide.ticks.count == 2)
        #expect(wide.ticks.count < months.ticks.count || months.ticks.count == 2)

        // Six weeks with short labels: weeks, on the first day of the calendar's week.
        let sixWeeks = ProgressDateAxis(
            dates: Self.now.addingTimeInterval(-40 * 86_400)...Self.now, calendar: calendar
        ) { _ in 0.16 }
        #expect(sixWeeks.labels == .dayAndMonth)
        // Five when the week starts on Sunday, four when it starts on Monday.
        #expect((4...5).contains(sixWeeks.ticks.count))
        #expect(sixWeeks.ticks.allSatisfy { calendar.component(.weekday, from: $0) == calendar.firstWeekday })

        // A label never gets less room than the smallest share, however short it claims to be.
        let crowded = ProgressDateAxis(
            dates: Self.now.addingTimeInterval(-40 * 86_400)...Self.now, calendar: calendar
        ) { _ in 0 }
        #expect(crowded.ticks.count <= Int(1 / ProgressDateAxis.smallestLabelShare))

        // Many years: years.
        let decade = ProgressDateAxis(
            dates: Self.now.addingTimeInterval(-4_000 * 86_400)...Self.now, calendar: calendar
        ) { _ in 0.2 }
        #expect(decade.labels == .year)
        #expect(decade.ticks.count >= 2, "Rather every second year than a single label")
        #expect(decade.ticks.allSatisfy { calendar.component(.month, from: $0) == 1 && calendar.component(.day, from: $0) == 1 })

        // One session: a few days around it, still with a label.
        let single = chart(ProgressSamples.single(now: Self.now), .topWeight, .all)
        let days = single.dateAxis(calendar: calendar) { _ in 0.2 }
        #expect(days.labels == .dayAndMonth)
        #expect(!days.ticks.isEmpty)
        #expect(days.ticks.allSatisfy { $0 == calendar.startOfDay(for: $0) })

        // No span, no labels.
        #expect(ProgressDateAxis(dates: Self.now...Self.now, calendar: calendar) { _ in 0.2 }.ticks.isEmpty)
    }

    @Test("The chart holds the sessions of the range, oldest first, with lighter weeks marked")
    func chartOfAYear() throws {
        let sample = ProgressSamples.year(now: Self.now)
        let all = chart(sample, .topWeight, .all)
        #expect(all.points.count == 52)
        #expect(all.sessionsWithoutValue == 0)
        #expect(all.points.map(\.date) == all.points.map(\.date).sorted())
        #expect(all.points.count(where: \.isDeload) == 8)
        #expect(Set(all.points.map(\.segment)) == [0], "Nothing is missing, so the line is one piece")
        #expect(all.dates.lowerBound < all.points[0].date)
        #expect(all.dates.upperBound > all.points[51].date)

        // 60 kg in the first week, 102.5 kg in the last one; the lighter weeks are below (50 kg the first).
        #expect(all.points.first?.value == 60)
        #expect(all.points.last?.value == 102.5)
        #expect(all.points.map(\.value).min() == 50)
        #expect(all.best?.value == 102.5)
        #expect(all.best?.isDeload == false)
        #expect(all.best?.id == all.points.last?.id)
        #expect(all.change == 42.5)
        #expect(all.axis.domain.lowerBound > 0, "A weight chart is not drawn from zero")
        #expect(all.axis.domain.lowerBound < 50 && all.axis.domain.upperBound > 102.5)

        // The first session that reached the best value holds it.
        let estimate = chart(sample, .estimatedOneRepMax, .sixMonths)
        let top = estimate.points.filter { !$0.isDeload }.map(\.value).max()
        #expect(estimate.best?.id == estimate.points.first { !$0.isDeload && $0.value == top }?.id)

        let quarter = chart(sample, .topWeight, .threeMonths)
        let start = try #require(ProgressRange.threeMonths.start(now: Self.now, calendar: Self.calendar))
        #expect(!quarter.points.isEmpty && quarter.points.count < 15)
        #expect(quarter.points.allSatisfy { $0.date >= start })

        // The other metrics have a value for every session of this sample.
        #expect(chart(sample, .estimatedOneRepMax, .all).points.count == 52)
        let volume = chart(sample, .volume, .all)
        #expect(volume.points.count == 52)
        #expect(volume.points.allSatisfy { $0.value == $0.value.rounded() && $0.value > 0 })
    }

    @Test("A lighter week at the end does not count as the change or the best")
    func lighterWeekAtTheEnd() {
        let exercise = ProgressSamples.exercise(9, name: "Row", muscleGroup: .back, equipment: .cable, loadType: .total, step: 2.5)
        func workout(_ number: Int, daysAgo: Double, weight: Double, deload: Bool = false) -> WorkoutRecord {
            ProgressSamples.workout(
                number, date: Self.now.addingTimeInterval(-daysAgo * 86_400), isDeload: deload, exercise: exercise,
                sets: [ProgressSamples.SetSpec(weight, 10, rir: 2)]
            )
        }
        let history = [
            workout(1, daysAgo: 21, weight: 50), workout(2, daysAgo: 14, weight: 52.5),
            workout(3, daysAgo: 7, weight: 40, deload: true),
        ]
        let chart = ExerciseProgress(exercise: exercise, history: history)
            .chart(metric: .topWeight, range: .all, unit: .kg, now: Self.now, calendar: Self.calendar)
        #expect(chart.points.map(\.value) == [50, 52.5, 40])
        #expect(chart.points.map(\.isDeload) == [false, false, true])
        #expect(chart.best?.value == 52.5)
        #expect(chart.change == 2.5)

        let onlyOne = ExerciseProgress(exercise: exercise, history: [history[0], history[2]])
            .chart(metric: .topWeight, range: .all, unit: .kg, now: Self.now, calendar: Self.calendar)
        #expect(onlyOne.change == nil, "One counted session is not a change")
        #expect(onlyOne.best?.value == 50)
    }

    @Test("For an assistance exercise the lowest weight is the best")
    func assistance() throws {
        let sample = ProgressSamples.assistance(now: Self.now)
        let progress = ExerciseProgress(exercise: sample.exercise, history: sample.history)
        let chart = chart(sample, .topWeight, .all)
        #expect(chart.points.count == 14)
        // The top weight of a session is its least assistance.
        #expect(chart.points.first?.value == 40)
        #expect(chart.points.last?.value == 25)
        #expect(chart.best?.value == 25)
        #expect(chart.best?.id == chart.points.first { $0.value == 25 }?.id)
        #expect(chart.change == -15)

        #expect(progress.records.heaviestWeight?.weightKg == 25, "The record is the least assistance")
        #expect(progress.records.bestE1RM == nil)
        #expect(ProgressTrend.of(progress.series, loadType: .assistance) == .improved, "More reps at the same assistance")
        // Read as an ordinary exercise the same series would be going down in weight.
        let lastTwo = Array(progress.series.suffix(3).prefix(2))
        #expect(ProgressTrend.of(lastTwo, loadType: .assistance) == .improved)

        #expect(self.chart(sample, .estimatedOneRepMax, .all).points.isEmpty)
        #expect(self.chart(sample, .volume, .all).points.isEmpty)
    }

    @Test("A session without a value is left out and breaks the line; nothing is drawn as zero")
    func missingValues() {
        let sample = ProgressSamples.gaps(now: Self.now)
        let weight = chart(sample, .topWeight, .all)
        #expect(weight.points.count == 8)
        #expect(weight.sessionsWithoutValue == 2)
        #expect(weight.points.map(\.segment) == [0, 0, 0, 1, 1, 2, 2, 2])
        #expect(weight.points.allSatisfy { $0.value > 0 })

        let estimate = chart(sample, .estimatedOneRepMax, .all)
        #expect(estimate.sessionsWithoutValue == 3, "No weight twice, and once 20 reps")
        #expect(estimate.points.map(\.segment) == [0, 0, 0, 1, 1, 2, 3])
        #expect(estimate.points.allSatisfy { $0.value > 0 })

        let volume = chart(sample, .volume, .all)
        #expect(volume.sessionsWithoutValue == 2)
        #expect(volume.points.allSatisfy { $0.value > 0 })

        // A gap at the very start does not open an empty first segment.
        let late = Array(sample.history.dropFirst(3))
        let fromGap = ExerciseProgress(exercise: sample.exercise, history: late)
            .chart(metric: .topWeight, range: .all, unit: .kg, now: Self.now, calendar: Self.calendar)
        #expect(fromGap.points.map(\.segment) == [0, 0, 1, 1, 1])
    }

    @Test("In pounds the points, the axis and the change are in pounds")
    func pounds() {
        let sample = ProgressSamples.heavy(now: Self.now)
        let kilograms = chart(sample, .topWeight, .all)
        let pounds = chart(sample, .topWeight, .all, unit: .lb)
        #expect(kilograms.points.first?.value == 380)
        #expect(pounds.points.first?.value == 838)
        #expect(pounds.points.first?.kilograms == 380)
        #expect(pounds.axis.domain.upperBound > 1000)
        #expect(pounds.change == (pounds.points.last?.value ?? 0) - 838)

        let volume = chart(sample, .volume, .all, unit: .lb)
        #expect((volume.points.first?.value ?? 0) > 35_000)
        #expect(ProgressFormat.axis(volume.axis.domain.upperBound, metric: .volume).contains(","))
    }

    @Test("One session is one point with room around it")
    func singleSession() {
        let sample = ProgressSamples.single(now: Self.now)
        let chart = chart(sample, .topWeight, .all)
        #expect(chart.points.count == 1)
        #expect(chart.change == nil)
        #expect(chart.best?.value == 12.5)
        #expect(chart.dates.lowerBound < chart.points[0].date && chart.dates.upperBound > chart.points[0].date)
        #expect(chart.axis.domain.lowerBound < 12.5 && chart.axis.domain.upperBound > 12.5)

        let empty = self.chart(sample, .topWeight, .threeMonths)
        #expect(empty.points.count == 1)
        let none = ExerciseProgress(exercise: sample.exercise, history: [])
            .chart(metric: .topWeight, range: .threeMonths, unit: .kg, now: Self.now, calendar: Self.calendar)
        #expect(none.points.isEmpty)
        #expect(none.best == nil)
        #expect(none.dates.upperBound == Self.now)
    }

    @Test("The selection finds the session closest in time")
    func nearestPoint() throws {
        let sample = ProgressSamples.year(now: Self.now)
        let chart = chart(sample, .topWeight, .all)
        let tenth = chart.points[10]
        #expect(chart.point(nearest: tenth.date)?.id == tenth.id)
        #expect(chart.point(nearest: tenth.date.addingTimeInterval(86_400))?.id == tenth.id)
        #expect(chart.point(nearest: .distantPast)?.id == chart.points.first?.id)
        #expect(chart.point(nearest: .distantFuture)?.id == chart.points.last?.id)
        #expect(chart.point(id: tenth.id) == tenth)
        #expect(chart.point(id: nil) == nil)
        #expect(chart.point(id: UUID()) == nil)
    }

    // MARK: One exercise

    @Test("The set history is newest first and the rep records start with the most recent weight")
    func exerciseProgress() throws {
        let sample = ProgressSamples.year(now: Self.now)
        let progress = ExerciseProgress(exercise: sample.exercise, history: sample.history)
        #expect(progress.sessions.count == 52)
        #expect(progress.sessions.map(\.date) == progress.sessions.map(\.date).sorted(by: >))
        #expect(progress.sessions.first?.workoutID == sample.history.last?.id)
        #expect(progress.session(of: sample.history[0].id)?.date == sample.history[0].startedAt)
        #expect(progress.session(of: UUID()) == nil)

        let reps = progress.repRecords
        #expect(reps.count == progress.records.bestRepsAtWeight.count)
        #expect(Set(reps.map(\.setID)) == Set(progress.records.bestRepsAtWeight.map(\.setID)))
        #expect(reps.map(\.date) == reps.map(\.date).sorted(by: >))
        #expect(reps.first?.weightKg == 102.5)
        #expect(progress.records.heaviestWeight?.weightKg == 102.5)
        #expect(progress.records.bestE1RM != nil)

        // Workouts of other exercises do not disturb the reading.
        let other = ProgressSamples.gaps(now: Self.now)
        let mixed = ExerciseProgress(exercise: sample.exercise, history: other.history + sample.history)
        #expect(mixed.series == progress.series)
        #expect(mixed.records == progress.records)
    }

    // MARK: Trend

    @Test("The trend compares the last two sessions that count")
    func trend() {
        let exercise = ProgressSamples.exercise(8, name: "Press", muscleGroup: .chest, equipment: .machine, loadType: .total, step: 2.5)
        func series(_ sessions: [(weight: Double?, reps: Int?, deload: Bool)], loadType: LoadType = .total) -> [ExerciseSeriesPoint] {
            let history = sessions.enumerated().map { index, session in
                ProgressSamples.workout(
                    index + 1, date: Self.now.addingTimeInterval(Double(index - 20) * 86_400), isDeload: session.deload,
                    exercise: exercise, sets: [ProgressSamples.SetSpec(session.weight, session.reps, rir: 2)]
                )
            }
            return History.series(of: exercise.id, loadType: loadType, in: history)
        }
        #expect(ProgressTrend.of(series([(40, 10, false), (42.5, 8, false)]), loadType: .total) == .improved)
        #expect(ProgressTrend.of(series([(40, 10, false), (40, 11, false)]), loadType: .total) == .improved)
        #expect(ProgressTrend.of(series([(40, 10, false), (40, 10, false)]), loadType: .total) == .same)
        #expect(ProgressTrend.of(series([(40, 10, false), (40, 9, false)]), loadType: .total) == .declined)
        #expect(ProgressTrend.of(series([(42.5, 8, false), (40, 8, false)]), loadType: .total) == .declined)
        // One session is not a trend, and neither is a session without numbers.
        #expect(ProgressTrend.of(series([(40, 10, false)]), loadType: .total) == nil)
        #expect(ProgressTrend.of(series([(40, 10, false), (nil, nil, false)]), loadType: .total) == nil)
        #expect(ProgressTrend.of([], loadType: .total) == nil)
        // A lighter week is left out on both sides.
        #expect(ProgressTrend.of(series([(40, 10, false), (42.5, 8, false), (32.5, 8, true)]), loadType: .total) == .improved)
        #expect(ProgressTrend.of(series([(40, 10, false), (32.5, 8, true), (40, 10, false)]), loadType: .total) == .same)
        #expect(ProgressTrend.of(series([(40, 10, false), (32.5, 8, true)]), loadType: .total) == nil)
        // Assistance: less is better.
        #expect(ProgressTrend.of(series([(40, 8, false), (35, 8, false)], loadType: .assistance), loadType: .assistance) == .improved)
        #expect(ProgressTrend.of(series([(35, 8, false), (40, 8, false)], loadType: .assistance), loadType: .assistance) == .declined)
        #expect(ProgressTrend.of(series([(35, 8, false), (35, 8, false)], loadType: .assistance), loadType: .assistance) == .same)
    }

    // MARK: The list

    private func overview(_ samples: [ProgressSamples.Sample], library: [ExerciseRecord]? = nil) -> ProgressOverview {
        let exercises = library ?? samples.map(\.exercise)
        return ProgressOverview(
            history: samples.flatMap(\.history).sorted { $0.startedAt < $1.startedAt },
            exercises: Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last }),
            now: Self.now
        )
    }

    @Test("The list has one row per exercise with history, the one trained last first")
    func listRows() throws {
        let samples = ProgressSamples.all(now: Self.now)
        let overview = overview(samples)
        #expect(overview.rows.count == 5)
        #expect(overview.rows.map(\.lastDate) == overview.rows.map(\.lastDate).sorted(by: >))
        #expect(Set(overview.rows.map(\.id)) == Set(samples.map(\.exercise.id)))
        #expect(overview.muscleGroups == [.chest, .back, .biceps, .quads])

        let year = try #require(overview.rows.first { $0.id == samples[0].exercise.id })
        #expect(year.lastTopWeightKg == 102.5)
        #expect(year.lastReps == 8)
        #expect(year.sessionCount == 52)
        #expect(year.lastDate == samples[0].history.last?.startedAt)
        #expect(year.trend != nil)

        let single = try #require(overview.rows.first { $0.id == samples[4].exercise.id })
        #expect(single.trend == nil, "One session has no trend")
        #expect(single.lastTopWeightKg == 12.5)
        #expect(single.sessionCount == 1)

        let assistance = try #require(overview.rows.first { $0.id == samples[1].exercise.id })
        #expect(assistance.lastTopWeightKg == 25, "The top weight of an assistance exercise is the least assistance")
        #expect(assistance.trend == .improved)

        // An exercise that is not in the library has no name to show: no row, no record.
        let withoutSquat = self.overview(samples, library: samples.dropFirst().map(\.exercise))
        #expect(withoutSquat.rows.count == 4)
        #expect(!withoutSquat.rows.contains { $0.id == samples[0].exercise.id })
        #expect(!withoutSquat.recentRecords.contains { $0.exercise.id == samples[0].exercise.id })

        let empty = ProgressOverview(history: [], exercises: [:], now: Self.now)
        #expect(empty.rows.isEmpty)
        #expect(empty.recentRecords.isEmpty)
        #expect(empty.muscleGroups.isEmpty)
    }

    @Test("A row whose last session has no weight shows no weight")
    func rowWithoutWeight() throws {
        let sample = ProgressSamples.gaps(now: Self.now)
        // Up to the session in which only ticks were logged.
        let history = Array(sample.history.prefix(7))
        let overview = ProgressOverview(history: history, exercises: [sample.exercise.id: sample.exercise], now: Self.now)
        let row = try #require(overview.rows.first)
        #expect(row.lastTopWeightKg == nil)
        #expect(row.lastReps == nil)
        #expect(row.lastDate == history.last?.startedAt)
        #expect(row.sessionCount == 7)
    }

    @Test("Search matches every word without regard to case and accents; the filter is by muscle group")
    func searchAndFilter() {
        let samples = ProgressSamples.all(now: Self.now)
        let overview = overview(samples)
        #expect(overview.rows(search: "", muscleGroup: nil).count == 5)
        #expect(overview.rows(search: "   ", muscleGroup: nil).count == 5)
        #expect(overview.rows(search: "squat", muscleGroup: nil).map(\.exercise.name) == ["Barbell Back Squat"])
        #expect(overview.rows(search: "SQUAT barbell", muscleGroup: nil).count == 1)
        #expect(overview.rows(search: "squat curl", muscleGroup: nil).isEmpty)
        #expect(overview.rows(search: "pull-up", muscleGroup: nil).count == 1)
        #expect(overview.rows(search: "לחיצת", muscleGroup: nil).count == 1)
        #expect(overview.rows(search: "45°", muscleGroup: nil).count == 1)
        #expect(overview.rows(search: "zzqq", muscleGroup: nil).isEmpty)
        #expect(overview.rows(search: "", muscleGroup: .quads).count == 2)
        #expect(overview.rows(search: "leg", muscleGroup: .quads).count == 1)
        #expect(overview.rows(search: "leg", muscleGroup: .chest).isEmpty)
        #expect(ProgressOverview.folded("Café ÀB") == "cafe ab")
    }

    @Test("Recent records: the last 30 days, newest first, one per workout and exercise")
    func recentRecords() throws {
        let samples = ProgressSamples.all(now: Self.now)
        let overview = overview(samples)
        let records = overview.recentRecords
        #expect(!records.isEmpty)
        #expect(records.count <= ProgressOverview.recentLimit)
        let earliest = Self.now.addingTimeInterval(-Double(ProgressOverview.recentDays) * 86_400)
        #expect(records.allSatisfy { $0.date >= earliest })
        #expect(records.map(\.date) == records.map(\.date).sorted(by: >))
        #expect(Set(records.map(\.id)).count == records.count)
        #expect(records.allSatisfy { $0.others >= 0 })
        #expect(records.allSatisfy { record in record.event.exerciseID == record.exercise.id })
        // The single session of Cable Fly is a first time, not a record.
        #expect(!records.contains { $0.exercise.id == samples[4].exercise.id })

        // The squat reached 102.5 kg for the first time the day before "now" (100 kg in the three
        // weeks before): the heaviest weight comes before the estimate and the reps of the same
        // workout, and the newest workout comes first.
        let squat = ProgressSamples.year(now: Self.now)
        let alone = self.overview([squat])
        let heaviest = try #require(alone.recentRecords.first)
        #expect(heaviest.event.kind == .heaviestWeight)
        #expect(heaviest.event.weightKg == 102.5)
        #expect(heaviest.event.oldValue == 100)
        #expect(heaviest.date == squat.history.last?.startedAt)
        #expect(alone.recentRecords.count == ProgressOverview.recentLimit)
        #expect(alone.recentRecords.allSatisfy { $0.exercise.id == squat.exercise.id })

        // Nothing recent: no records.
        let old = ProgressOverview(
            history: squat.history, exercises: [squat.exercise.id: squat.exercise],
            now: Self.now.addingTimeInterval(120 * 86_400)
        )
        #expect(old.recentRecords.isEmpty)
        #expect(old.rows.count == 1)
    }
}
