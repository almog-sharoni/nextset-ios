import Foundation
import Testing
@testable import LiftCore

/// Sunday 15 March 2026, 9:00 in Israel. The clocks there move forward on Friday 27 March.
private enum R {
    typealias T = TimeFixtures
    typealias S = ScheduleFixtures

    static let now = T.local(2026, 3, 15, 9)

    static func item(_ number: Int) -> PlanItemRecord {
        PlanItemRecord(id: Fixed.uuid(2100 + number), exerciseID: Fixed.uuid(2200 + number), order: 0, plannedSets: 3, updatedAt: Fixed.now)
    }

    /// The example plan with one exercise per day.
    static var days: [PlanDayRecord] {
        S.exampleDays.enumerated().map { index, day in
            var day = day
            day.items = [item(index)]
            return day
        }
    }

    static var plan: PlanRecord { S.plan(days) }

    static let training = ReminderChoices(trainingOn: true, trainingMinutes: 17 * 60 + 30)
    static let weighIn = ReminderChoices(weighInOn: true)
    static let both = ReminderChoices(trainingOn: true, trainingMinutes: 17 * 60 + 30, weighInOn: true)

    static func plan(
        _ choices: ReminderChoices, plan: PlanRecord? = R.plan, workouts: [WorkoutRecord] = [],
        weighIns: [BodyMeasurementRecord] = [], now: Date = R.now, calendar: Calendar = T.jerusalem,
        firstWeekday: Int = 1, limit: Int = ReminderSchedule.limit
    ) -> [PlannedReminder] {
        ReminderSchedule.reminders(
            choices: choices, plan: plan, workouts: workouts, weighIns: weighIns, now: now,
            calendar: calendar, firstWeekday: firstWeekday, limit: limit
        )
    }

    static func days(_ reminders: [PlannedReminder]) -> [String] { reminders.map(\.day.string) }

    static func weight(_ number: Int, _ date: Date, kind: MeasurementKind = .weight) -> BodyMeasurementRecord {
        BodyMeasurementRecord(id: Fixed.uuid(2300 + number), date: date, kind: kind, value: 80, updatedAt: Fixed.now)
    }
}

@Suite("Reminders: which days")
struct ReminderDaysTests {
    typealias T = TimeFixtures
    typealias S = ScheduleFixtures

    @Test func nothingWhenEverythingIsOff() {
        #expect(R.plan(ReminderChoices()).isEmpty)
    }

