import Foundation
import Testing
@testable import LiftCore

// The week used throughout: Sunday 3 May … Saturday 9 May 2026, Israel time (UTC+3).
// Example plan: Upper A on Sunday, Lower A on Monday, Upper B on Wednesday, Lower B on Thursday.

@Suite("Schedule: week status")
struct ScheduleWeekStatusTests {
    typealias T = TimeFixtures
    typealias F = ScheduleFixtures

    let calendar = TimeFixtures.jerusalem
    let plan = ScheduleFixtures.examplePlan

    private func status(_ workouts: [WorkoutRecord], now: Date, firstWeekday: Int = 1) -> [PlanDayStatus] {
        Schedule.weekStatus(plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday)
    }

    @Test func everyPlanDayIsOpenAtTheStartOfTheWeek() {
        let statuses = status([], now: T.local(2026, 5, 3, 8))
        #expect(statuses.map(\.planDay.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(statuses.map(\.id) == [F.upperA, F.lowerA, F.upperB, F.lowerB])
        #expect(statuses.allSatisfy { $0.state == .open })
        #expect(statuses.allSatisfy { $0.workoutID == nil && $0.openWorkoutID == nil && $0.doneWorkoutIDs.isEmpty })
        #expect(statuses.map { $0.scheduledDay?.string } == ["2026-05-03", "2026-05-04", "2026-05-06", "2026-05-07"])
        #expect(statuses.map(\.isScheduledToday) == [true, false, false, false])
        #expect(statuses.map(\.isDueToday) == [true, false, false, false])
        #expect(statuses.allSatisfy { !$0.isMissed && !$0.isDoneThisWeek })
    }

    @Test func aFinishedWorkoutMarksItsPlanDayDone() {
        let workout = F.done(1, F.upperA, start: T.local(2026, 5, 3, 18))
        let statuses = status([workout], now: T.local(2026, 5, 3, 20))
        #expect(statuses[0].state == .done)
        #expect(statuses[0].workoutID == workout.id)
        #expect(statuses[0].doneWorkoutIDs == [workout.id])
        #expect(statuses[0].openWorkoutID == nil)
        #expect(statuses[0].isDoneThisWeek)
        #expect(statuses[0].isScheduledToday)
        #expect(!statuses[0].isDueToday)
        #expect(statuses[1...].allSatisfy { $0.state == .open })
    }

    @Test func anOpenWorkoutMarksItsPlanDayInProgress() {
        let workout = F.open(1, F.lowerA, start: T.local(2026, 5, 4, 18))
        let statuses = status([workout], now: T.local(2026, 5, 4, 18, 30))
        #expect(statuses[1].state == .inProgress)
        #expect(statuses[1].workoutID == workout.id)
        #expect(statuses[1].openWorkoutID == workout.id)
        #expect(statuses[1].doneWorkoutIDs.isEmpty)
        #expect(statuses[1].isDueToday)
        #expect(!statuses[1].isMissed)
        #expect(statuses[0].state == .open)
    }

    @Test func aWorkoutFinishedLastWeekDoesNotCount() {
        let lastSunday = F.done(1, F.upperA, start: T.local(2026, 4, 26, 18))
        let lastSaturday = F.done(2, F.lowerB, start: T.local(2026, 5, 2, 23, 0), minutes: 30)
        let statuses = status([lastSunday, lastSaturday], now: T.local(2026, 5, 3, 8))
        #expect(statuses.allSatisfy { $0.state == .open && $0.doneWorkoutIDs.isEmpty })
    }

    @Test func aPlanDayCanBeDoneOnAnyDayOfTheWeek() {
        // Thursday's Lower B done on Tuesday.
        let workout = F.done(1, F.lowerB, start: T.local(2026, 5, 5, 17))
        let statuses = status([workout], now: T.local(2026, 5, 6, 9))
        #expect(statuses[3].state == .done)
        #expect(statuses[3].workoutID == workout.id)
        #expect(statuses[3].scheduledDay?.string == "2026-05-07")
        // On Thursday itself it is no longer due.
        let thursday = status([workout], now: T.local(2026, 5, 7, 9))
        #expect(thursday[3].isScheduledToday)
        #expect(!thursday[3].isDueToday)
    }

    @Test func workoutsOutsideThePlanAreIgnored() {
        let free = F.done(1, nil, start: T.local(2026, 5, 3, 18))
        let otherPlan = F.done(2, Fixed.uuid(9999), start: T.local(2026, 5, 3, 19))
        let openFree = F.open(3, nil, start: T.local(2026, 5, 3, 20))
        let statuses = status([free, otherPlan, openFree], now: T.local(2026, 5, 3, 21))
        #expect(statuses.allSatisfy { $0.state == .open && $0.workoutID == nil })
    }

    @Test func severalFinishedWorkoutsOfOnePlanDayAreListedOldestFirst() {
        let first = F.done(1, F.upperA, start: T.local(2026, 5, 3, 18))
        let second = F.done(2, F.upperA, start: T.local(2026, 5, 5, 18))
        for workouts in [[first, second], [second, first]] {
            let statuses = status(workouts, now: T.local(2026, 5, 6, 9))
            #expect(statuses[0].state == .done)
            #expect(statuses[0].doneWorkoutIDs == [first.id, second.id])
            #expect(statuses[0].workoutID == second.id)
        }
    }

    @Test func inProgressWinsOverDone() {
        let finished = F.done(1, F.upperA, start: T.local(2026, 5, 3, 8))
        let again = F.open(2, F.upperA, start: T.local(2026, 5, 3, 18))
        let statuses = status([finished, again], now: T.local(2026, 5, 3, 18, 30))
        #expect(statuses[0].state == .inProgress)
        #expect(statuses[0].workoutID == again.id)
        #expect(statuses[0].openWorkoutID == again.id)
        #expect(statuses[0].doneWorkoutIDs == [finished.id])
        #expect(statuses[0].isDoneThisWeek)
        #expect(!statuses[0].isDueToday) // already finished once this week
    }

    @Test func anOpenWorkoutFromLastWeekIsStillInProgress() {
        let forgotten = F.open(1, F.upperA, start: T.local(2026, 4, 26, 18))
        let statuses = status([forgotten], now: T.local(2026, 5, 5, 9))
        #expect(statuses[0].state == .inProgress)
        #expect(statuses[0].openWorkoutID == forgotten.id)
        #expect(!statuses[0].isDoneThisWeek)
        #expect(!statuses[0].isMissed)
    }

    @Test func theNewestOpenWorkoutIsUsedWhenThereAreSeveral() {
        let older = F.open(1, F.upperA, start: T.local(2026, 5, 3, 8))
        let newer = F.open(2, F.upperA, start: T.local(2026, 5, 3, 18))
        #expect(status([older, newer], now: T.local(2026, 5, 3, 19))[0].openWorkoutID == newer.id)
        #expect(status([newer, older], now: T.local(2026, 5, 3, 19))[0].openWorkoutID == newer.id)
    }

