import Foundation
import Testing
@testable import LiftCore

/// Food items, days and goals for the nutrition tests.
private enum NutritionFixtures {
    static func item(_ number: Int, protein: Double? = nil, calories: Double? = nil, updatedAt: Date = Fixed.now) -> NutritionItemRecord {
        NutritionItemRecord(
            id: Fixed.uuid(6000 + number),
            name: "Item \(number)",
            proteinGrams: protein,
            calories: calories,
            loggedAt: Fixed.now,
            updatedAt: updatedAt
        )
    }

    static func day(_ number: Int, _ dayKey: String, steps: Int? = nil, items: [NutritionItemRecord] = []) -> DailyNutritionRecord {
        DailyNutritionRecord(id: Fixed.uuid(7000 + number), dayKey: dayKey, steps: steps, items: items, updatedAt: Fixed.now)
    }

    /// A day with a single item carrying the given totals.
    static func day(_ number: Int, _ dayKey: String, protein: Double?, calories: Double?, steps: Int? = nil) -> DailyNutritionRecord {
        day(number, dayKey, steps: steps, items: [item(number * 10, protein: protein, calories: calories)])
    }

    static func goal(protein: Double? = 160, calories: Double? = 2_200, steps: Int? = 8_000) -> GoalRecord {
        GoalRecord(id: Fixed.uuid(6999), dailyProteinGrams: protein, dailyCalories: calories, dailySteps: steps, updatedAt: Fixed.now)
    }
}

@Suite("Nutrition: one day against the targets")
struct NutritionDayTests {
    typealias T = TimeFixtures
    private typealias F = NutritionFixtures

