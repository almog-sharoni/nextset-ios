import Foundation
import Testing
@testable import LiftCore

/// Body measurements for the trend tests. Days are Israel local days unless an instant is given.
private enum TrendFixtures {
    typealias T = TimeFixtures

    static func weight(_ number: Int, at date: Date, _ value: Double, approximate: Bool = false) -> BodyMeasurementRecord {
        BodyMeasurementRecord(id: Fixed.uuid(4000 + number), date: date, kind: .weight, value: value, isApproximate: approximate, updatedAt: Fixed.now)
    }

    /// A weigh-in at 07:00 Israel time on `day` ("yyyy-MM-dd").
    static func weight(_ number: Int, _ day: String, _ value: Double, approximate: Bool = false) -> BodyMeasurementRecord {
        let key = T.key(day)
        return weight(number, at: T.local(key.year, key.month, key.day, 7), value, approximate: approximate)
    }

    static func waist(_ number: Int, at date: Date, _ value: Double, approximate: Bool = false) -> BodyMeasurementRecord {
        BodyMeasurementRecord(id: Fixed.uuid(5000 + number), date: date, kind: .waist, value: value, isApproximate: approximate, updatedAt: Fixed.now)
    }

    /// One weigh-in per day for `count` days starting on `firstDay`: `start + step × index`.
    static func daily(from firstDay: String, count: Int, start: Double, step: Double) -> [BodyMeasurementRecord] {
        (0..<count).map { index in
            weight(index, T.key(firstDay).adding(days: index).string, start + step * Double(index))
        }
    }

    static func goal(min: Double? = nil, max: Double? = nil, date: Date? = nil) -> GoalRecord {
        GoalRecord(id: Fixed.uuid(4999), targetMinKg: min, targetMaxKg: max, targetDate: date, updatedAt: Fixed.now)
    }

    /// Wednesday 20 May 2026, 09:00 Israel time. Current window 14…20 May, previous 7…13 May.
    static let now = T.local(2026, 5, 20, 9)
    /// 42 days (six weeks) after `now`'s day.
    static let sixWeeksLater = T.local(2026, 7, 1, 12)
}

@Suite("Trend: seven-day averages")
struct TrendAverageTests {
    typealias T = TimeFixtures
    private typealias F = TrendFixtures

    let calendar = TimeFixtures.jerusalem

    @Test func severalWeighInsOnOneDayAreAveragedFirst() {
        let measurements = [
            F.weight(1, at: T.local(2026, 5, 10, 7), 80.0),
            F.weight(2, at: T.local(2026, 5, 10, 21), 81.0, approximate: true),
            F.weight(3, at: T.local(2026, 5, 11, 7), 79.0),
        ]
        let daily = Trend.dailyWeights(measurements, calendar: calendar)
        #expect(daily.map(\.day.string) == ["2026-05-10", "2026-05-11"])
        #expect(daily.map(\.valueKg) == [80.5, 79.0])
        #expect(daily.map(\.measurementCount) == [2, 1])
        #expect(daily.map(\.approximateCount) == [1, 0])
        #expect(daily.map(\.isApproximate) == [true, false])
    }

    @Test func aDayCountsOnceInTheAverageHoweverManyWeighInsItHas() {
        let measurements = [
            F.weight(1, at: T.local(2026, 5, 19, 7), 80),
            F.weight(2, at: T.local(2026, 5, 19, 20), 82),
            F.weight(3, at: T.local(2026, 5, 20, 7), 84),
        ]
        let window = Trend.window(endingOn: T.key("2026-05-20"), dailyWeights: Trend.dailyWeights(measurements, calendar: calendar))
        // Mean of the day values 81 and 84, not of the three weigh-ins (82).
        #expect(window.averageKg == 82.5)
        #expect(window.daysWithData == 2)
        #expect(window.measurementCount == 3)
        #expect(window.lengthInDays == 7)
        #expect(window.firstDay.string == "2026-05-14")
        #expect(window.lastDay.string == "2026-05-20")
    }

    @Test func onlyFiniteWeightsAreRead() {
        let measurements = [
            F.weight(1, "2026-05-10", 80),
            F.waist(1, at: T.local(2026, 5, 10, 7), 92),
            F.weight(2, "2026-05-11", .nan),
            F.weight(3, "2026-05-12", .infinity),
        ]
        let daily = Trend.dailyWeights(measurements, calendar: calendar)
        #expect(daily.map(\.day.string) == ["2026-05-10"])
        #expect(daily.first?.valueKg == 80)
    }

    @Test func sevenWeighInsInARowAverageOverSevenDays() {
        let values = [80.0, 79.8, 79.9, 79.6, 79.7, 79.4, 79.5]
        let measurements = values.enumerated().map { F.weight($0.offset, T.key("2026-05-14").adding(days: $0.offset).string, $0.element) }
        let window = Trend.window(endingOn: T.key("2026-05-20"), dailyWeights: Trend.dailyWeights(measurements, calendar: calendar))
        #expect(T.close(window.averageKg, 79.7))
        #expect(window.daysWithData == 7)
        #expect(window.approximateCount == 0)
    }

    @Test func theWindowIsTheSevenCalendarDaysEndingOnTheDay() {
        let daily = Trend.dailyWeights([F.weight(1, "2026-05-13", 80)], calendar: calendar)
        #expect(Trend.window(endingOn: T.key("2026-05-12"), dailyWeights: daily).averageKg == nil) // not yet weighed
        #expect(Trend.window(endingOn: T.key("2026-05-13"), dailyWeights: daily).averageKg == 80)
        #expect(Trend.window(endingOn: T.key("2026-05-19"), dailyWeights: daily).averageKg == 80) // 13…19 May
        #expect(Trend.window(endingOn: T.key("2026-05-20"), dailyWeights: daily).averageKg == nil) // 14…20 May
        #expect(Trend.window(endingOn: T.key("2026-05-20"), dailyWeights: daily).daysWithData == 0)
    }