    @Test func planDaysWhoseDayHasPassedAreMissedUntilStarted() {
        let tuesday = T.local(2026, 5, 5, 9)
        #expect(status([], now: tuesday).map(\.isMissed) == [true, true, false, false])
        let started = F.open(1, F.lowerA, start: T.local(2026, 5, 5, 8))
        #expect(status([started], now: tuesday).map(\.isMissed) == [true, false, false, false])
        let finished = F.done(2, F.upperA, start: T.local(2026, 5, 4, 8))
        #expect(status([finished], now: tuesday).map(\.isMissed) == [false, true, false, false])
    }

    @Test func planDaysFollowSortOrderNotArrayOrder() {
        let shuffled = F.plan([F.exampleDays[2], F.exampleDays[0], F.exampleDays[3], F.exampleDays[1]])
        let statuses = Schedule.weekStatus(plan: shuffled, workouts: [], now: T.local(2026, 5, 3, 8), calendar: calendar)
        #expect(statuses.map(\.planDay.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
    }

    @Test func noPlanOrAnEmptyPlanGivesNoStatuses() {
        let now = T.local(2026, 5, 3, 8)
        let workout = F.done(1, F.upperA, start: now)
        #expect(Schedule.weekStatus(plan: nil, workouts: [workout], now: now, calendar: calendar).isEmpty)
        #expect(Schedule.weekStatus(plan: F.plan([]), workouts: [workout], now: now, calendar: calendar).isEmpty)
    }

    // MARK: First weekday Sunday and Monday

    @Test func sundayStartsANewWeekWhenWeeksStartOnSunday() {
        let monday = F.done(1, F.lowerA, start: T.local(2026, 5, 4, 18))
        let wednesday = F.done(2, F.upperB, start: T.local(2026, 5, 6, 18))
        let statuses = status([monday, wednesday], now: T.local(2026, 5, 10, 10), firstWeekday: 1)
        #expect(statuses.allSatisfy { $0.state == .open })
        #expect(statuses.map { $0.scheduledDay?.string } == ["2026-05-10", "2026-05-11", "2026-05-13", "2026-05-14"])
        #expect(statuses[0].isDueToday)
    }

    @Test func sundayClosesTheWeekWhenWeeksStartOnMonday() {
        let monday = F.done(1, F.lowerA, start: T.local(2026, 5, 4, 18))
        let wednesday = F.done(2, F.upperB, start: T.local(2026, 5, 6, 18))
        let statuses = status([monday, wednesday], now: T.local(2026, 5, 10, 10), firstWeekday: 2)
        #expect(statuses.map(\.state) == [.open, .done, .done, .open])
        #expect(statuses.map { $0.scheduledDay?.string } == ["2026-05-10", "2026-05-04", "2026-05-06", "2026-05-07"])
        #expect(statuses[0].isDueToday)
        #expect(statuses[3].isMissed)
    }

    @Test func aSundayWorkoutBelongsToTheWeekThatEndsThatDayWhenWeeksStartOnMonday() {
        let sunday = F.done(1, F.upperA, start: T.local(2026, 5, 10, 9))
        let mondayMorning = T.local(2026, 5, 11, 8)
        // Sunday first: Sunday 10 May opened the current week, so Upper A is done.
        let sundayFirst = status([sunday], now: mondayMorning, firstWeekday: 1)
        #expect(sundayFirst[0].state == .done)
        #expect(sundayFirst[0].scheduledDay?.string == "2026-05-10")
        // Monday first: a new week began today, Upper A is open again and planned for next Sunday.
        let mondayFirst = status([sunday], now: mondayMorning, firstWeekday: 2)
        #expect(mondayFirst[0].state == .open)
        #expect(mondayFirst[0].scheduledDay?.string == "2026-05-17")
        #expect(mondayFirst[1].isDueToday)
    }

    @Test func anInvalidFirstWeekdayBehavesLikeSunday() {
        let workout = F.done(1, F.lowerA, start: T.local(2026, 5, 4, 18))
        let now = T.local(2026, 5, 10, 10)
        #expect(status([workout], now: now, firstWeekday: 0) == status([workout], now: now, firstWeekday: 1))
        #expect(status([workout], now: now, firstWeekday: 9) == status([workout], now: now, firstWeekday: 1))
    }

    // MARK: Time zone and calendar

    @Test func todayDependsOnTheCalendarsTimeZone() {
        let instant = T.utc(2026, 5, 3, 21, 30) // Monday 00:30 in Israel, Sunday 14:30 in Los Angeles
        let israel = Schedule.weekStatus(plan: plan, workouts: [], now: instant, calendar: T.jerusalem)
        let california = Schedule.weekStatus(plan: plan, workouts: [], now: instant, calendar: T.losAngeles)
        #expect(israel.map(\.isDueToday) == [false, true, false, false])
        #expect(california.map(\.isDueToday) == [true, false, false, false])
    }

    @Test func aNonGregorianDeviceCalendarGivesTheSameSchedule() {
        var hebrew = Calendar(identifier: .hebrew)
        hebrew.timeZone = T.jerusalemZone
        let workouts = [
            F.done(1, F.upperA, start: T.local(2026, 5, 3, 18)),
            F.open(2, F.lowerA, start: T.local(2026, 5, 4, 18)),
        ]
        let now = T.local(2026, 5, 4, 19)
        let expected = Schedule.today(plan: plan, workouts: workouts, now: now, calendar: T.jerusalem)
        #expect(Schedule.today(plan: plan, workouts: workouts, now: now, calendar: hebrew) == expected)
        #expect(expected.today.string == "2026-05-04")
    }

    // MARK: Workouts of a day and of a week

    @Test func listsTheWorkoutsOfADayAndOfAWeekOldestFirst() {
        let a = F.done(1, F.upperA, start: T.local(2026, 5, 3, 18))
        let b = F.done(2, nil, start: T.local(2026, 5, 3, 7))
        let c = F.open(3, F.lowerA, start: T.local(2026, 5, 4, 18))
        let d = F.done(4, F.upperA, start: T.local(2026, 5, 10, 0, 5))
        let all = [d, c, a, b]
        let week = CalendarWeek(containing: T.key("2026-05-03"))
        #expect(Schedule.workouts(all, in: week, calendar: calendar).map(\.id) == [b.id, a.id, c.id])
        #expect(Schedule.workouts(all, in: week.next, calendar: calendar).map(\.id) == [d.id])
        #expect(Schedule.workouts(all, on: T.key("2026-05-03"), calendar: calendar).map(\.id) == [b.id, a.id])
        #expect(Schedule.workouts(all, on: T.key("2026-05-05"), calendar: calendar).isEmpty)
    }
}

