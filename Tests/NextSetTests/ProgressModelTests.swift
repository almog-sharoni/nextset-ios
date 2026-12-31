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

    // MARK: Chart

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
        #expect(overview.parts == [.chest, .back, .arms, .thighs])

        let year = try #require(overview.rows.first { $0.id == samples[0].exercise.id })
        #expect(year.lastTopWeightKg == 102.5)
        #expect(year.lastReps == 8)
        #expect(year.sessionCount == 52)
        #expect(year.lastDate == samples[0].history.last?.startedAt)

        let single = try #require(overview.rows.first { $0.id == samples[4].exercise.id })
        #expect(single.lastTopWeightKg == 12.5)
        #expect(single.sessionCount == 1)

        let assistance = try #require(overview.rows.first { $0.id == samples[1].exercise.id })
        #expect(assistance.lastTopWeightKg == 25, "The top weight of an assistance exercise is the least assistance")

        // An exercise that is not in the library has no name to show: no row, no record.
        let withoutSquat = self.overview(samples, library: samples.dropFirst().map(\.exercise))
        #expect(withoutSquat.rows.count == 4)
        #expect(!withoutSquat.rows.contains { $0.id == samples[0].exercise.id })

        let empty = ProgressOverview(history: [], exercises: [:], now: Self.now)
        #expect(empty.rows.isEmpty)
        #expect(empty.parts.isEmpty)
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

    @Test("The buttocks are coloured by every exercise that uses them, as the main muscle or as a helper")
    func buttocks() {
        func exercise(_ id: UUID, _ group: MuscleGroup) -> ExerciseRecord {
            ExerciseRecord(
                id: id, name: "x", muscleGroup: group, equipment: .machine, loadType: .total, repMin: 8, repMax: 12, stepKg: 5,
                restSeconds: 90, updatedAt: Self.now
            )
        }
        let squat = exercise(SeedData.ExerciseID.gobletSquat, .quads)
        let press = exercise(SeedData.ExerciseID.legPress, .quads)
        let calves = exercise(SeedData.ExerciseID.seatedCalfRaises, .calves)
        let date = Self.now.addingTimeInterval(-86_400)
        let sets = [ProgressSamples.SetSpec(20, 10), ProgressSamples.SetSpec(20, 10)]
        let history = [
            ProgressSamples.workout(1, date: date, exercise: squat, sets: sets),
            ProgressSamples.workout(2, date: date, exercise: press, sets: sets),
            ProgressSamples.workout(3, date: date, exercise: calves, sets: sets),
        ]
        let library = [squat.id: squat, press.id: press, calves.id: calves]
        let week = ProgressSets.lastWeek(history: history, exercises: library, now: Self.now)
        #expect(week.buttocks == 4)
        #expect(week.byGroup == [.quads: 4, .calves: 2])
    }

    @Test("Search matches every word without regard to case and accents; the filter is by part of the body")
    func searchAndFilter() {
        let samples = ProgressSamples.all(now: Self.now)
        let overview = overview(samples)
        #expect(overview.rows(search: "", part: nil).count == 5)
        #expect(overview.rows(search: "   ", part: nil).count == 5)
        #expect(overview.rows(search: "squat", part: nil).map(\.exercise.name) == ["Barbell Back Squat"])
        #expect(overview.rows(search: "SQUAT barbell", part: nil).count == 1)
        #expect(overview.rows(search: "squat curl", part: nil).isEmpty)
        #expect(overview.rows(search: "pull-up", part: nil).count == 1)
        #expect(overview.rows(search: "לחיצת", part: nil).count == 1)
        #expect(overview.rows(search: "45°", part: nil).count == 1)
        #expect(overview.rows(search: "zzqq", part: nil).isEmpty)
        #expect(overview.rows(search: "", part: .thighs).count == 2)
        #expect(overview.rows(search: "leg", part: .thighs).count == 1)
        #expect(overview.rows(search: "leg", part: .chest).isEmpty)
        #expect(ProgressOverview.folded("Café ÀB") == "cafe ab")
    }
}