    @Test func totalsAreTheSumOfTheItems() {
        let record = F.day(1, "2026-05-20", steps: 6_500, items: [
            F.item(1, protein: 40, calories: 600),
            F.item(2, protein: 35.5, calories: 450),
            F.item(3, protein: 30, calories: 500),
        ])
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.dayKey == "2026-05-20")
        #expect(summary.protein.total == 105.5)
        #expect(summary.calories.total == 1_550)
        #expect(summary.steps.total == 6_500)
        #expect(summary.stepCount == 6_500)
        #expect(summary.itemCount == 3)
        #expect(summary.itemsWithoutProtein == 0)
        #expect(summary.itemsWithoutCalories == 0)
        #expect(summary.protein.target == 160)
        #expect(summary.calories.target == 2_200)
        #expect(summary.steps.target == 8_000)
    }

    @Test func remainingIsWhatIsLeftToTheTarget() {
        let record = F.day(1, "2026-05-20", protein: 105.5, calories: 1_550, steps: 6_500)
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.protein.remaining == 54.5)
        #expect(summary.calories.remaining == 650)
        #expect(summary.steps.remaining == 1_500)
        #expect(summary.protein.excess == 0)
        #expect(summary.protein.isMet == false)
        #expect(T.close(summary.calories.fraction, 1_550.0 / 2_200.0))
        #expect(T.close(summary.steps.fraction, 0.8125))
    }

    @Test func aboveTheTargetNothingIsLeftAndTheExcessIsReported() {
        let record = F.day(1, "2026-05-20", protein: 180, calories: 2_500, steps: 12_000)
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.protein.remaining == 0)
        #expect(summary.protein.excess == 20)
        #expect(summary.protein.isMet == true)
        #expect(summary.calories.remaining == 0)
        #expect(summary.calories.excess == 300)
        #expect(summary.steps.excess == 4_000)
        #expect(summary.steps.fraction == 1.5)
    }

    @Test func exactlyTheTargetIsMet() {
        let summary = Nutrition.daySummary(for: F.day(1, "2026-05-20", protein: 160, calories: 2_200, steps: 8_000), goal: F.goal())
        for progress in [summary.protein, summary.calories, summary.steps] {
            #expect(progress.isMet == true)
            #expect(progress.remaining == 0)
            #expect(progress.excess == 0)
            #expect(progress.fraction == 1)
        }
    }

    @Test func anItemWithoutAValueIsNotCountedAsZero() {
        let record = F.day(1, "2026-05-20", items: [
            F.item(1, protein: 40, calories: nil),
            F.item(2, protein: nil, calories: 300),
            F.item(3, protein: 25, calories: 200),
            F.item(4),
        ])
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.protein.total == 65) // the sum of what is known
        #expect(summary.calories.total == 500)
        #expect(summary.itemCount == 4)
        #expect(summary.itemsWithoutProtein == 2) // so the total is a lower bound
        #expect(summary.itemsWithoutCalories == 2)
    }

    @Test func aDayWithOnlyUnknownValuesHasNoTotal() {
        let record = F.day(1, "2026-05-20", items: [F.item(1), F.item(2, calories: 300)])
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.protein.total == nil)
        #expect(!summary.protein.hasData)
        #expect(summary.calories.total == 300)
        #expect(summary.steps.total == nil)
        #expect(summary.stepCount == nil)
        #expect(summary.itemsWithoutProtein == 2)
    }

    @Test func aDayWithoutARecordIsBlankNotZero() {
        let other = F.day(1, "2026-05-19", protein: 100, calories: 1_000, steps: 5_000)
        let summary = Nutrition.daySummary(dayKey: "2026-05-20", records: [other], goal: F.goal())
        #expect(summary.dayKey == "2026-05-20")
        #expect(summary.itemCount == 0)
        for progress in [summary.protein, summary.calories, summary.steps] {
            #expect(progress.total == nil)
            #expect(!progress.hasData)
            #expect(progress.remaining == progress.target) // the whole target is left
            #expect(progress.excess == 0)
            #expect(progress.fraction == 0)
            #expect(progress.isMet == false)
        }
        #expect(Nutrition.daySummary(dayKey: "2026-05-20", records: [], goal: nil).protein.total == nil)
    }

    @Test func zeroIsAValue() {
        let record = F.day(1, "2026-05-20", steps: 0, items: [F.item(1, protein: 0, calories: 0)])
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.protein.total == 0)
        #expect(summary.protein.hasData)
        #expect(summary.calories.total == 0)
        #expect(summary.steps.total == 0)
        #expect(summary.stepCount == 0)
        #expect(summary.itemsWithoutProtein == 0)
        #expect(summary.protein.remaining == 160)
    }

    @Test func withoutAGoalThereAreTotalsButNoTargets() {
        let record = F.day(1, "2026-05-20", protein: 120, calories: 1_800, steps: 7_000)
        for goal in [nil, F.goal(protein: nil, calories: nil, steps: nil)] {
            let summary = Nutrition.daySummary(for: record, goal: goal)
            #expect(summary.protein.total == 120)
            #expect(summary.calories.total == 1_800)
            #expect(summary.steps.total == 7_000)
            for progress in [summary.protein, summary.calories, summary.steps] {
                #expect(progress.target == nil)
                #expect(progress.remaining == nil)
                #expect(progress.excess == nil)
                #expect(progress.fraction == nil)
                #expect(progress.isMet == nil)
            }
        }
    }

    @Test func aGoalMaySetOnlySomeTargets() {
        let record = F.day(1, "2026-05-20", protein: 120, calories: 1_800, steps: 7_000)
        let summary = Nutrition.daySummary(for: record, goal: F.goal(protein: 150, calories: nil, steps: nil))
        #expect(summary.protein.remaining == 30)
        #expect(summary.calories.remaining == nil)
        #expect(summary.steps.remaining == nil)
    }

    @Test(arguments: [0.0, -50.0, Double.nan, Double.infinity])
    func aTargetThatIsNotAPositiveNumberIsNotSet(target: Double) {
        let progress = NutritionProgress(total: 100, target: target)
        #expect(progress.target == nil)
        #expect(progress.remaining == nil)
        #expect(progress.fraction == nil)
        #expect(progress.isMet == nil)
        let summary = Nutrition.daySummary(
            for: F.day(1, "2026-05-20", protein: 100, calories: 100, steps: 100),
            goal: F.goal(protein: target, calories: target, steps: target.isFinite ? Int(target) : 0)
        )
        #expect(summary.protein.target == nil)
        #expect(summary.calories.target == nil)
        #expect(summary.steps.target == nil)
    }

    @Test func valuesThatAreNotNumbersAreMissing() {
        let record = F.day(1, "2026-05-20", items: [
            F.item(1, protein: .nan, calories: .infinity),
            F.item(2, protein: 30, calories: 400),
        ])
        let summary = Nutrition.daySummary(for: record, goal: F.goal())
        #expect(summary.protein.total == 30)
        #expect(summary.calories.total == 400)
        #expect(summary.itemsWithoutProtein == 1)
        #expect(summary.itemsWithoutCalories == 1)
        #expect(NutritionProgress(total: .nan, target: 100).total == nil)
        #expect(NutritionProgress(total: -.infinity, target: 100).remaining == 100)
    }

    @Test func severalRecordsForOneDayAreReadAsOneDay() {
        // The same day arrived twice after a sync: one shared item, one item each, different step counts.
        let shared = F.item(1, protein: 40, calories: 600)
        let first = F.day(1, "2026-05-20", steps: 4_000, items: [shared, F.item(2, protein: 20, calories: 200)])
        let second = F.day(2, "2026-05-20", steps: 6_500, items: [shared, F.item(3, protein: 30, calories: 300)])
        let unknownSteps = F.day(3, "2026-05-20")
        for records in [[first, second, unknownSteps], [unknownSteps, second, first]] {
            let summary = Nutrition.daySummary(dayKey: "2026-05-20", records: records, goal: F.goal())
            #expect(summary.itemCount == 3) // the shared item counts once
            #expect(summary.protein.total == 90)
            #expect(summary.calories.total == 1_100)
            #expect(summary.steps.total == 6_500) // the highest count, not the sum
        }
    }

    @Test func theNewestCopyOfAnItemWins() {
        let old = F.item(1, protein: 40, calories: 600, updatedAt: Fixed.time(-60))
        let edited = F.item(1, protein: 45, calories: 650, updatedAt: Fixed.time(60))
        let a = F.day(1, "2026-05-20", items: [old])
        let b = F.day(2, "2026-05-20", items: [edited])
        #expect(Nutrition.daySummary(dayKey: "2026-05-20", records: [a, b], goal: nil).protein.total == 45)
        #expect(Nutrition.daySummary(dayKey: "2026-05-20", records: [b, a], goal: nil).protein.total == 45)
        #expect(Nutrition.daySummary(dayKey: "2026-05-20", records: [b, a], goal: nil).itemCount == 1)
    }

    // MARK: Today

    @Test func todayIsTheLocalDayOfNow() {
        let records = [
            F.day(1, "2026-05-19", protein: 100, calories: 1_000),
            F.day(2, "2026-05-20", protein: 120, calories: 1_200),
            F.day(3, "2026-05-21", protein: 140, calories: 1_400),
        ]
        func protein(_ now: Date, _ calendar: Calendar = T.jerusalem) -> Double? {
            Nutrition.today(records: records, goal: F.goal(), now: now, calendar: calendar).protein.total
        }
        #expect(protein(T.local(2026, 5, 20, 12)) == 120)
        #expect(protein(T.local(2026, 5, 20, 23, 59, 59)) == 120)
        #expect(protein(T.local(2026, 5, 21, 0, 0, 0)) == 140) // a new day starts at local midnight
        // 21 May 00:30 in Israel is still 20 May in UTC and in Los Angeles.
        let instant = T.utc(2026, 5, 20, 21, 30)
        #expect(protein(instant) == 140)
        #expect(protein(instant, T.utcCalendar) == 120)
        #expect(protein(instant, T.losAngeles) == 120)
        #expect(Nutrition.today(records: records, goal: nil, now: instant, calendar: T.jerusalem).dayKey == "2026-05-21")
    }

    @Test func todayFollowsLocalMidnightAcrossTheClockChanges() {
        let records = [
            F.day(1, "2026-03-26", protein: 26, calories: 0), F.day(2, "2026-03-27", protein: 27, calories: 0),
            F.day(3, "2026-03-28", protein: 28, calories: 0),
            F.day(4, "2026-10-24", protein: 24, calories: 0), F.day(5, "2026-10-25", protein: 25, calories: 0),
            F.day(6, "2026-10-26", protein: 26.5, calories: 0),
        ]
        func protein(_ now: Date) -> Double? {
            Nutrition.today(records: records, goal: nil, now: now, calendar: T.jerusalem).protein.total
        }
        // Spring: Friday 27 March has 23 hours, 22:00Z … 21:00Z.
        #expect(protein(T.utc(2026, 3, 26, 21, 59, 59)) == 26)
        #expect(protein(T.utc(2026, 3, 26, 22, 0, 0)) == 27)
        #expect(protein(T.utc(2026, 3, 27, 20, 59, 59)) == 27)
        #expect(protein(T.utc(2026, 3, 27, 21, 0, 0)) == 28)
        // Autumn: Sunday 25 October has 25 hours, 21:00Z … 22:00Z.
        #expect(protein(T.utc(2026, 10, 24, 20, 59, 59)) == 24)
        #expect(protein(T.utc(2026, 10, 24, 21, 0, 0)) == 25)
        #expect(protein(T.utc(2026, 10, 24, 22, 30)) == 25) // first 01:30
        #expect(protein(T.utc(2026, 10, 24, 23, 30)) == 25) // second 01:30
        #expect(protein(T.utc(2026, 10, 25, 21, 59, 59)) == 25)
        #expect(protein(T.utc(2026, 10, 25, 22, 0, 0)) == 26.5)
    }

    @Test func nutritionValuesAreSendable() {
        requireSendable(NutritionProgress.self)
        requireSendable(NutritionDaySummary.self)
        requireSendable(NutritionAverages.self)
    }
}