@Suite("Schedule: due today and next workout")
struct ScheduleTodayTests {
    typealias T = TimeFixtures
    typealias F = ScheduleFixtures

    let calendar = TimeFixtures.jerusalem
    let plan = ScheduleFixtures.examplePlan

    private func today(_ workouts: [WorkoutRecord], now: Date, plan: PlanRecord? = ScheduleFixtures.examplePlan, firstWeekday: Int = 1) -> TodaySchedule {
        Schedule.today(plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday)
    }

    @Test func theWorkoutOfTodaysWeekdayIsDue() {
        let schedule = today([], now: T.local(2026, 5, 3, 8))
        #expect(schedule.today.string == "2026-05-03")
        #expect(schedule.week.firstDay.string == "2026-05-03")
        #expect(schedule.kind == .workoutDue)
        #expect(schedule.due?.planDay.name == "Upper A")
        #expect(schedule.dueToday.count == 1)
        #expect(schedule.days.count == 4)
        #expect(schedule.doneCount == 0)
        #expect(schedule.block == nil)
    }

    @Test(arguments: [(4, "Lower A"), (6, "Upper B"), (7, "Lower B")])
    func eachTrainingDayHasItsWorkoutDue(day: Int, name: String) {
        let schedule = today([], now: T.local(2026, 5, day, 8))
        #expect(schedule.kind == .workoutDue)
        #expect(schedule.due?.planDay.name == name)
    }

    @Test func aRestDayNamesTheNextWorkoutAndItsDate() {
        let schedule = today([], now: T.local(2026, 5, 5, 10)) // Tuesday
        #expect(schedule.kind == .restDay)
        #expect(schedule.due == nil)
        #expect(schedule.dueToday.isEmpty)
        #expect(schedule.next?.planDay.name == "Upper B")
        #expect(schedule.next?.day?.string == "2026-05-06")
        #expect(schedule.next?.date == T.local(2026, 5, 6, 0))
        #expect(schedule.next?.daysFromToday == 1)
    }

    @Test(arguments: [(8, "2026-05-10", 2), (9, "2026-05-10", 1)])
    func fridayAndSaturdayPointToSundayOfTheNextWeek(day: Int, nextDay: String, daysAway: Int) {
        // Upper A was already done this week; next Sunday is a new week, so it is next again.
        let done = F.done(1, F.upperA, start: T.local(2026, 5, 3, 18))
        let schedule = today([done], now: T.local(2026, 5, day, 10))
        #expect(schedule.kind == .restDay)
        #expect(schedule.next?.planDay.name == "Upper A")
        #expect(schedule.next?.day?.string == nextDay)
        #expect(schedule.next?.daysFromToday == daysAway)
    }

    @Test func aWorkoutFinishedTodayIsNoLongerDue() {
        let done = F.done(1, F.upperA, start: T.local(2026, 5, 3, 18))
        let schedule = today([done], now: T.local(2026, 5, 3, 20))
        #expect(schedule.kind == .workoutDone)
        #expect(schedule.due == nil)
        #expect(schedule.doneCount == 1)
        #expect(schedule.next?.planDay.name == "Lower A")
        #expect(schedule.next?.day?.string == "2026-05-04")
    }

    @Test func aWorkoutDoneAheadOfTimeIsNotDueOnItsDay() {
        // Monday's Lower A was done on Sunday.
        let early = F.done(1, F.lowerA, start: T.local(2026, 5, 3, 18))
        let sunday = today([early], now: T.local(2026, 5, 3, 20))
        #expect(sunday.kind == .workoutDue) // Upper A is still due on Sunday
        #expect(sunday.due?.planDay.name == "Upper A")
        #expect(sunday.next?.planDay.name == "Upper B") // Monday's workout is done, so Wednesday is next
        #expect(sunday.next?.day?.string == "2026-05-06")
        let monday = today([early], now: T.local(2026, 5, 4, 8))
        #expect(monday.kind == .workoutDone)
        #expect(monday.due == nil)
    }

    @Test func aWorkoutInProgressIsStillDue() {
        let open = F.open(1, F.upperA, start: T.local(2026, 5, 3, 18))
        let schedule = today([open], now: T.local(2026, 5, 3, 18, 30))
        #expect(schedule.kind == .workoutDue)
        #expect(schedule.due?.state == .inProgress)
        #expect(schedule.due?.workoutID == open.id)
    }

    @Test func theNextWorkoutSkipsOneAlreadyDoneThisWeek() {
        // On Tuesday, Wednesday's Upper B is already done: Thursday's Lower B is next.
        let early = F.done(1, F.upperB, start: T.local(2026, 5, 5, 7))
        let schedule = today([early], now: T.local(2026, 5, 5, 10))
        #expect(schedule.next?.planDay.name == "Lower B")
        #expect(schedule.next?.day?.string == "2026-05-07")
        #expect(schedule.next?.daysFromToday == 2)
    }

    @Test func afterTheLastWorkoutOfTheWeekTheNextIsNextSunday() {
        let done = F.done(1, F.lowerB, start: T.local(2026, 5, 7, 18))
        let schedule = today([done], now: T.local(2026, 5, 7, 20))
        #expect(schedule.kind == .workoutDone)
        #expect(schedule.next?.planDay.name == "Upper A")
        #expect(schedule.next?.day?.string == "2026-05-10")
        #expect(schedule.next?.daysFromToday == 3)
        #expect(schedule.next?.date == T.local(2026, 5, 10, 0))
    }

    @Test func aPlanWithOneWorkoutPointsToTheSameWeekdayNextWeek() {
        let single = F.plan([F.planDay(F.upperA, "Full body", weekday: 1, sortOrder: 0)])
        let before = today([], now: T.local(2026, 5, 3, 8), plan: single)
        #expect(before.kind == .workoutDue)
        #expect(before.next?.day?.string == "2026-05-10")
        #expect(before.next?.daysFromToday == 7)
        let after = today([F.done(1, F.upperA, start: T.local(2026, 5, 3, 9))], now: T.local(2026, 5, 3, 11), plan: single)
        #expect(after.kind == .workoutDone)
        #expect(after.next?.day?.string == "2026-05-10")
        let midweek = today([], now: T.local(2026, 5, 6, 8), plan: single)
        #expect(midweek.kind == .restDay)
        #expect(midweek.next?.daysFromToday == 4)
    }

    @Test func missedWorkoutsAreNotTheNextWorkout() {
        // Tuesday, nothing done: Sunday's and Monday's workouts are missed, Wednesday's is next.
        let schedule = today([], now: T.local(2026, 5, 5, 10))
        #expect(schedule.days.filter(\.isMissed).map(\.planDay.name) == ["Upper A", "Lower A"])
        #expect(schedule.next?.planDay.name == "Upper B")
    }

    // MARK: Monday as first weekday