    @Test func gapsAreNotFilledIn() {
        let measurements = [F.weight(1, "2026-05-01", 80), F.weight(2, "2026-05-12", 78)]
        let series = Trend.rollingAverages(measurements, now: F.now, calendar: calendar)
        #expect(series.count == 20) // 1 … 20 May
        #expect(series.first?.day.string == "2026-05-01")
        #expect(series.last?.day.string == "2026-05-20")
        let averages = series.map(\.averageKg)
        #expect(averages[0..<7].allSatisfy { $0 == 80 }) // 1 … 7 May
        #expect(averages[7..<11].allSatisfy { $0 == nil }) // 8 … 11 May: nothing in the last 7 days
        #expect(averages[11..<18].allSatisfy { $0 == 78 }) // 12 … 18 May
        #expect(averages[18..<20].allSatisfy { $0 == nil }) // 19, 20 May
        // Days without a weigh-in have no value of their own.
        #expect(series.filter { $0.valueKg != nil }.map(\.day.string) == ["2026-05-01", "2026-05-12"])
        #expect(series.allSatisfy { $0.window.daysWithData <= 1 })
        #expect(series.map(\.id) == series.map(\.day))
    }

    @Test func partialWeeksAverageOnlyTheDaysThatHaveAWeighIn() {
        let measurements = [F.weight(1, "2026-05-14", 80), F.weight(2, "2026-05-17", 79), F.weight(3, "2026-05-20", 78)]
        let series = Trend.rollingAverages(measurements, now: F.now, calendar: calendar)
        #expect(series.map(\.averageKg) == [80, 80, 80, 79.5, 79.5, 79.5, 79])
        #expect(series.map(\.window.daysWithData) == [1, 1, 1, 2, 2, 2, 3])
        #expect(series.map(\.valueKg) == [80, nil, nil, 79, nil, nil, 78])
    }

    @Test func theSeriesRunsThroughALaterWeighInButTodaysNumbersIgnoreIt() {
        let measurements = [F.weight(1, "2026-05-18", 80), F.weight(2, "2026-05-19", 80), F.weight(3, "2026-05-25", 70)]
        let series = Trend.rollingAverages(measurements, now: F.now, calendar: calendar)
        #expect(series.first?.day.string == "2026-05-18")
        #expect(series.last?.day.string == "2026-05-25")
        #expect(series.last?.valueKg == 70)
        let summary = Trend.weightSummary(measurements: measurements, goal: nil, now: F.now, calendar: calendar)
        #expect(summary.currentAverageKg == 80)
        #expect(summary.current.measurementCount == 2)
        #expect(summary.lastWeighInDay?.string == "2026-05-19")
        #expect(summary.daysSinceLastWeighIn == 1)
    }

    @Test func noWeighInsGiveAnEmptySeries() {
        #expect(Trend.rollingAverages([], now: F.now, calendar: calendar).isEmpty)
        #expect(Trend.rollingAverages([F.waist(1, at: F.now, 90)], now: F.now, calendar: calendar).isEmpty)
        #expect(Trend.dailyWeights([], calendar: calendar).isEmpty)
        #expect(Trend.rollingAverages(dailyWeights: [], from: T.key("2026-05-02"), through: T.key("2026-05-01")).isEmpty)
        let empty = Trend.rollingAverages(dailyWeights: [], from: T.key("2026-05-01"), through: T.key("2026-05-03"))
        #expect(empty.count == 3)
        #expect(empty.allSatisfy { $0.averageKg == nil && $0.valueKg == nil })
    }

    @Test func approximateValuesAreUsedAndCounted() {
        let measurements = [
            F.weight(1, "2026-05-14", 80, approximate: true),
            F.weight(2, "2026-05-15", 82),
            F.weight(3, "2026-05-16", 81, approximate: true),
        ]
        let series = Trend.rollingAverages(measurements, now: F.now, calendar: calendar)
        #expect(series[0].averageKg == 80) // an approximate value on its own still gives an average
        #expect(series[0].daily?.isApproximate == true)
        #expect(series[1].daily?.isApproximate == false)
        #expect(series[2].averageKg == 81)
        #expect(series.map(\.window.approximateCount) == [1, 1, 2, 2, 2, 2, 2])
        #expect(series.map(\.window.measurementCount) == [1, 2, 3, 3, 3, 3, 3])
    }

    @Test func theSeriesMatchesTheWindowOfEveryDay() {
        // Irregular data: gaps, several weigh-ins a day, unsorted input.
        let measurements = [
            F.weight(1, "2026-04-02", 84.2), F.weight(2, "2026-04-03", 84.0), F.weight(3, "2026-04-03", 83.6),
            F.weight(4, "2026-04-09", 83.9), F.weight(5, "2026-04-20", 83.1), F.weight(6, "2026-04-21", 83.3),
            F.weight(7, "2026-04-27", 82.8), F.weight(8, "2026-05-10", 82.0), F.weight(9, "2026-05-11", 82.4),
        ].reversed()
        let daily = Trend.dailyWeights(Array(measurements), calendar: calendar)
        let series = Trend.rollingAverages(Array(measurements), now: F.now, calendar: calendar)
        #expect(series.count == 49) // 2 April … 20 May
        for point in series {
            #expect(point.window == Trend.window(endingOn: point.day, dailyWeights: daily))
            #expect(point.daily == daily.first { $0.day == point.day })
        }
        #expect(Trend.rollingAverages(dailyWeights: daily, from: T.key("2026-04-20"), through: T.key("2026-04-22")).map { $0.averageKg?.rounded3 } == [83.1, 83.2, 83.2])
    }