@Suite("Nutrition: averages")
struct NutritionAverageTests {
    typealias T = TimeFixtures
    private typealias F = NutritionFixtures

    /// Sunday 17 May … Saturday 23 May 2026.
    let week = CalendarWeek(containing: TimeFixtures.key("2026-05-20"))

    @Test func theAverageOfAFullWeek() {
        let protein = [150.0, 160, 140, 170, 155, 165, 145]
        let records = protein.enumerated().map {
            F.day($0.offset, week.firstDay.adding(days: $0.offset).string, protein: $0.element, calories: 2_000 + Double($0.offset) * 100, steps: 7_000 + $0.offset * 1_000)
        }
        let averages = Nutrition.weekAverages(records: records, week: week)
        #expect(averages.firstDay.string == "2026-05-17")
        #expect(averages.lastDay.string == "2026-05-23")
        #expect(averages.dayCount == 7)
        #expect(T.close(averages.proteinGrams, 155))
        #expect(T.close(averages.calories, 2_300))
        #expect(T.close(averages.steps, 10_000))
        #expect(averages.proteinDays == 7)
        #expect(averages.calorieDays == 7)
        #expect(averages.stepDays == 7)
        #expect(averages.incompleteProteinDays == 0)
        #expect(averages.incompleteCalorieDays == 0)
    }