    @Test func nextWorkoutRespectsTheFirstWeekday() {
        // Saturday 9 May. Upper A (Sunday) was done on Tuesday 5 May.
        let early = F.done(1, F.upperA, start: T.local(2026, 5, 5, 18))
        let saturday = T.local(2026, 5, 9, 10)
        // Sunday first: Sunday 10 May starts a new week, so Upper A is next.
        let sundayFirst = today([early], now: saturday, firstWeekday: 1)
        #expect(sundayFirst.week.firstDay.string == "2026-05-03")
        #expect(sundayFirst.next?.planDay.name == "Upper A")
        #expect(sundayFirst.next?.day?.string == "2026-05-10")
        // Monday first: Sunday 10 May is in the current week, where Upper A is already done.
        let mondayFirst = today([early], now: saturday, firstWeekday: 2)
        #expect(mondayFirst.week.firstDay.string == "2026-05-04")
        #expect(mondayFirst.next?.planDay.name == "Lower A")
        #expect(mondayFirst.next?.day?.string == "2026-05-11")
        #expect(mondayFirst.next?.daysFromToday == 2)
    }

    @Test func dueTodayRespectsTheFirstWeekday() {
        // Sunday 10 May. Upper A was done on Monday 4 May.
        let early = F.done(1, F.upperA, start: T.local(2026, 5, 4, 18))
        let sunday = T.local(2026, 5, 10, 10)
        #expect(today([early], now: sunday, firstWeekday: 1).kind == .workoutDue) // new week
        #expect(today([early], now: sunday, firstWeekday: 2).kind == .workoutDone) // same week
    }

    // MARK: Editable plans

    @Test func severalWorkoutsOnOneWeekdayAreAllDueInPlanOrder() {
        let morning = Fixed.uuid(2101)
        let evening = Fixed.uuid(2102)
        let double = F.plan([
            F.planDay(evening, "Evening", weekday: 1, sortOrder: 1),
            F.planDay(morning, "Morning", weekday: 1, sortOrder: 0),
            F.planDay(F.lowerA, "Lower A", weekday: 2, sortOrder: 2),
        ])
        let sunday = T.local(2026, 5, 3, 8)
        let none = today([], now: sunday, plan: double)
        #expect(none.dueToday.map(\.planDay.name) == ["Morning", "Evening"])
        #expect(none.due?.planDay.name == "Morning")
        #expect(none.next?.planDay.name == "Lower A")

        let oneDone = today([F.done(1, morning, start: sunday)], now: T.local(2026, 5, 3, 12), plan: double)
        #expect(oneDone.kind == .workoutDue)
        #expect(oneDone.dueToday.map(\.planDay.name) == ["Evening"])

        let bothDone = today(
            [F.done(1, morning, start: sunday), F.done(2, evening, start: T.local(2026, 5, 3, 18))],
            now: T.local(2026, 5, 3, 20),
            plan: double
        )
        #expect(bothDone.kind == .workoutDone)
        #expect(bothDone.dueToday.isEmpty)
        #expect(bothDone.doneCount == 2)
    }

    @Test func aWorkoutInProgressComesFirstAmongTheDueOnes() {
        let morning = Fixed.uuid(2101)
        let evening = Fixed.uuid(2102)
        let double = F.plan([
            F.planDay(morning, "Morning", weekday: 1, sortOrder: 0),
            F.planDay(evening, "Evening", weekday: 1, sortOrder: 1),
        ])
        let open = F.open(1, evening, start: T.local(2026, 5, 3, 18))
        let schedule = today([open], now: T.local(2026, 5, 3, 18, 10), plan: double)
        #expect(schedule.dueToday.map(\.planDay.name) == ["Evening", "Morning"])
        #expect(schedule.due?.workoutID == open.id)
    }

    @Test func nextWorkoutBreaksTiesByPlanOrder() {
        let morning = Fixed.uuid(2101)
        let evening = Fixed.uuid(2102)
        let double = F.plan([
            F.planDay(evening, "Evening", weekday: 2, sortOrder: 1),
            F.planDay(morning, "Morning", weekday: 2, sortOrder: 0),
        ])
        #expect(today([], now: T.local(2026, 5, 3, 8), plan: double).next?.planDay.name == "Morning")
    }

    @Test func workoutsWithoutAWeekdayAreNeverDueButCanBeNext() {
        let a = Fixed.uuid(2201)
        let b = Fixed.uuid(2202)
        let c = Fixed.uuid(2203)
        let flexible = F.plan([
            F.planDay(a, "A", weekday: nil, sortOrder: 0),
            F.planDay(b, "B", weekday: nil, sortOrder: 1),
            F.planDay(c, "C", weekday: nil, sortOrder: 2),
        ])
        let monday = T.local(2026, 5, 4, 8)
        let fresh = today([], now: monday, plan: flexible)
        #expect(fresh.kind == .restDay)
        #expect(fresh.due == nil)
        #expect(fresh.days.allSatisfy { $0.scheduledDay == nil && !$0.isDueToday && !$0.isMissed && $0.state == .open })
        #expect(fresh.next?.planDay.name == "A")
        #expect(fresh.next?.day == nil)
        #expect(fresh.next?.date == nil)
        #expect(fresh.next?.daysFromToday == nil)

        let afterA = today([F.done(1, a, start: T.local(2026, 5, 3, 9))], now: monday, plan: flexible)
        #expect(afterA.days.map(\.state) == [.done, .open, .open])
        #expect(afterA.next?.planDay.name == "B")

        let allDone = today(
            [F.done(1, a, start: T.local(2026, 5, 3, 9)), F.done(2, c, start: T.local(2026, 5, 3, 12)), F.done(3, b, start: T.local(2026, 5, 4, 7))],
            now: monday,
            plan: flexible
        )
        #expect(allDone.doneCount == 3)
        #expect(allDone.next == nil)

        // A new week starts the rotation again.
        let nextWeek = today([F.done(1, a, start: T.local(2026, 5, 3, 9))], now: T.local(2026, 5, 10, 8), plan: flexible)
        #expect(nextWeek.next?.planDay.name == "A")
    }

    @Test func datedWorkoutsComeBeforeAnyDayWorkoutsAsNext() {
        let anyDay = Fixed.uuid(2201)
        let mixed = F.plan([
            F.planDay(anyDay, "Mobility", weekday: nil, sortOrder: 0),
            F.planDay(F.upperB, "Upper B", weekday: 4, sortOrder: 1),
        ])
        let schedule = today([], now: T.local(2026, 5, 4, 8), plan: mixed)
        #expect(schedule.kind == .restDay)
        #expect(schedule.next?.planDay.name == "Upper B")
        #expect(schedule.next?.day?.string == "2026-05-06")
        #expect(schedule.days.map { $0.scheduledDay?.string } == [nil, "2026-05-06"])
    }