    @Test func trainingOnPlannedDaysOfTwoWeeks() {
        let reminders = R.plan(R.training)
        #expect(R.days(reminders) == [
            "2026-03-15", "2026-03-16", "2026-03-18", "2026-03-19",
            "2026-03-22", "2026-03-23", "2026-03-25", "2026-03-26",
        ])
        #expect(reminders.map { $0.planDay?.name } == ["Upper A", "Lower A", "Upper B", "Lower B", "Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(reminders.allSatisfy { $0.hour == 17 && $0.minute == 30 && $0.kind == .training && !$0.isDeload })
        #expect(reminders.first?.date == T.local(2026, 3, 15, 17, 30))
        #expect(reminders.first?.identifier == "reminder.training.2026-03-15")
    }

    @Test func todayIsLeftOutOnceItsTimeHasPassed() {
        #expect(R.days(R.plan(R.training, now: T.local(2026, 3, 15, 17, 30))).first == "2026-03-16")
        #expect(R.days(R.plan(R.training, now: T.local(2026, 3, 15, 17, 29))).first == "2026-03-15")
    }

    @Test(arguments: [true, false])
    func noneOnADayAWorkoutWasStarted(finished: Bool) {
        let start = T.local(2026, 3, 15, 8)
        // Any workout counts, also one that is not from the plan.
        let workout = finished ? S.done(1, nil, start: start) : S.open(1, nil, start: start)
        #expect(R.days(R.plan(R.training, workouts: [workout])).first == "2026-03-16")
    }

    @Test func aWorkoutStartedYesterdayDoesNotSilenceToday() {
        let workout = S.open(1, S.upperA, start: T.local(2026, 3, 14, 23, 50))
        #expect(R.days(R.plan(R.training, workouts: [workout])).first == "2026-03-15")
    }

    @Test func aPlanDayDoneAheadIsNotAskedForAgainThatWeek() {
        // Upper B (Wednesday) was done on Sunday: not on the 18th, but again on the 25th.
        let workout = S.done(1, S.upperB, start: T.local(2026, 3, 15, 7))
        let days = R.days(R.plan(R.training, workouts: [workout]))
        #expect(!days.contains("2026-03-18"))
        #expect(days.contains("2026-03-25"))
    }

    @Test func theWeekFollowsTheFirstWeekday() {
        // With weeks that start on Monday, Sunday the 15th ends the week of the 9th: Upper B done then
        // does not count for Wednesday the 18th.
        let workout = S.done(1, S.upperB, start: T.local(2026, 3, 15, 7))
        #expect(R.days(R.plan(R.training, workouts: [workout], firstWeekday: 2)).contains("2026-03-18"))
    }

    @Test func aDayThatPassedIsNotMovedOrRepeated() {
        // Tuesday, nothing done on Sunday and Monday.
        let reminders = R.plan(R.training, now: T.local(2026, 3, 17, 9))
        #expect(R.days(reminders).prefix(2) == ["2026-03-18", "2026-03-19"])
        #expect(reminders.first?.planDay?.name == "Upper B")
    }

    @Test func planWithoutFixedDaysOrExercisesGivesNothing() {
        let anyDay = S.plan([R.days[0]].map { day in
            var day = day
            day.weekday = nil
            return day
        })
        #expect(R.plan(R.training, plan: anyDay).isEmpty)
        #expect(R.plan(R.training, plan: S.examplePlan).isEmpty)
        #expect(R.plan(R.training, plan: nil).isEmpty)
        #expect(!ReminderSchedule.hasFixedDays(anyDay))
        #expect(!ReminderSchedule.hasFixedDays(S.examplePlan))
        #expect(!ReminderSchedule.hasFixedDays(nil))
        #expect(ReminderSchedule.hasFixedDays(R.plan))
    }

    @Test func aChangedPlanDayMovesTheReminders() {
        var days = R.days
        days[0].weekday = 3
        #expect(R.days(R.plan(R.training, plan: S.plan(days))).prefix(2) == ["2026-03-16", "2026-03-17"])
    }

    @Test func twoWorkoutsOnOneWeekdayGiveOneReminder() {
        var days = R.days
        days[1].weekday = 1
        let first = R.plan(R.training, plan: S.plan(days)).filter { $0.day.string == "2026-03-15" }
        #expect(first.map { $0.planDay?.name } == ["Upper A"])
        // With the first one done this week, the second is the one of that day.
        let done = S.done(1, S.upperA, start: T.local(2026, 3, 14, 7))
        let started = R.plan(
            R.training, plan: S.plan(days), workouts: [done], now: T.local(2026, 3, 15, 9), firstWeekday: 7
        ).filter { $0.day.string == "2026-03-15" }
        #expect(started.map { $0.planDay?.name } == ["Lower A"])
    }

    @Test func lighterWeekIsMarked() {
        let plan = S.plan(R.days, blockStartDate: T.local(2026, 3, 15), blockLengthWeeks: 4, deloadEveryWeeks: 2)
        let reminders = R.plan(R.training, plan: plan)
        #expect(reminders.filter(\.isDeload).map(\.day.string) == ["2026-03-22", "2026-03-23", "2026-03-25", "2026-03-26"])
    }

    @Test func weighInOnTuesdayAndFriday() {
        let reminders = R.plan(R.weighIn)
        #expect(R.days(reminders) == ["2026-03-17", "2026-03-20", "2026-03-24", "2026-03-27"])
        #expect(reminders.allSatisfy { $0.hour == 7 && $0.minute == 0 && $0.planDay == nil })
        #expect(reminders.first?.identifier == "reminder.weighIn.2026-03-17")
    }

    @Test func noWeighInReminderForADayThatHasOne() {
        let weighIns = [
            R.weight(1, T.local(2026, 3, 17, 0, 5)),
            // A waist measurement is not a weigh-in.
            R.weight(2, T.local(2026, 3, 20, 6), kind: .waist),
        ]
        #expect(R.days(R.plan(R.weighIn, weighIns: weighIns)) == ["2026-03-20", "2026-03-24", "2026-03-27"])
    }

    @Test func bothKindsAreSortedByTime() {
        let reminders = R.plan(R.both)
        #expect(reminders.count == 12)
        #expect(reminders.map(\.date) == reminders.map(\.date).sorted())
    }

    @Test func everyDayOfBothStaysWithinTheLimit() {
        var days = R.days
        for weekday in 1...7 {
            var day = days[0]
            day.id = Fixed.uuid(2400 + weekday)
            day.weekday = weekday
            days.append(day)
        }
        let choices = ReminderChoices(
            trainingOn: true, weighInOn: true, weighInWeekdays: Set(1...7)
        )
        let reminders = R.plan(choices, plan: S.plan(days), now: T.local(2026, 3, 15, 0, 1))
        #expect(reminders.count == 28)
        #expect(ReminderSchedule.limit == 28)
        #expect(Set(reminders.map(\.identifier)).count == 28)
        #expect(R.plan(choices, plan: S.plan(days), limit: 5).count == 5)
        #expect(R.plan(choices, plan: S.plan(days), limit: -1).isEmpty)
    }
}