    @Test func theDayOfAWeighInDependsOnTheTimeZone() {
        let lateNight = F.weight(1, at: T.utc(2026, 5, 10, 22, 30), 80) // 01:30 on 11 May in Israel
        #expect(Trend.dailyWeights([lateNight], calendar: T.jerusalem).first?.day.string == "2026-05-11")
        #expect(Trend.dailyWeights([lateNight], calendar: T.utcCalendar).first?.day.string == "2026-05-10")
    }
}

private extension Double {
    /// Rounded to three decimals, to compare averages that are not exact in binary.
    var rounded3: Double { (self * 1_000).rounded() / 1_000 }
}

@Suite("Trend: weekly rate, needed rate and judgement")
struct TrendJudgementTests {
    typealias T = TimeFixtures
    private typealias F = TrendFixtures

    let calendar = TimeFixtures.jerusalem

    private func summary(_ measurements: [BodyMeasurementRecord], goal: GoalRecord? = nil, now: Date = TrendFixtures.now) -> WeightTrendSummary {
        Trend.weightSummary(measurements: measurements, goal: goal, now: now, calendar: calendar)
    }

    /// 14 daily weigh-ins, 7 … 20 May, losing 0.1 kg a day from 82.0: averages 81.7 then 81.0.
    private var losing: [BodyMeasurementRecord] { F.daily(from: "2026-05-07", count: 14, start: 82.0, step: -0.1) }

    // MARK: Weekly rate

    @Test func theRateIsThisWeeksAverageMinusLastWeeks() {
        let result = summary(losing)
        #expect(result.today.string == "2026-05-20")
        #expect(T.close(result.currentAverageKg, 81.0))
        #expect(T.close(result.previous.averageKg, 81.7))
        #expect(T.close(result.weeklyRateKg, -0.7))
        #expect(result.current.firstDay.string == "2026-05-14")
        #expect(result.previous.firstDay.string == "2026-05-07")
        #expect(result.previous.lastDay.string == "2026-05-13")
        #expect(result.current.daysWithData == 7)
        #expect(result.previous.daysWithData == 7)
        #expect(result.measurementsUsed == 14)
        #expect(result.approximateMeasurementsUsed == 0)
        #expect(result.lastWeighInDay?.string == "2026-05-20")
        #expect(result.daysSinceLastWeighIn == 0)
    }

    @Test func theRateIsPositiveWhenGaining() {
        let gaining = F.daily(from: "2026-05-07", count: 14, start: 70.0, step: 0.05)
        #expect(T.close(summary(gaining).weeklyRateKg, 0.35))
    }

    @Test func theRateWorksWithGapsWhenBothWeeksHaveTwoDays() {
        let measurements = [
            F.weight(1, "2026-05-08", 82.0), F.weight(2, "2026-05-12", 81.6),
            F.weight(3, "2026-05-15", 81.2), F.weight(4, "2026-05-19", 80.8),
        ]
        let result = summary(measurements)
        #expect(T.close(result.previous.averageKg, 81.8))
        #expect(T.close(result.currentAverageKg, 81.0))
        #expect(T.close(result.weeklyRateKg, -0.8))
    }