    @Test(arguments: [0, 8, -1, 70])
    func aWeekdayOutOfRangeIsReadAsAnyDay(weekday: Int) {
        let odd = F.plan([F.planDay(F.upperA, "Odd", weekday: weekday, sortOrder: 0)])
        #expect(Schedule.scheduledWeekday(of: odd.days[0]) == nil)
        for day in 3...9 {
            let schedule = today([], now: T.local(2026, 5, day, 8), plan: odd)
            #expect(schedule.kind == .restDay)
            #expect(schedule.due == nil)
            #expect(schedule.days[0].scheduledDay == nil)
            #expect(schedule.next?.planDay.name == "Odd")
            #expect(schedule.next?.day == nil)
        }
    }

    @Test func noPlanIsARestDayWithNothingNext() {
        let now = T.local(2026, 5, 3, 8)
        for plan in [nil, F.plan([])] {
            let schedule = today([F.done(1, F.upperA, start: now)], now: now, plan: plan)
            #expect(schedule.kind == .restDay)
            #expect(schedule.days.isEmpty)
            #expect(schedule.due == nil)
            #expect(schedule.next == nil)
            #expect(schedule.doneCount == 0)
        }
    }

    @Test func theShortcutsAgreeWithTheFullSchedule() {
        let workouts = [F.done(1, F.upperA, start: T.local(2026, 5, 3, 18)), F.open(2, F.lowerA, start: T.local(2026, 5, 4, 18))]
        for day in 3...9 {
            for firstWeekday in [1, 2] {
                let now = T.local(2026, 5, day, 19)
                let schedule = today(workouts, now: now, firstWeekday: firstWeekday)
                #expect(Schedule.dueToday(plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday) == schedule.due)
                #expect(Schedule.nextWorkout(plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday) == schedule.next)
                #expect(Schedule.weekStatus(plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday) == schedule.days)
            }
        }
    }
}

@Suite("Schedule: workouts that cross midnight")
struct ScheduleMidnightTests {
    typealias T = TimeFixtures
    typealias F = ScheduleFixtures

    let calendar = TimeFixtures.jerusalem
    let plan = ScheduleFixtures.examplePlan

    @Test func aWorkoutBelongsToTheDayItStartedOn() {
        // Started Sunday 23:30, finished Monday 00:45.
        let late = F.done(1, F.upperA, start: T.local(2026, 5, 3, 23, 30), minutes: 75)
        #expect(late.endedAt == T.local(2026, 5, 4, 0, 45))
        #expect(Schedule.day(of: late, calendar: calendar).string == "2026-05-03")
        #expect(Schedule.workouts([late], on: T.key("2026-05-03"), calendar: calendar).count == 1)
        #expect(Schedule.workouts([late], on: T.key("2026-05-04"), calendar: calendar).isEmpty)
    }

    @Test func mondaysWorkoutIsStillDueAfterSundaysWorkoutRanPastMidnight() {
        let late = F.done(1, F.upperA, start: T.local(2026, 5, 3, 23, 30), minutes: 75)
        let schedule = Schedule.today(plan: plan, workouts: [late], now: T.local(2026, 5, 4, 7), calendar: calendar)
        #expect(schedule.days[0].state == .done)
        #expect(schedule.days[0].workoutID == late.id)
        #expect(schedule.kind == .workoutDue)
        #expect(schedule.due?.planDay.name == "Lower A")
    }

    @Test func anOpenWorkoutPastMidnightStaysWithItsStartDay() {
        let open = F.open(1, F.lowerA, start: T.local(2026, 5, 4, 23, 50))
        let schedule = Schedule.today(plan: plan, workouts: [open], now: T.local(2026, 5, 5, 0, 20), calendar: calendar)
        #expect(schedule.today.string == "2026-05-05")
        #expect(schedule.kind == .restDay) // Tuesday has no workout of its own
        #expect(schedule.days[1].state == .inProgress)
        #expect(schedule.days[1].openWorkoutID == open.id)
        #expect(Schedule.day(of: open, calendar: calendar).string == "2026-05-04")
        #expect(schedule.next?.planDay.name == "Upper B")
    }

    @Test func aWorkoutThatCrossesTheWeekBoundaryCountsForTheWeekItStartedIn() {
        // Lower B started on Saturday 23:30 and ended on Sunday 00:30.
        let late = F.done(1, F.lowerB, start: T.local(2026, 5, 9, 23, 30))
        let saturday = Schedule.weekStatus(plan: plan, workouts: [late], now: T.local(2026, 5, 9, 23, 59), calendar: calendar)
        #expect(saturday[3].state == .done)
        let sunday = Schedule.weekStatus(plan: plan, workouts: [late], now: T.local(2026, 5, 10, 0, 40), calendar: calendar)
        #expect(sunday[3].state == .open)
        #expect(sunday[3].doneWorkoutIDs.isEmpty)
        let week = CalendarWeek(containing: T.key("2026-05-09"))
        #expect(Schedule.workouts([late], in: week, calendar: calendar).count == 1)
        #expect(Schedule.workouts([late], in: week.next, calendar: calendar).isEmpty)
        // With Monday as the first weekday Saturday and Sunday share a week.
        let mondayFirst = Schedule.weekStatus(plan: plan, workouts: [late], now: T.local(2026, 5, 10, 0, 40), calendar: calendar, firstWeekday: 2)
        #expect(mondayFirst[3].state == .done)
    }

    @Test func aWorkoutStartedJustAfterMidnightBelongsToTheNewDay() {
        let early = F.done(1, F.lowerA, start: T.local(2026, 5, 4, 0, 5))
        #expect(Schedule.day(of: early, calendar: calendar).string == "2026-05-04")
        let schedule = Schedule.today(plan: plan, workouts: [early], now: T.local(2026, 5, 4, 2), calendar: calendar)
        #expect(schedule.kind == .workoutDone)
        #expect(schedule.days[0].isMissed)
    }
}

@Suite("Schedule: clock changes in Israel")
struct ScheduleClockChangeTests {
    typealias T = TimeFixtures
    typealias F = ScheduleFixtures

    let calendar = TimeFixtures.jerusalem
    let plan = ScheduleFixtures.examplePlan

    // MARK: Spring: Friday 27 March 2026, 02:00 becomes 03:00