    @Test func daysWithoutARecordAreLeftOutNotCountedAsZero() {
        let records = [
            F.day(1, "2026-05-17", protein: 150, calories: 2_000, steps: 8_000),
            F.day(2, "2026-05-19", protein: 170, calories: 2_400, steps: 10_000),
        ]
        let averages = Nutrition.weekAverages(records: records, week: week)
        #expect(averages.proteinGrams == 160) // (150 + 170) / 2, not / 7
        #expect(averages.calories == 2_200)
        #expect(averages.steps == 9_000)
        #expect(averages.proteinDays == 2)
        #expect(averages.calorieDays == 2)
        #expect(averages.stepDays == 2)
        #expect(averages.dayCount == 7)
    }

    @Test func eachValueHasItsOwnDayCount() {
        let records = [
            F.day(1, "2026-05-17", steps: 8_000, items: [F.item(1, protein: 150, calories: nil)]),
            F.day(2, "2026-05-18", steps: nil, items: [F.item(2, protein: 170, calories: 2_000)]),
            F.day(3, "2026-05-19", steps: 6_000, items: []),
            F.day(4, "2026-05-20", steps: nil, items: [F.item(3)]),
        ]
        let averages = Nutrition.weekAverages(records: records, week: week)
        #expect(averages.proteinGrams == 160)
        #expect(averages.proteinDays == 2)
        #expect(averages.calories == 2_000)
        #expect(averages.calorieDays == 1)
        #expect(averages.steps == 7_000)
        #expect(averages.stepDays == 2)
    }

    @Test func aDayLoggedAsZeroCounts() {
        let records = [
            F.day(1, "2026-05-17", protein: 100, calories: 2_000, steps: 8_000),
            F.day(2, "2026-05-18", protein: 0, calories: 0, steps: 0),
        ]
        let averages = Nutrition.weekAverages(records: records, week: week)
        #expect(averages.proteinGrams == 50)
        #expect(averages.calories == 1_000)
        #expect(averages.steps == 4_000)
        #expect(averages.proteinDays == 2)
    }

    @Test func noRecordsGiveNoAverages() {
        let averages = Nutrition.weekAverages(records: [], week: week)
        #expect(averages.proteinGrams == nil)
        #expect(averages.calories == nil)
        #expect(averages.steps == nil)
        #expect(averages.proteinDays == 0)
        #expect(averages.calorieDays == 0)
        #expect(averages.stepDays == 0)
        #expect(averages.dayCount == 7)
    }