@Suite("Reminders: clocks and time zones")
struct ReminderClockTests {
    typealias T = TimeFixtures

    @Test func theWallClockTimeStaysAcrossAClockChange() {
        let reminders = R.plan(ReminderChoices(weighInOn: true, weighInWeekdays: Set(1...7)))
        #expect(reminders.count == 13)
        #expect(reminders.allSatisfy { $0.hour == 7 && $0.minute == 0 })
        #expect(Set(reminders.map(\.day)).count == 13)
    }

    @Test func aTimeTheClocksSkipMovesToOneThatExists() {
        let choices = ReminderChoices(weighInOn: true, weighInMinutes: 2 * 60 + 30, weighInWeekdays: [6])
        let skipped = R.plan(choices).first { $0.day.string == "2026-03-27" }
        #expect(skipped?.hour == 3)
    }

    @Test func theTimeZoneDecidesWhichDayItIs() {
        // 23:30 on Sunday in Los Angeles is Monday morning in Israel.
        let now = T.local(2026, 3, 15, 23, 30, in: T.losAngeles)
        #expect(R.days(R.plan(R.training, now: now, calendar: T.losAngeles)).first == "2026-03-16")
        let inIsrael = R.plan(R.training, now: now)
        #expect(R.days(inIsrael).first == "2026-03-16")
        #expect(inIsrael.first?.date == T.local(2026, 3, 16, 17, 30))
    }

    @Test func aWorkoutBelongsToTheDayOfTheTimeZone() {
        // Started 01:00 on Monday in Israel, which is still Sunday in Los Angeles.
        let workout = ScheduleFixtures.open(1, nil, start: T.local(2026, 3, 16, 1))
        let now = T.local(2026, 3, 16, 9)
        #expect(R.days(R.plan(R.training, workouts: [workout], now: now)).first == "2026-03-18")
    }
}

@Suite("Reminders: choices")
struct ReminderChoicesTests {
    typealias T = TimeFixtures
    typealias S = ScheduleFixtures

    @Test func offWithSevenOClockOnTuesdayAndFriday() {
        let choices = ReminderChoices()
        #expect(!choices.trainingOn && !choices.weighInOn)
        #expect(choices.weighInMinutes == 420)
        #expect(choices.weighInWeekdays == [3, 6])
    }

    @Test func theLastChosenDayStays() {
        #expect(ReminderChoices.toggling(3, in: [3, 6]) == [6])
        #expect(ReminderChoices.toggling(6, in: [6]) == [6])
        #expect(ReminderChoices.toggling(1, in: [6]) == [1, 6])
        #expect(ReminderChoices.toggling(8, in: [6]) == [6])
    }

    private func history(_ starts: [(Int, Int)]) -> [WorkoutRecord] {
        starts.enumerated().map { index, time in
            S.done(index, nil, start: T.local(2026, 3, 1 + index, time.0, time.1))
        }
    }

    private func suggestion(_ starts: [(Int, Int)]) -> Int {
        ReminderSchedule.suggestedTrainingMinutes(history: history(starts), calendar: T.jerusalem)
    }

    @Test func fiveOClockWithLittleHistory() {
        #expect(suggestion([]) == 17 * 60)
        #expect(suggestion([(8, 0), (8, 0), (8, 0)]) == 17 * 60)
    }

    @Test func oneHourBeforeTheMiddleStartRoundedToAQuarter() {
        // Middle of 18:00, 18:20, 18:40, 19:00 is 18:30.
        #expect(suggestion([(18, 0), (19, 0), (18, 40), (18, 20)]) == 17 * 60 + 30)
        // Five: the middle one, 7:10, gives 6:10, rounded to 6:15.
        #expect(suggestion([(7, 0), (7, 10), (7, 20), (6, 0), (20, 0)]) == 6 * 60 + 15)
    }

    @Test func onlyTheLastEightCount() {
        // Four old morning workouts, then eight evening ones.
        #expect(suggestion(Array(repeating: (7, 0), count: 4) + Array(repeating: (19, 0), count: 8)) == 18 * 60)
    }

    @Test func staysWithinTheDay() {
        #expect(suggestion(Array(repeating: (0, 20), count: 4)) == 0)
    }

    @Test func identifiersSayKindAndDay() {
        #expect(PlannedReminder.kind(ofIdentifier: "reminder.training.2026-03-15") == .training)
        #expect(PlannedReminder.kind(ofIdentifier: "reminder.weighIn.2026-03-15") == .weighIn)
        #expect(PlannedReminder.kind(ofIdentifier: "nextset.restTimer.end") == nil)
        #expect(PlannedReminder.day(ofIdentifier: "reminder.weighIn.2026-03-15") == T.key("2026-03-15"))
        #expect(PlannedReminder.day(ofIdentifier: "nextset.restTimer.end") == nil)
    }
}