    @Test func springWeekStatusUsesLocalDays() {
        // Week Sunday 22 … Saturday 28 March.
        let thursdayLate = F.done(1, F.lowerB, start: T.utc(2026, 3, 26, 21, 30)) // Thursday 23:30 winter time
        let saturdayEarly = F.done(2, F.upperA, start: T.utc(2026, 3, 27, 21, 10)) // Saturday 00:10 summer time
        let now = T.utc(2026, 3, 28, 9, 0)
        let schedule = Schedule.today(plan: plan, workouts: [thursdayLate, saturdayEarly], now: now, calendar: calendar)
        #expect(schedule.today.string == "2026-03-28")
        #expect(schedule.week.firstDay.string == "2026-03-22")
        #expect(schedule.days.map(\.state) == [.done, .open, .open, .done])
        #expect(schedule.days.map { $0.scheduledDay?.string } == ["2026-03-22", "2026-03-23", "2026-03-25", "2026-03-26"])
        #expect(Schedule.day(of: thursdayLate, calendar: calendar).string == "2026-03-26")
        #expect(Schedule.day(of: saturdayEarly, calendar: calendar).string == "2026-03-28")
        #expect(schedule.next?.day?.string == "2026-03-29")
        #expect(schedule.next?.date == T.utc(2026, 3, 28, 21, 0)) // midnight summer time
    }

    @Test func theWeekAfterSpringForwardStartsAtLocalMidnight() {
        let saturdayWorkout = F.done(1, F.upperA, start: T.utc(2026, 3, 28, 20, 30)) // Saturday 23:30
        let lastMinute = Schedule.weekStatus(plan: plan, workouts: [saturdayWorkout], now: T.utc(2026, 3, 28, 20, 59, 59), calendar: calendar)
        #expect(lastMinute[0].state == .done)
        let newWeek = Schedule.today(plan: plan, workouts: [saturdayWorkout], now: T.utc(2026, 3, 28, 21, 0, 0), calendar: calendar)
        #expect(newWeek.today.string == "2026-03-29")
        #expect(newWeek.days[0].state == .open)
        #expect(newWeek.due?.planDay.name == "Upper A")
    }

    @Test func aWorkoutAcrossTheSkippedHourKeepsItsDayAndItsRealDuration() {
        let fridayPlan = F.plan([F.planDay(F.upperA, "Friday lift", weekday: 6, sortOrder: 0)])
        // Starts 01:30 winter time, ends 03:15 summer time: 45 real minutes.
        let workout = F.done(1, F.upperA, start: T.utc(2026, 3, 26, 23, 30), minutes: 45)
        #expect(calendar.component(.hour, from: workout.startedAt) == 1)
        #expect(calendar.component(.hour, from: workout.endedAt!) == 3)
        #expect(calendar.component(.minute, from: workout.endedAt!) == 15)
        #expect(workout.duration == 2_700.0) // 45 minutes of real time
        #expect(Schedule.day(of: workout, calendar: calendar).string == "2026-03-27")

        let before = Schedule.today(plan: fridayPlan, workouts: [], now: T.utc(2026, 3, 26, 23, 0), calendar: calendar) // Friday 01:00
        #expect(before.kind == .workoutDue)
        let after = Schedule.today(plan: fridayPlan, workouts: [workout], now: T.utc(2026, 3, 27, 0, 30), calendar: calendar) // Friday 03:30
        #expect(after.today.string == "2026-03-27")
        #expect(after.kind == .workoutDone)
        #expect(after.next?.day?.string == "2026-04-03")
        #expect(after.next?.daysFromToday == 7)
    }

    @Test func thursdayLateNightBeforeSpringForwardIsStillThursday() {
        let open = F.open(1, F.lowerB, start: T.utc(2026, 3, 26, 21, 30)) // Thursday 23:30
        let schedule = Schedule.today(plan: plan, workouts: [open], now: T.utc(2026, 3, 26, 21, 45), calendar: calendar)
        #expect(schedule.today.string == "2026-03-26")
        #expect(schedule.kind == .workoutDue)
        #expect(schedule.due?.state == .inProgress)
        // 24 real hours later it is already Saturday: Friday had only 23 hours.
        let later = Schedule.today(plan: plan, workouts: [open], now: T.utc(2026, 3, 27, 21, 45), calendar: calendar)
        #expect(later.today.string == "2026-03-28")
    }

    // MARK: Autumn: Sunday 25 October 2026, 02:00 becomes 01:00

    @Test func saturdayNightBeforeFallBackPointsToSunday() {
        let schedule = Schedule.today(plan: plan, workouts: [], now: T.utc(2026, 10, 24, 20, 30), calendar: calendar) // Saturday 23:30
        #expect(schedule.today.string == "2026-10-24")
        #expect(schedule.week.firstDay.string == "2026-10-18")
        #expect(schedule.kind == .restDay)
        #expect(schedule.next?.planDay.name == "Upper A")
        #expect(schedule.next?.day?.string == "2026-10-25")
        #expect(schedule.next?.daysFromToday == 1)
        #expect(schedule.next?.date == T.utc(2026, 10, 24, 21, 0))
    }

    @Test func bothOccurrencesOfTheRepeatedHourAreSundayOfTheNewWeek() {
        for now in [T.utc(2026, 10, 24, 22, 30), T.utc(2026, 10, 24, 23, 30)] { // 01:30 twice
            let schedule = Schedule.today(plan: plan, workouts: [], now: now, calendar: calendar)
            #expect(schedule.today.string == "2026-10-25")
            #expect(schedule.week.firstDay.string == "2026-10-25")
            #expect(schedule.kind == .workoutDue)
            #expect(schedule.due?.planDay.name == "Upper A")
            #expect(schedule.next?.day?.string == "2026-10-26")
        }
    }

    @Test func aWorkoutInTheRepeatedHourCountsForThe25HourSunday() {
        let workout = F.done(1, F.upperA, start: T.utc(2026, 10, 24, 23, 30)) // the second 01:30
        #expect(Schedule.day(of: workout, calendar: calendar).string == "2026-10-25")
        // 23:30 on Sunday is 24 hours after 00:30 and still Sunday.
        let lateSunday = Schedule.today(plan: plan, workouts: [workout], now: T.utc(2026, 10, 25, 21, 30), calendar: calendar)
        #expect(lateSunday.today.string == "2026-10-25")
        #expect(lateSunday.kind == .workoutDone)
        #expect(lateSunday.days[0].workoutID == workout.id)
        // Ten minutes after midnight it is Monday and Lower A is due.
        let monday = Schedule.today(plan: plan, workouts: [workout], now: T.utc(2026, 10, 25, 22, 10), calendar: calendar)
        #expect(monday.today.string == "2026-10-26")
        #expect(monday.due?.planDay.name == "Lower A")
        #expect(monday.days[0].state == .done)
    }

    @Test func aSaturdayWorkoutBeforeFallBackStaysInTheOldWeek() {
        let saturday = F.done(1, F.lowerB, start: T.utc(2026, 10, 24, 20, 30), minutes: 90) // 23:30 → 00:00 … crosses into Sunday
        #expect(Schedule.day(of: saturday, calendar: calendar).string == "2026-10-24")
        let sunday = Schedule.weekStatus(plan: plan, workouts: [saturday], now: T.utc(2026, 10, 24, 22, 30), calendar: calendar)
        #expect(sunday[3].state == .open)
        let mondayFirst = Schedule.weekStatus(plan: plan, workouts: [saturday], now: T.utc(2026, 10, 24, 22, 30), calendar: calendar, firstWeekday: 2)
        #expect(mondayFirst[3].state == .done) // Monday-first week 19 … 25 October holds both days
    }