    @Test func daysWithIncompleteTotalsAreCounted() {
        let records = [
            F.day(1, "2026-05-17", items: [F.item(1, protein: 100, calories: 900), F.item(2, protein: nil, calories: 300)]),
            F.day(2, "2026-05-18", items: [F.item(3, protein: 140, calories: 1_800)]),
            F.day(3, "2026-05-19", items: [F.item(4, protein: 120, calories: nil), F.item(5)]),
        ]
        let averages = Nutrition.weekAverages(records: records, week: week)
        #expect(averages.proteinGrams == 120)
        #expect(averages.proteinDays == 3)
        #expect(averages.incompleteProteinDays == 2)
        #expect(averages.calories == 1_500)
        #expect(averages.calorieDays == 2)
        #expect(averages.incompleteCalorieDays == 0) // the day without any calorie value is not a calorie day
    }

    @Test func onlyDaysInsideTheSpanAreUsed() {
        let records = [
            F.day(1, "2026-05-16", protein: 999, calories: 9_999, steps: 99_999), // Saturday before
            F.day(2, "2026-05-17", protein: 100, calories: 2_000, steps: 5_000),
            F.day(3, "2026-05-23", protein: 200, calories: 2_400, steps: 7_000),
            F.day(4, "2026-05-24", protein: 999, calories: 9_999, steps: 99_999), // Sunday after
        ]
        let averages = Nutrition.weekAverages(records: records, week: week)
        #expect(averages.proteinGrams == 150)
        #expect(averages.calories == 2_200)
        #expect(averages.steps == 6_000)
        #expect(Nutrition.weekAverages(records: records, week: week.previous).proteinGrams == 999)
        #expect(Nutrition.weekAverages(records: records, week: week.next).proteinDays == 1)
    }

    @Test func theWeekFollowsTheFirstWeekday() {
        let records = [
            F.day(1, "2026-05-17", protein: 100, calories: 2_000), // Sunday
            F.day(2, "2026-05-18", protein: 200, calories: 2_400), // Monday
            F.day(3, "2026-05-24", protein: 300, calories: 3_000), // next Sunday
        ]
        let sundayFirst = CalendarWeek(containing: T.key("2026-05-20"), firstWeekday: 1)
        let mondayFirst = CalendarWeek(containing: T.key("2026-05-20"), firstWeekday: 2)
        #expect(Nutrition.weekAverages(records: records, week: sundayFirst).proteinGrams == 150) // 17 … 23 May
        #expect(Nutrition.weekAverages(records: records, week: mondayFirst).proteinGrams == 250) // 18 … 24 May
    }

    @Test func aWeekCanStopBeforeToday() {
        let records = [
            F.day(1, "2026-05-17", protein: 150, calories: 2_000),
            F.day(2, "2026-05-18", protein: 170, calories: 2_200),
            F.day(3, "2026-05-19", protein: 40, calories: 500), // today, still being logged
        ]
        let whole = Nutrition.weekAverages(records: records, week: week)
        #expect(whole.proteinGrams == 120)
        let untilYesterday = Nutrition.weekAverages(records: records, week: week, through: T.key("2026-05-18"))
        #expect(untilYesterday.proteinGrams == 160)
        #expect(untilYesterday.lastDay.string == "2026-05-18")
        #expect(untilYesterday.dayCount == 2)
        // A day after the week does not stretch it.
        #expect(Nutrition.weekAverages(records: records, week: week, through: T.key("2026-06-30")).lastDay.string == "2026-05-23")
        // A day before the week gives an empty span.
        let empty = Nutrition.weekAverages(records: records, week: week, through: T.key("2026-05-10"))
        #expect(empty.dayCount == 0)
        #expect(empty.proteinGrams == nil)
    }

    @Test func recordsWithAnInvalidDayKeyAreIgnored() {
        let records = [
            F.day(1, "2026-05-17", protein: 150, calories: 2_000, steps: 8_000),
            F.day(2, "2026-5-18", protein: 999, calories: 9_999, steps: 99_999),
            F.day(3, "", protein: 999, calories: 9_999, steps: 99_999),
            F.day(4, "2026-02-30", protein: 999, calories: 9_999, steps: 99_999),
            F.day(5, "yesterday", protein: 999, calories: 9_999, steps: 99_999),
        ]
        let averages = Nutrition.averages(records: records, from: T.key("2026-01-01"), through: T.key("2026-12-31"))
        #expect(averages.proteinGrams == 150)
        #expect(averages.proteinDays == 1)
        #expect(averages.steps == 8_000)
        #expect(averages.dayCount == 365)
    }