    @Test func aSingleWeighInGivesNoRate() {
        let result = summary([F.weight(1, "2026-05-20", 80)])
        #expect(result.currentAverageKg == 80)
        #expect(result.weeklyRateKg == nil)
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .tooFewWeighIns)
    }

    @Test func oneWeighInPerWeekGivesNoRate() {
        // Two weigh-ins a week apart would compare two raw values, which is exactly what the spec forbids.
        let result = summary([F.weight(1, "2026-05-13", 81), F.weight(2, "2026-05-20", 80)], goal: F.goal(min: 70, max: 72, date: F.sixWeeksLater))
        #expect(result.currentAverageKg == 80)
        #expect(result.previous.averageKg == 81)
        #expect(result.weeklyRateKg == nil)
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .tooFewWeighIns)
    }

    @Test func aFullCurrentWeekWithoutAWeekBeforeGivesNoRate() {
        let result = summary(F.daily(from: "2026-05-14", count: 7, start: 81, step: -0.1), goal: F.goal(min: 70, max: 72, date: F.sixWeeksLater))
        #expect(result.current.daysWithData == 7)
        #expect(result.previous.daysWithData == 0)
        #expect(result.weeklyRateKg == nil)
        #expect(result.neededWeeklyRateKg != nil) // the distance to the goal is known
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .tooFewWeighIns)
    }

    @Test func oneDayInThePreviousWeekIsNotEnough() {
        var measurements = F.daily(from: "2026-05-14", count: 7, start: 81, step: -0.1)
        measurements.append(F.weight(50, "2026-05-10", 82))
        let result = summary(measurements)
        #expect(result.previous.daysWithData == 1)
        #expect(result.previous.averageKg == 82)
        #expect(result.weeklyRateKg == nil)
    }

    @Test func noWeighInInTheLastSevenDaysMeansNoCurrentNumbers() {
        let old = F.daily(from: "2026-05-05", count: 6, start: 82, step: -0.1) // 5 … 10 May
        let result = summary(old, goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(result.currentAverageKg == nil)
        #expect(result.current.daysWithData == 0)
        #expect(result.weeklyRateKg == nil)
        #expect(result.kgToGoal == nil)
        #expect(result.neededWeeklyRateKg == nil)
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .noRecentWeighIns)
        #expect(result.lastWeighInDay?.string == "2026-05-10")
        #expect(result.daysSinceLastWeighIn == 10)
    }

    @Test func noWeighInsAtAll() {
        let result = summary([], goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(result.currentAverageKg == nil)
        #expect(result.weeklyRateKg == nil)
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .noRecentWeighIns)
        #expect(result.lastWeighInDay == nil)
        #expect(result.daysSinceLastWeighIn == nil)
        #expect(result.measurementsUsed == 0)
        #expect(result.goalMinKg == 76)
        #expect(result.goalMaxKg == 78)
        #expect(result.daysToTargetDate == 42)
    }

    // MARK: Needed rate

    @Test func theNeededRateAimsAtTheNearestEdgeOfTheRangeFromAbove() {
        let result = summary(losing, goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(result.daysToTargetDate == 42)
        #expect(T.close(result.kgToGoal, -3.0)) // 81.0 → 78
        #expect(T.close(result.neededWeeklyRateKg, -0.5))
        #expect(result.goalMinKg == 76)
        #expect(result.goalMaxKg == 78)
    }

    @Test func theNeededRateAimsAtTheNearestEdgeOfTheRangeFromBelow() {
        let result = summary(losing, goal: F.goal(min: 83, max: 85, date: T.local(2026, 6, 17, 8))) // 28 days
        #expect(result.daysToTargetDate == 28)
        #expect(T.close(result.kgToGoal, 2.0)) // 81.0 → 83
        #expect(T.close(result.neededWeeklyRateKg, 0.5))
    }

    @Test func theNeededRateIsZeroInsideTheRange() {
        for goal in [
            F.goal(min: 80, max: 82, date: F.sixWeeksLater),
            F.goal(min: 80, max: 82), // no date
            F.goal(min: 80, max: 82, date: T.local(2026, 1, 1)), // date passed
            F.goal(min: 82, max: 80, date: F.sixWeeksLater), // the wrong way round
        ] {
            let result = summary(losing, goal: goal)
            #expect(result.kgToGoal == 0)
            #expect(result.neededWeeklyRateKg == 0)
            #expect(result.judgement == .inRange)
            #expect(result.insufficiency == nil)
            #expect(result.goalMinKg == 80)
            #expect(result.goalMaxKg == 82)
            #expect(T.close(result.weeklyRateKg, -0.7)) // the rate is still reported
        }
    }

    @Test func theEdgesOfTheRangeAreInside() {
        // Seven days at exactly 78.0 and seven at 79.0 before.
        let measurements = F.daily(from: "2026-05-07", count: 7, start: 79, step: 0) + F.daily(from: "2026-05-14", count: 7, start: 78, step: 0).enumerated().map {
            F.weight(100 + $0.offset, at: $0.element.date, $0.element.value)
        }
        #expect(summary(measurements, goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater)).judgement == .inRange)
        #expect(summary(measurements, goal: F.goal(min: 78, max: 80, date: F.sixWeeksLater)).judgement == .inRange)
        #expect(summary(measurements, goal: F.goal(min: 76, max: 77.9, date: F.sixWeeksLater)).judgement != .inRange)
    }

    @Test func aGoalWithOneTargetWeightIsARangeOfOneValue() {
        let onlyMax = summary(losing, goal: F.goal(max: 78, date: F.sixWeeksLater))
        #expect(onlyMax.goalMinKg == 78)
        #expect(onlyMax.goalMaxKg == 78)
        #expect(T.close(onlyMax.neededWeeklyRateKg, -0.5))
        let onlyMin = summary(losing, goal: F.goal(min: 84, date: F.sixWeeksLater))
        #expect(onlyMin.goalMinKg == 84)
        #expect(onlyMin.goalMaxKg == 84)
        #expect(T.close(onlyMin.neededWeeklyRateKg, 0.5))
    }

    @Test func withoutATargetWeightThereIsNoNeededRate() {
        for goal in [nil, F.goal(), F.goal(date: F.sixWeeksLater), F.goal(min: .nan, max: .infinity, date: F.sixWeeksLater)] {
            let result = summary(losing, goal: goal)
            #expect(result.goalMinKg == nil)
            #expect(result.goalMaxKg == nil)
            #expect(result.kgToGoal == nil)
            #expect(result.neededWeeklyRateKg == nil)
            #expect(result.judgement == .insufficientData)
            #expect(result.insufficiency == .noGoal)
            #expect(T.close(result.weeklyRateKg, -0.7))
        }
    }

    @Test func withoutATargetDateThereIsNoNeededRate() {
        let result = summary(losing, goal: F.goal(min: 76, max: 78))
        #expect(T.close(result.kgToGoal, -3.0))
        #expect(result.daysToTargetDate == nil)
        #expect(result.neededWeeklyRateKg == nil)
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .noTargetDate)
    }

    @Test func aTargetDateOfTodayOrEarlierGivesNoNeededRate() {
        let today = summary(losing, goal: F.goal(min: 76, max: 78, date: T.local(2026, 5, 20, 23, 59)))
        #expect(today.daysToTargetDate == 0)
        #expect(today.neededWeeklyRateKg == nil)
        #expect(today.judgement == .insufficientData)
        #expect(today.insufficiency == .targetDatePassed)
        let past = summary(losing, goal: F.goal(min: 76, max: 78, date: T.local(2026, 5, 1)))
        #expect(past.daysToTargetDate == -19)
        #expect(past.neededWeeklyRateKg == nil)
        #expect(past.insufficiency == .targetDatePassed)
        let tomorrow = summary(losing, goal: F.goal(min: 76, max: 78, date: T.local(2026, 5, 21, 0, 1)))
        #expect(tomorrow.daysToTargetDate == 1)
        #expect(T.close(tomorrow.neededWeeklyRateKg, -21.0))
        #expect(tomorrow.judgement == .slowerThanNeeded)
    }

    // MARK: Judgement

    @Test func losingAtTheNeededRateIsOnTrack() {
        // 81.0 → 76.8 in six weeks needs -0.7 kg a week; the current rate is -0.7.
        let result = summary(losing, goal: F.goal(min: 75, max: 76.8, date: F.sixWeeksLater))
        #expect(T.close(result.neededWeeklyRateKg, -0.7))
        #expect(result.judgement == .onTrack)
        #expect(result.insufficiency == nil)
    }

    @Test func losingFasterThanNeeded() {
        // Needs -0.3 kg a week, loses 0.7.
        let result = summary(losing, goal: F.goal(min: 78, max: 79.2, date: F.sixWeeksLater))
        #expect(T.close(result.neededWeeklyRateKg, -0.3))
        #expect(result.judgement == .fasterThanNeeded)
    }

    @Test func losingSlowerThanNeeded() {
        // Needs -1.5 kg a week, loses 0.7.
        let result = summary(losing, goal: F.goal(min: 70, max: 72, date: F.sixWeeksLater))
        #expect(T.close(result.neededWeeklyRateKg, -1.5))
        #expect(result.judgement == .slowerThanNeeded)
    }

    @Test func gainingWhenTheGoalIsToLoseIsSlower() {
        let gaining = F.daily(from: "2026-05-07", count: 14, start: 80.0, step: 0.1)
        let result = summary(gaining, goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(T.close(result.weeklyRateKg, 0.7))
        #expect(result.judgement == .slowerThanNeeded)
    }

    @Test func standingStillIsSlower() {
        let flat = F.daily(from: "2026-05-07", count: 14, start: 81.0, step: 0)
        let result = summary(flat, goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(result.weeklyRateKg == 0)
        #expect(T.close(result.neededWeeklyRateKg, -0.5))
        #expect(result.judgement == .slowerThanNeeded)
    }

    @Test func aGoalToGainIsJudgedInItsOwnDirection() {
        // 14 days gaining 0.05 kg a day from 70.0: averages 70.15 then 70.5, rate +0.35.
        let gaining = F.daily(from: "2026-05-07", count: 14, start: 70.0, step: 0.05)
        let onTrack = summary(gaining, goal: F.goal(min: 72.6, max: 75, date: F.sixWeeksLater)) // needs +0.35
        #expect(T.close(onTrack.neededWeeklyRateKg, 0.35))
        #expect(onTrack.judgement == .onTrack)
        #expect(summary(gaining, goal: F.goal(min: 71.1, max: 75, date: F.sixWeeksLater)).judgement == .fasterThanNeeded) // needs +0.1
        #expect(summary(gaining, goal: F.goal(min: 76.5, max: 80, date: F.sixWeeksLater)).judgement == .slowerThanNeeded) // needs +1.0
        #expect(summary(losing, goal: F.goal(min: 84, max: 86, date: F.sixWeeksLater)).judgement == .slowerThanNeeded) // losing instead
    }

    @Test(arguments: [
        // needed, rate, expected. Tolerance is 25 % of the needed rate, at least 0.1 kg a week.
        (-1.0, -1.0, TrendJudgement.onTrack),
        (-1.0, -0.76, .onTrack),
        (-1.0, -0.74, .slowerThanNeeded),
        (-1.0, -1.24, .onTrack),
        (-1.0, -1.26, .fasterThanNeeded),
        (-1.0, 0.0, .slowerThanNeeded),
        (-1.0, 1.0, .slowerThanNeeded),
        (-0.2, -0.11, .onTrack),
        (-0.2, -0.09, .slowerThanNeeded),
        (-0.2, -0.29, .onTrack),
        (-0.2, -0.31, .fasterThanNeeded),
        (0.5, 0.5, .onTrack),
        (0.5, 0.63, .fasterThanNeeded),
        (0.5, 0.37, .slowerThanNeeded),
        (0.5, -0.5, .slowerThanNeeded),
        // A needed rate below the minimum tolerance: the direction still counts.
        (-0.05, 0.04, .slowerThanNeeded),
        (-0.05, 0.0, .slowerThanNeeded),
        (-0.05, 0.06, .slowerThanNeeded),
        (-0.05, -0.01, .onTrack),
        (-0.05, -0.15, .onTrack),
        (-0.05, -0.16, .fasterThanNeeded),
        (0.05, 0.0, .slowerThanNeeded),
        (0.05, -0.01, .slowerThanNeeded),
        (0.05, 0.01, .onTrack),
        (0.05, 0.16, .fasterThanNeeded),
        // Nothing needed: no direction, only the band around zero.
        (0.0, 0.0, .onTrack),
        (0.0, 0.09, .onTrack),
        (0.0, -0.09, .onTrack),
    ])
    func theToleranceBand(needed: Double, rate: Double, expected: TrendJudgement) {
        #expect(Trend.judge(rate: rate, needed: needed) == expected)
    }

    @Test func aSingleWeighInIsNeverJudgedEvenInsideTheRange() {
        let result = summary([F.weight(1, "2026-05-20", 77)], goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(result.currentAverageKg == 77)
        // The distance to the goal and the needed rate are not derived from one weigh-in either.
        #expect(result.kgToGoal == nil)
        #expect(result.neededWeeklyRateKg == nil)
        #expect(result.judgement == .insufficientData)
        #expect(result.insufficiency == .tooFewWeighIns)
        // Two days in the last week are enough to say "in range".
        let two = summary([F.weight(1, "2026-05-19", 77.5), F.weight(2, "2026-05-20", 77)], goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(two.judgement == .inRange)
        #expect(two.kgToGoal == 0)
        #expect(two.neededWeeklyRateKg == 0)
    }

    @Test func twoWeighInsOnTheSameDayAreStillOneDay() {
        let measurements = [F.weight(1, at: T.local(2026, 5, 20, 7), 77), F.weight(2, at: T.local(2026, 5, 20, 8), 77.4)]
        let result = summary(measurements, goal: F.goal(min: 76, max: 78, date: F.sixWeeksLater))
        #expect(result.current.daysWithData == 1)
        #expect(result.current.measurementCount == 2)
        #expect(result.judgement == .insufficientData)
    }

    @Test func approximateWeighInsAreUsedAndReported() {
        var measurements = losing
        for index in [0, 5, 9] { measurements[index].isApproximate = true }
        measurements.append(F.weight(90, "2026-05-01", 83, approximate: true)) // outside both windows
        let result = summary(measurements, goal: F.goal(min: 75, max: 76.8, date: F.sixWeeksLater))
        #expect(T.close(result.weeklyRateKg, -0.7)) // same numbers as without the flag
        #expect(result.judgement == .onTrack)
        #expect(result.measurementsUsed == 14)
        #expect(result.approximateMeasurementsUsed == 3)
        #expect(result.previous.approximateCount == 2)
        #expect(result.current.approximateCount == 1)
    }

    @Test func theResultDoesNotDependOnTheOrderOfTheInput() {
        let goal = F.goal(min: 76, max: 78, date: F.sixWeeksLater)
        var measurements = losing + [F.weight(40, at: T.local(2026, 5, 20, 21), 80.9), F.weight(41, at: T.local(2026, 5, 20, 21), 80.5)]
        let expected = summary(measurements, goal: goal)
        measurements.reverse()
        #expect(summary(measurements, goal: goal) == expected)
        measurements.swapAt(0, 7)
        measurements.swapAt(3, 12)
        #expect(summary(measurements, goal: goal) == expected)
        #expect(Trend.rollingAverages(measurements, now: F.now, calendar: calendar) == Trend.rollingAverages(losing + measurements.filter { $0.id == Fixed.uuid(4040) || $0.id == Fixed.uuid(4041) }, now: F.now, calendar: calendar))
    }

    @Test func judgementsHaveStableRawValues() {
        #expect(TrendJudgement.allCases.map(\.rawValue) == ["onTrack", "fasterThanNeeded", "slowerThanNeeded", "inRange", "insufficientData"])
        #expect(TrendInsufficiency.allCases.map(\.rawValue) == ["noRecentWeighIns", "tooFewWeighIns", "noGoal", "noTargetDate", "targetDatePassed"])
        requireSendable(WeightTrendSummary.self)
        requireSendable(WeightTrendPoint.self)
        requireSendable(WaistSummary.self)
    }
}

@Suite("Trend: clock changes in Israel")
struct TrendClockChangeTests {
    typealias T = TimeFixtures
    private typealias F = TrendFixtures

    let calendar = TimeFixtures.jerusalem

    @Test func theSevenDayWindowAcrossSpringForward() {
        // Now: Friday 27 March 2026 at noon. Current window 21 … 27 March, previous 14 … 20 March.
        let measurements = [
            F.weight(1, at: T.utc(2026, 3, 20, 21, 30), 90), // Friday 20 March 23:30 → previous window
            F.weight(2, at: T.utc(2026, 3, 20, 22, 30), 80), // Saturday 21 March 00:30 → current window
            F.weight(3, at: T.utc(2026, 3, 27, 0, 30), 82), // Friday 27 March 03:30, after the skipped hour
        ]
        let result = Trend.weightSummary(measurements: measurements, goal: nil, now: T.utc(2026, 3, 27, 9, 0), calendar: calendar)
        #expect(result.today.string == "2026-03-27")
        #expect(result.current.firstDay.string == "2026-03-21")
        #expect(result.current.daysWithData == 2)
        #expect(result.currentAverageKg == 81)
        #expect(result.previous.firstDay.string == "2026-03-14")
        #expect(result.previous.daysWithData == 1)
        #expect(result.previous.averageKg == 90)
        #expect(result.weeklyRateKg == nil) // one day in the previous window
    }

    @Test func aWeighInSevenRealDaysAgoCanStillBeInsideTheWindowInSpring() {
        // Saturday 28 March 00:30 summer time is only 6 days and 23 hours after Saturday 21 March 01:30
        // winter time... the window is counted in calendar days, so 21 March is 7 days back: outside.
        let now = T.utc(2026, 3, 27, 21, 30) // Saturday 28 March 00:30
        let old = F.weight(1, at: T.utc(2026, 3, 20, 23, 30), 80) // Saturday 21 March 01:30
        #expect(now.timeIntervalSince(old.date) < 7 * 24 * T.hour)
        let result = Trend.weightSummary(measurements: [old], goal: nil, now: now, calendar: calendar)
        #expect(result.today.string == "2026-03-28")
        #expect(result.current.firstDay.string == "2026-03-22")
        #expect(result.current.daysWithData == 0)
        #expect(result.previous.daysWithData == 1)
    }

    @Test func theSevenDayWindowAcrossFallBack() {
        // Now: Saturday 31 October 2026 at noon. Current window 25 … 31 October.
        let measurements = [
            F.weight(1, at: T.utc(2026, 10, 24, 20, 30), 70), // Saturday 24 October 23:30 → previous window
            F.weight(2, at: T.utc(2026, 10, 24, 22, 30), 80), // Sunday 01:30 summer time
            F.weight(3, at: T.utc(2026, 10, 24, 23, 30), 82), // Sunday 01:30 winter time, one hour later
            F.weight(4, at: T.utc(2026, 10, 25, 21, 30), 84), // Sunday 23:30, 24 hours after 00:30
            F.weight(5, at: T.utc(2026, 10, 25, 22, 30), 90), // Monday 00:30
        ]
        let now = T.utc(2026, 10, 31, 10, 0)
        let daily = Trend.dailyWeights(measurements, calendar: calendar)
        #expect(daily.map(\.day.string) == ["2026-10-24", "2026-10-25", "2026-10-26"])
        #expect(daily.map(\.measurementCount) == [1, 3, 1])
        #expect(daily.map(\.valueKg) == [70, 82, 90])
        let result = Trend.weightSummary(measurements: measurements, goal: nil, now: now, calendar: calendar)
        #expect(result.current.firstDay.string == "2026-10-25")
        #expect(result.current.daysWithData == 2)
        #expect(result.currentAverageKg == 86)
        #expect(result.previous.lastDay.string == "2026-10-24")
        #expect(result.previous.averageKg == 70)
    }

    @Test func theSeriesHasOnePointPerCalendarDayAcrossBothClockChanges() {
        let measurements = [
            F.weight(1, at: T.utc(2026, 3, 20, 5, 0), 80), F.weight(2, at: T.utc(2026, 3, 31, 5, 0), 79),
            F.weight(3, at: T.utc(2026, 10, 20, 5, 0), 78), F.weight(4, at: T.utc(2026, 10, 30, 5, 0), 77),
        ]
        let series = Trend.rollingAverages(measurements, now: T.utc(2026, 10, 30, 12, 0), calendar: calendar)
        #expect(series.count == 225) // 20 March … 30 October
        #expect(series.first?.day.string == "2026-03-20")
        #expect(series.last?.day.string == "2026-10-30")
        #expect(Set(series.map(\.day)).count == 225)
        #expect(zip(series, series.dropFirst()).allSatisfy { $0.day.next == $1.day })
        let byDay = Dictionary(uniqueKeysWithValues: series.map { ($0.day.string, $0.averageKg) })
        #expect(byDay["2026-03-26"] == 80) // the 7th day of the window that began on 20 March
        #expect(byDay["2026-03-27"] == .some(nil)) // the short Friday: the window is now 21 … 27 March
        #expect(byDay["2026-10-25"] == 78)
        #expect(byDay["2026-10-26"] == 78) // the window 20 … 26 October still holds the weigh-in
        #expect(byDay["2026-10-27"] == .some(nil))
    }

    @Test func daysToTheGoalDateAreCalendarDaysAcrossTheClockChanges() {
        // Spring: 20 March → 3 April is 14 days although one hour is missing.
        let spring = [F.weight(1, at: T.utc(2026, 3, 19, 5, 0), 80), F.weight(2, at: T.utc(2026, 3, 20, 5, 0), 80)]
        let springGoal = F.goal(min: 78, max: 79, date: T.utc(2026, 4, 2, 21, 30)) // 3 April 00:30 summer time
        let springResult = Trend.weightSummary(measurements: spring, goal: springGoal, now: T.utc(2026, 3, 20, 21, 30), calendar: calendar) // 20 March 23:30
        #expect(springResult.today.string == "2026-03-20")
        #expect(springResult.daysToTargetDate == 14)
        #expect(T.close(springResult.neededWeeklyRateKg, -0.5))
        // Autumn: 18 October → 1 November is 14 days although one hour is repeated.
        let autumn = [F.weight(1, at: T.utc(2026, 10, 17, 5, 0), 80), F.weight(2, at: T.utc(2026, 10, 18, 5, 0), 80)]
        let autumnGoal = F.goal(min: 81, max: 82, date: T.utc(2026, 11, 1, 21, 30)) // 1 November 23:30 winter time
        let autumnResult = Trend.weightSummary(measurements: autumn, goal: autumnGoal, now: T.utc(2026, 10, 17, 21, 30), calendar: calendar) // 18 October 00:30
        #expect(autumnResult.today.string == "2026-10-18")
        #expect(autumnResult.daysToTargetDate == 14)
        #expect(T.close(autumnResult.neededWeeklyRateKg, 0.5))
    }

    @Test func theWeeklyRateAcrossFallBackUsesTwoWholeCalendarWeeks() {
        // Daily weigh-ins at 07:00 local, 18 … 31 October, losing 0.1 kg a day.
        let measurements = F.daily(from: "2026-10-18", count: 14, start: 82.0, step: -0.1)
        let result = Trend.weightSummary(measurements: measurements, goal: nil, now: T.local(2026, 10, 31, 22), calendar: calendar)
        #expect(result.current.daysWithData == 7)
        #expect(result.previous.daysWithData == 7)
        #expect(result.previous.firstDay.string == "2026-10-18")
        #expect(T.close(result.weeklyRateKg, -0.7))
    }
}

@Suite("Trend: waist")
struct TrendWaistTests {
    typealias T = TimeFixtures
    private typealias F = TrendFixtures

    let calendar = TimeFixtures.jerusalem

    @Test func withoutAMeasurementOneIsDue() {
        let result = Trend.waistSummary(measurements: [], now: F.now, calendar: calendar)
        #expect(result.latest == nil)
        #expect(result.latestCm == nil)
        #expect(result.latestDay == nil)
        #expect(result.changeCm == nil)
        #expect(result.changeSinceFirstCm == nil)
        #expect(result.daysSinceLatest == nil)
        #expect(result.isDue)
        #expect(!result.usesApproximateValues)
    }

    @Test func latestValueAndChange() {
        let measurements = [
            F.waist(2, at: T.local(2026, 5, 10, 8), 91.5),
            F.waist(3, at: T.local(2026, 5, 17, 8), 91.0),
            F.waist(1, at: T.local(2026, 5, 3, 8), 92.0),
        ]
        let result = Trend.waistSummary(measurements: measurements, now: F.now, calendar: calendar)
        #expect(result.latestCm == 91.0)
        #expect(result.latest?.id == Fixed.uuid(5003))
        #expect(result.latestDay?.string == "2026-05-17")
        #expect(result.previous?.id == Fixed.uuid(5002))
        #expect(result.first?.id == Fixed.uuid(5001))
        #expect(result.changeCm == -0.5)
        #expect(result.changeSinceFirstCm == -1.0)
        #expect(result.daysSinceLatest == 3)
        #expect(!result.isDue)
    }

    @Test func aSingleMeasurementHasNoChange() {
        let result = Trend.waistSummary(measurements: [F.waist(1, at: T.local(2026, 5, 19, 8), 92)], now: F.now, calendar: calendar)
        #expect(result.latestCm == 92)
        #expect(result.previous == nil)
        #expect(result.first == nil)
        #expect(result.changeCm == nil)
        #expect(result.changeSinceFirstCm == nil)
        #expect(!result.isDue)
    }

    @Test func dueAfterSevenCalendarDays() {
        let measured = [F.waist(1, at: T.local(2026, 5, 13, 9), 92)] // a Wednesday morning
        func isDue(_ now: Date) -> Bool { Trend.waistSummary(measurements: measured, now: now, calendar: calendar).isDue }
        #expect(!isDue(T.local(2026, 5, 13, 9, 1)))
        #expect(!isDue(T.local(2026, 5, 19, 23, 59))) // 6 days later
        #expect(isDue(T.local(2026, 5, 20, 0, 1))) // the next Wednesday, before the hour it was measured at
        #expect(isDue(T.local(2026, 6, 20)))
        #expect(Trend.waistSummary(measurements: measured, now: T.local(2026, 5, 20, 0, 1), calendar: calendar).daysSinceLatest == 7)
        #expect(Trend.waistIntervalDays == 7)
    }

    @Test func measuringAgainOnTheSameDayDoesNotCountAsAChange() {
        let measurements = [
            F.waist(1, at: T.local(2026, 5, 10, 8), 92.0),
            F.waist(2, at: T.local(2026, 5, 17, 8), 91.2),
            F.waist(3, at: T.local(2026, 5, 17, 8, 5), 91.0), // corrected five minutes later
        ]
        let result = Trend.waistSummary(measurements: measurements, now: F.now, calendar: calendar)
        #expect(result.latestCm == 91.0)
        #expect(result.previous?.value == 92.0)
        #expect(result.changeCm == -1.0)
        #expect(result.changeSinceFirstCm == -1.0)
    }

    @Test func onlyFiniteWaistValuesAreRead() {
        let measurements = [
            F.weight(1, "2026-05-19", 80),
            F.waist(1, at: T.local(2026, 5, 3, 8), 92),
            F.waist(2, at: T.local(2026, 5, 18, 8), .nan),
        ]
        let result = Trend.waistSummary(measurements: measurements, now: F.now, calendar: calendar)
        #expect(result.latestCm == 92)
        #expect(result.isDue)
        #expect(Trend.waistSummary(measurements: [F.weight(1, "2026-05-19", 80)], now: F.now, calendar: calendar).latest == nil)
    }

    @Test func aMeasurementDatedAfterTodayIsNotDue() {
        let result = Trend.waistSummary(measurements: [F.waist(1, at: T.local(2026, 5, 22, 8), 92)], now: F.now, calendar: calendar)
        #expect(result.daysSinceLatest == -2)
        #expect(!result.isDue)
    }

    @Test func approximateValuesAreFlagged() {
        let exact = [F.waist(1, at: T.local(2026, 5, 10, 8), 92), F.waist(2, at: T.local(2026, 5, 17, 8), 91)]
        #expect(!Trend.waistSummary(measurements: exact, now: F.now, calendar: calendar).usesApproximateValues)
        let estimated = [F.waist(1, at: T.local(2026, 5, 10, 8), 92, approximate: true), F.waist(2, at: T.local(2026, 5, 17, 8), 91)]
        let result = Trend.waistSummary(measurements: estimated, now: F.now, calendar: calendar)
        #expect(result.usesApproximateValues)
        #expect(result.changeCm == -1)
    }

    @Test func dueIsCountedInCalendarDaysAcrossFallBack() {
        // Measured on Sunday 18 October at 08:00. The 25-hour Sunday a week later is day 7.
        let measured = [F.waist(1, at: T.utc(2026, 10, 18, 5, 0), 92)]
        func summary(_ now: Date) -> WaistSummary { Trend.waistSummary(measurements: measured, now: now, calendar: calendar) }
        #expect(!summary(T.utc(2026, 10, 24, 20, 59, 59)).isDue) // Saturday 23:59:59
        #expect(summary(T.utc(2026, 10, 24, 21, 0, 0)).isDue) // Sunday 00:00
        #expect(summary(T.utc(2026, 10, 24, 22, 30)).daysSinceLatest == 7) // first 01:30
        #expect(summary(T.utc(2026, 10, 24, 23, 30)).daysSinceLatest == 7) // second 01:30
        #expect(summary(T.utc(2026, 10, 25, 21, 30)).daysSinceLatest == 7) // Sunday 23:30
        #expect(summary(T.utc(2026, 10, 25, 22, 0)).daysSinceLatest == 8)
    }

    @Test func dueIsCountedInCalendarDaysAcrossSpringForward() {
        // Measured on Friday 20 March at 23:30. Friday 27 March, the 23-hour day, is day 7.
        let measured = [F.waist(1, at: T.utc(2026, 3, 20, 21, 30), 92)]
        func summary(_ now: Date) -> WaistSummary { Trend.waistSummary(measurements: measured, now: now, calendar: calendar) }
        #expect(summary(T.utc(2026, 3, 20, 21, 31)).daysSinceLatest == 0)
        #expect(!summary(T.utc(2026, 3, 26, 21, 59, 59)).isDue) // Thursday 23:59:59
        #expect(summary(T.utc(2026, 3, 26, 22, 0, 0)).isDue) // Friday 00:00, less than 6 days and 1 hour of real time later
        #expect(summary(T.utc(2026, 3, 27, 0, 0, 0)).daysSinceLatest == 7) // Friday 03:00
    }
}