    @Test func theFallBackWeekEndsAtLocalMidnightOnSaturday() {
        let done = F.done(1, F.upperA, start: T.utc(2026, 10, 25, 8, 0))
        let lastSecond = Schedule.weekStatus(plan: plan, workouts: [done], now: T.utc(2026, 10, 31, 21, 59, 59), calendar: calendar)
        #expect(lastSecond[0].state == .done)
        let nextWeek = Schedule.weekStatus(plan: plan, workouts: [done], now: T.utc(2026, 10, 31, 22, 0, 0), calendar: calendar)
        #expect(nextWeek[0].state == .open)
        #expect(nextWeek[0].scheduledDay?.string == "2026-11-01")
    }
}

@Suite("Schedule: training blocks and lighter weeks")
struct ScheduleBlockTests {
    typealias T = TimeFixtures
    typealias F = ScheduleFixtures

    let calendar = TimeFixtures.jerusalem

    private func block(
        start: Date?, length: Int? = nil, deload: Int? = nil, now: Date, firstWeekday: Int = 1
    ) -> BlockStatus? {
        let plan = F.plan(F.exampleDays, blockStartDate: start, blockLengthWeeks: length, deloadEveryWeeks: deload)
        return Schedule.blockStatus(plan: plan, now: now, calendar: calendar, firstWeekday: firstWeekday)
    }

    /// Noon on the day `weeks` weeks after the day `first`.
    private func noon(_ first: String, plusWeeks weeks: Int) -> Date {
        T.key(first).adding(days: 7 * weeks).startDate(in: calendar).addingTimeInterval(12 * T.hour)
    }

    @Test func noBlockWithoutAStartDateOrAPlan() {
        #expect(block(start: nil, length: 4, deload: 4, now: T.local(2026, 5, 3)) == nil)
        #expect(Schedule.blockStatus(plan: nil, now: T.local(2026, 5, 3), calendar: calendar) == nil)
        #expect(!Schedule.isDeloadWeek(plan: nil, now: T.local(2026, 5, 3), calendar: calendar))
    }

    @Test func noBlockBeforeTheWeekItStartsIn() {
        let start = T.local(2026, 5, 6) // a Wednesday
        #expect(block(start: start, length: 4, now: T.local(2026, 5, 2, 23, 59)) == nil) // Saturday of the week before
        #expect(block(start: start, length: 4, now: T.local(2026, 1, 1)) == nil)
    }

    @Test func weekOneIsTheCalendarWeekOfTheStartDate() {
        let start = T.local(2026, 5, 6) // a Wednesday
        // Sunday of the same week, before the start date itself, is already week 1.
        #expect(block(start: start, length: 4, now: T.local(2026, 5, 3, 0, 1))?.weekInBlock == 1)
        #expect(block(start: start, length: 4, now: T.local(2026, 5, 6))?.weekInBlock == 1)
        #expect(block(start: start, length: 4, now: T.local(2026, 5, 9, 23, 59))?.weekInBlock == 1)
        #expect(block(start: start, length: 4, now: T.local(2026, 5, 10, 0, 1))?.weekInBlock == 2)
        let first = block(start: start, length: 4, now: T.local(2026, 5, 6))
        #expect(first?.blockNumber == 1)
        #expect(first?.weeksSinceStart == 0)
        #expect(first?.blockLengthWeeks == 4)
        #expect(first?.isDeloadWeek == false)
        #expect(first?.weeksUntilDeload == nil)
    }

    @Test func weekNumbersChangeOnTheFirstWeekday() {
        let start = T.local(2026, 5, 6) // a Wednesday
        // Sunday 10 May: a new week when weeks start on Sunday, still week 1 when they start on Monday.
        #expect(block(start: start, now: T.local(2026, 5, 10), firstWeekday: 1)?.weekInBlock == 2)
        #expect(block(start: start, now: T.local(2026, 5, 10), firstWeekday: 2)?.weekInBlock == 1)
        #expect(block(start: start, now: T.local(2026, 5, 11), firstWeekday: 2)?.weekInBlock == 2)
        // With Monday first, Sunday 3 May is in the week before the start: no block yet.
        #expect(block(start: start, now: T.local(2026, 5, 3), firstWeekday: 2) == nil)
        #expect(block(start: start, now: T.local(2026, 5, 4), firstWeekday: 2)?.weekInBlock == 1)
    }

    @Test func blocksRepeatAfterTheirLength() {
        let start = T.local(2026, 5, 3) // a Sunday
        let sundays = [(3, 5), (10, 5), (17, 5), (24, 5), (31, 5), (7, 6), (14, 6), (21, 6), (28, 6)]
        let statuses = sundays.map { block(start: start, length: 4, now: T.local(2026, $0.1, $0.0)) }
        #expect(statuses.map { $0?.weekInBlock } == [1, 2, 3, 4, 1, 2, 3, 4, 1])
        #expect(statuses.map { $0?.blockNumber } == [1, 1, 1, 1, 2, 2, 2, 2, 3])
        #expect(statuses.map { $0?.weeksSinceStart } == [0, 1, 2, 3, 4, 5, 6, 7, 8])
        #expect(statuses.map { $0?.isLastWeekOfBlock } == [false, false, false, true, false, false, false, true, false])
    }

    @Test func theLastWeekOfAFourWeekBlockIsTheLighterWeek() {
        let start = T.local(2026, 5, 3)
        let weeks = (0..<8).map { block(start: start, length: 4, deload: 4, now: noon("2026-05-03", plusWeeks: $0)) }
        #expect(weeks.map { $0?.isDeloadWeek } == [false, false, false, true, false, false, false, true])
        #expect(weeks.map { $0?.weeksUntilDeload } == [3, 2, 1, 0, 3, 2, 1, 0])
        #expect(weeks[3]?.deloadEveryWeeks == 4)
        let plan = F.plan(F.exampleDays, blockStartDate: start, blockLengthWeeks: 4, deloadEveryWeeks: 4)
        #expect(Schedule.isDeloadWeek(plan: plan, now: T.local(2026, 5, 24), calendar: calendar))
        #expect(Schedule.isDeloadWeek(plan: plan, now: T.local(2026, 5, 30, 23, 59), calendar: calendar))
        #expect(!Schedule.isDeloadWeek(plan: plan, now: T.local(2026, 5, 31, 0, 1), calendar: calendar))
        #expect(!Schedule.isDeloadWeek(plan: plan, now: T.local(2026, 5, 23, 23, 59), calendar: calendar))
    }