    @Test func duplicateRecordsCountAsOneDay() {
        let shared = F.item(1, protein: 100, calories: 1_000)
        let records = [
            F.day(1, "2026-05-17", steps: 4_000, items: [shared]),
            F.day(2, "2026-05-17", steps: 6_000, items: [shared, F.item(2, protein: 50, calories: 500)]),
            F.day(3, "2026-05-18", steps: 8_000, items: [F.item(3, protein: 250, calories: 2_500)]),
        ]
        for input in [records, Array(records.reversed())] {
            let averages = Nutrition.weekAverages(records: input, week: week)
            #expect(averages.proteinDays == 2)
            #expect(averages.proteinGrams == 200) // (150 + 250) / 2
            #expect(averages.calories == 2_000)
            #expect(averages.stepDays == 2)
            #expect(averages.steps == 7_000) // (6 000 + 8 000) / 2
        }
    }

    @Test func theLastSevenDaysEndOnTheGivenDay() {
        let records = [
            F.day(1, "2026-05-13", protein: 999, calories: 9_999), // 8 days back: outside
            F.day(2, "2026-05-14", protein: 100, calories: 2_000), // the first of the 7 days
            F.day(3, "2026-05-20", protein: 200, calories: 2_400), // the day itself
            F.day(4, "2026-05-21", protein: 999, calories: 9_999), // tomorrow: outside
        ]
        let averages = Nutrition.lastSevenDaysAverages(records: records, endingOn: T.key("2026-05-20"))
        #expect(averages.firstDay.string == "2026-05-14")
        #expect(averages.lastDay.string == "2026-05-20")
        #expect(averages.dayCount == 7)
        #expect(averages.proteinGrams == 150)
        #expect(averages.proteinDays == 2)
    }

    @Test func sevenDayAndWeekSpansAreCalendarDaysAcrossTheClockChanges() {
        // Spring: the week Sunday 22 … Saturday 28 March 2026 holds the 23-hour Friday.
        let springNow = T.utc(2026, 3, 27, 21, 30) // Saturday 28 March 00:30 summer time
        let springWeek = CalendarWeek(containing: springNow, calendar: T.jerusalem)
        #expect(springWeek.firstDay.string == "2026-03-22")
        let spring = (0..<9).map { F.day($0, T.key("2026-03-21").adding(days: $0).string, protein: Double(100 + $0), calories: 2_000) }
        let springAverages = Nutrition.weekAverages(records: spring, week: springWeek)
        #expect(springAverages.proteinDays == 7)
        #expect(T.close(springAverages.proteinGrams, 104)) // 101 … 107
        let lastSeven = Nutrition.lastSevenDaysAverages(records: spring, endingOn: DayKey(springNow, calendar: T.jerusalem))
        #expect(lastSeven.firstDay.string == "2026-03-22")
        #expect(lastSeven.proteinDays == 7)

        // Autumn: the week Sunday 25 … Saturday 31 October 2026 starts with the 25-hour Sunday.
        let autumnNow = T.utc(2026, 10, 24, 23, 30) // the second 01:30 on Sunday 25 October
        let autumnWeek = CalendarWeek(containing: autumnNow, calendar: T.jerusalem)
        #expect(autumnWeek.firstDay.string == "2026-10-25")
        #expect(autumnWeek.lastDay.string == "2026-10-31")
        let autumn = (0..<9).map { F.day($0, T.key("2026-10-24").adding(days: $0).string, protein: Double(100 + $0), calories: 2_000) }
        let autumnAverages = Nutrition.weekAverages(records: autumn, week: autumnWeek)
        #expect(autumnAverages.proteinDays == 7)
        #expect(T.close(autumnAverages.proteinGrams, 104))
        let before = Nutrition.lastSevenDaysAverages(records: autumn, endingOn: DayKey(T.utc(2026, 10, 24, 20, 59, 59), calendar: T.jerusalem))
        #expect(before.lastDay.string == "2026-10-24")
        #expect(before.proteinDays == 1)
        #expect(before.proteinGrams == 100)
    }
}