    @Test func theLighterWeekCountStartsAgainWithEveryBlock() {
        // Six-week blocks with a lighter week every fourth week: week 4 of each block.
        let start = T.local(2026, 5, 3)
        let statuses = (0..<12).map { block(start: start, length: 6, deload: 4, now: noon("2026-05-03", plusWeeks: $0)) }
        #expect(statuses.map { $0?.weekInBlock } == [1, 2, 3, 4, 5, 6, 1, 2, 3, 4, 5, 6])
        #expect(statuses.map { $0?.isDeloadWeek } == [false, false, false, true, false, false, false, false, false, true, false, false])
        #expect(statuses.map { $0?.weeksUntilDeload } == [3, 2, 1, 0, 5, 4, 3, 2, 1, 0, 5, 4])
    }

    @Test func withoutABlockLengthEveryNthWeekSinceTheStartIsLighter() {
        let start = T.local(2026, 5, 3)
        let statuses = (0..<9).map { block(start: start, deload: 3, now: noon("2026-05-03", plusWeeks: $0)) }
        #expect(statuses.map { $0?.weekInBlock } == [1, 2, 3, 4, 5, 6, 7, 8, 9])
        #expect(statuses.allSatisfy { $0?.blockNumber == 1 && $0?.blockLengthWeeks == nil && $0?.isLastWeekOfBlock == false })
        #expect(statuses.map { $0?.isDeloadWeek } == [false, false, true, false, false, true, false, false, true])
        #expect(statuses.map { $0?.weeksUntilDeload } == [2, 1, 0, 2, 1, 0, 2, 1, 0])
    }

    @Test(arguments: [0, 1, -2])
    func aLighterWeekIntervalBelowTwoMeansNone(deload: Int) {
        let start = T.local(2026, 5, 3)
        for week in 0..<6 {
            let status = block(start: start, length: 4, deload: deload, now: noon("2026-05-03", plusWeeks: week))
            #expect(status?.isDeloadWeek == false)
            #expect(status?.deloadEveryWeeks == nil)
            #expect(status?.weeksUntilDeload == nil)
        }
    }

    @Test(arguments: [0, -1])
    func aBlockLengthBelowOneMeansAnOpenEndedBlock(length: Int) {
        let status = block(start: T.local(2026, 5, 3), length: length, deload: 2, now: T.local(2026, 6, 21))
        #expect(status?.blockLengthWeeks == nil)
        #expect(status?.blockNumber == 1)
        #expect(status?.weekInBlock == 8)
        #expect(status?.isDeloadWeek == true)
    }

    @Test func aLighterWeekIntervalLongerThanTheBlockNeverComes() {
        let start = T.local(2026, 5, 3)
        for week in 0..<8 {
            let status = block(start: start, length: 4, deload: 5, now: noon("2026-05-03", plusWeeks: week))
            #expect(status?.isDeloadWeek == false)
            #expect(status?.weeksUntilDeload == nil)
            #expect(status?.deloadEveryWeeks == 5)
        }
    }

    @Test func aOneWeekBlockStartsANewBlockEveryWeek() {
        let status = block(start: T.local(2026, 5, 3), length: 1, now: T.local(2026, 5, 20))
        #expect(status?.blockNumber == 3)
        #expect(status?.weekInBlock == 1)
        #expect(status?.isLastWeekOfBlock == true)
    }

    @Test func weekNumbersAreRightAcrossTheSpringClockChange() {
        // Block starts Sunday 1 March 2026; the clocks change on Friday 27 March (week 4).
        let start = T.local(2026, 3, 1, 6)
        func week(_ now: Date) -> Int? { block(start: start, deload: 4, now: now)?.weekInBlock }
        #expect(week(T.utc(2026, 3, 21, 21, 59, 59)) == 3) // Saturday 23:59:59 winter time
        #expect(week(T.utc(2026, 3, 21, 22, 0, 0)) == 4) // Sunday 00:00
        #expect(week(T.utc(2026, 3, 27, 0, 30)) == 4) // Friday 03:30, just after the skipped hour
        #expect(week(T.utc(2026, 3, 28, 20, 59, 59)) == 4) // Saturday 23:59:59 summer time
        #expect(week(T.utc(2026, 3, 28, 21, 0, 0)) == 5) // Sunday 00:00
        #expect(block(start: start, deload: 4, now: T.utc(2026, 3, 27, 0, 30))?.isDeloadWeek == true)
        #expect(block(start: start, deload: 4, now: T.utc(2026, 3, 28, 21, 0, 0))?.isDeloadWeek == false)
        #expect(week(T.local(2026, 4, 12, 12)) == 7)
    }

    @Test func weekNumbersAreRightAcrossTheAutumnClockChange() {
        // Block starts Sunday 4 October 2026; the clocks change on Sunday 25 October (start of week 4).
        let start = T.local(2026, 10, 4, 6)
        func status(_ now: Date) -> BlockStatus? { block(start: start, length: 4, deload: 4, now: now) }
        #expect(status(T.utc(2026, 10, 24, 20, 59, 59))?.weekInBlock == 3) // Saturday 23:59:59 summer time
        #expect(status(T.utc(2026, 10, 24, 21, 0, 0))?.weekInBlock == 4) // Sunday 00:00
        #expect(status(T.utc(2026, 10, 24, 22, 30))?.weekInBlock == 4) // first 01:30
        #expect(status(T.utc(2026, 10, 24, 23, 30))?.weekInBlock == 4) // second 01:30
        #expect(status(T.utc(2026, 10, 24, 23, 30))?.isDeloadWeek == true)
        #expect(status(T.utc(2026, 10, 31, 21, 59, 59))?.weekInBlock == 4) // Saturday 23:59:59 winter time
        #expect(status(T.utc(2026, 10, 31, 22, 0, 0))?.weekInBlock == 1) // Sunday 00:00: block 2
        #expect(status(T.utc(2026, 10, 31, 22, 0, 0))?.blockNumber == 2)
        // A block that starts in the repeated hour still starts in the week of 25 October.
        let lateStart = T.utc(2026, 10, 24, 23, 30)
        #expect(block(start: lateStart, now: T.utc(2026, 10, 24, 21, 0, 0))?.weekInBlock == 1)
        #expect(block(start: lateStart, now: T.utc(2026, 10, 24, 20, 59, 59)) == nil)
    }

    @Test func todaysScheduleCarriesTheBlock() {
        let plan = F.plan(F.exampleDays, blockStartDate: T.local(2026, 5, 3), blockLengthWeeks: 4, deloadEveryWeeks: 4)
        let schedule = Schedule.today(plan: plan, workouts: [], now: T.local(2026, 5, 26, 9), calendar: calendar)
        #expect(schedule.block?.weekInBlock == 4)
        #expect(schedule.block?.isDeloadWeek == true)
        #expect(schedule.block == Schedule.blockStatus(plan: plan, now: T.local(2026, 5, 26, 9), calendar: calendar))
    }
}
