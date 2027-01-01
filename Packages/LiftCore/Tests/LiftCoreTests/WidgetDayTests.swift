import Foundation
import Testing
@testable import LiftCore

/// The widgets' page of a day. 2026-03-15 is a Sunday.
struct WidgetDayTests {
    private let jerusalem = TimeFixtures.jerusalem

    private func day(_ number: Int, _ name: String, weekday: Int?) -> WidgetSnapshot.Day {
        WidgetSnapshot.Day(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)")!, name: name, colorHex: "#C8202F",
            weekday: weekday, sortOrder: number, exercises: 6, sets: 17, minutes: 50, picture: nil
        )
    }

    private var days: [WidgetSnapshot.Day] {
        [day(1, "Upper A", weekday: 1), day(2, "Lower A", weekday: 2), day(3, "Upper B", weekday: 4), day(4, "Lower B", weekday: 5)]
    }

    private func finished(_ index: Int, at date: Date) -> WidgetSnapshot.Finished {
        WidgetSnapshot.Finished(
            planDayID: days[index].id, name: days[index].name, colorHex: "#C8202F", startedAt: date, sets: 17, minutes: 48
        )
    }

    private func snapshot(
        days: [WidgetSnapshot.Day]? = nil, finished: [WidgetSnapshot.Finished] = [], open: WidgetSnapshot.Open? = nil,
        firstWeekday: Int = 1
    ) -> WidgetSnapshot {
        WidgetSnapshot(language: nil, firstWeekday: firstWeekday, days: days ?? self.days, finished: finished, open: open)
    }

    private func page(_ snapshot: WidgetSnapshot, _ date: Date, _ calendar: Calendar? = nil) -> WidgetDay {
        WidgetDay(snapshot, at: date, calendar: calendar ?? jerusalem)
    }

    @Test func noPlan() {
        let page = page(snapshot(days: []), TimeFixtures.local(2026, 3, 15))
        #expect(page.state == .noPlan)
        #expect(page.week.isEmpty)
    }

    @Test func dueThenRestThenDue() {
        let value = snapshot()
        #expect(page(value, TimeFixtures.local(2026, 3, 15)).state == .due(days[0]))
        // Tuesday: a rest day, Upper B is tomorrow.
        let tuesday = page(value, TimeFixtures.local(2026, 3, 17))
        #expect(tuesday.state == .rest(next: .init(day: days[2], weekday: 4, isTomorrow: true)))
        #expect(tuesday.week.map(\.day.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(tuesday.doneCount == 0)
    }

    @Test func doneTodayTurnsIntoTheNextDayAtMidnight() {
        let value = snapshot(finished: [finished(0, at: TimeFixtures.local(2026, 3, 15, 18))])
        let sunday = page(value, TimeFixtures.local(2026, 3, 15, 23, 59, 59))
        #expect(sunday.state == .done(value.finished[0], next: .init(day: days[1], weekday: 2, isTomorrow: true)))
        #expect(sunday.doneCount == 1)
        let monday = page(value, TimeFixtures.local(2026, 3, 16, 0, 0, 0))
        #expect(monday.state == .due(days[1]))
        #expect(monday.doneCount == 1)
        #expect(monday.week.map(\.isToday) == [false, true, false, false])
    }

    @Test func weekDoneAndTheNextWeekStartsEmpty() {
        let done = (0..<4).map { finished($0, at: TimeFixtures.local(2026, 3, [15, 16, 18, 19][$0], 18)) }
        let value = snapshot(finished: done)
        let friday = page(value, TimeFixtures.local(2026, 3, 20))
        #expect(friday.state == .weekDone(next: .init(day: days[0], weekday: 1, isTomorrow: false)))
        #expect(friday.doneCount == 4)
        let nextSunday = page(value, TimeFixtures.local(2026, 3, 22))
        #expect(nextSunday.state == .due(days[0]))
        #expect(nextSunday.doneCount == 0)
    }

    @Test func anotherFirstWeekdayCountsAnotherWeek() {
        // Weeks from Monday: a workout of Sunday the 15th is not part of the week that starts on the 16th.
        let value = snapshot(finished: [finished(0, at: TimeFixtures.local(2026, 3, 15, 18))], firstWeekday: 2)
        #expect(page(value, TimeFixtures.local(2026, 3, 16)).doneCount == 0)
        #expect(page(snapshot(finished: value.finished), TimeFixtures.local(2026, 3, 16)).doneCount == 1)
    }

    @Test func anOpenWorkoutWinsOverEveryDay() {
        let open = WidgetSnapshot.Open(
            planDayID: days[0].id, name: "Upper A", colorHex: "#C8202F", startedAt: TimeFixtures.local(2026, 3, 15, 18),
            setsDone: 5, setsAll: 17, picture: nil
        )
        for date in [TimeFixtures.local(2026, 3, 15, 19), TimeFixtures.local(2026, 3, 17)] {
            #expect(page(snapshot(open: open), date).state == .open(open))
        }
        #expect(page(snapshot(days: [], open: open), TimeFixtures.local(2026, 3, 15, 19)).state == .open(open))
    }

    /// The same file in another time zone: the day is the local one.
    @Test func theDayFollowsTheTimeZone() {
        let value = snapshot()
        // Sunday 23:00 UTC is Monday in Israel and Sunday in Los Angeles.
        let instant = TimeFixtures.utc(2026, 3, 15, 23)
        #expect(page(value, instant, jerusalem).state == .due(days[1]))
        #expect(page(value, instant, TimeFixtures.losAngeles).state == .due(days[0]))
    }

    @Test func timelineTurnsAtLocalMidnight() {
        // Israel moves its clocks on 2026-03-27.
        let now = TimeFixtures.local(2026, 3, 26, 15)
        let dates = WidgetDay.timelineDates(from: now, calendar: jerusalem, days: 3)
        #expect(dates.count == 4)
        #expect(dates.first == now)
        #expect(dates.dropFirst().map { DayKey($0, calendar: jerusalem).string } == ["2026-03-27", "2026-03-28", "2026-03-29"])
        for date in dates.dropFirst() {
            #expect(date == jerusalem.startOfDay(for: date))
        }
    }

    @Test func theOpenWorkoutIsNotCalledToday() {
        // Tuesday: Sunday's Upper A, done this week, is open again; Monday's Lower A was missed.
        let open = WidgetSnapshot.Open(
            planDayID: days[0].id, name: "Upper A", colorHex: "#C8202F", startedAt: TimeFixtures.local(2026, 3, 17, 8),
            setsDone: 5, setsAll: 17, picture: nil
        )
        let value = snapshot(finished: [finished(0, at: TimeFixtures.local(2026, 3, 15, 18))], open: open)
        let week = page(value, TimeFixtures.local(2026, 3, 17, 9)).week
        #expect(week.map(\.isOpen) == [true, false, false, false])
        #expect(week.map(\.isToday) == [false, false, false, false])
        #expect(week.map(\.isMissed) == [false, true, false, false])
    }

    @Test func anOpenWorkoutOfAnotherDayLeavesTodaysMarked() {
        let open = WidgetSnapshot.Open(
            planDayID: days[3].id, name: "Lower B", colorHex: "#C8202F", startedAt: TimeFixtures.local(2026, 3, 15, 8),
            setsDone: 0, setsAll: 17, picture: nil
        )
        let week = page(snapshot(open: open), TimeFixtures.local(2026, 3, 15, 9)).week
        #expect(week.map(\.isToday) == [true, false, false, false])
        #expect(week.map(\.isOpen) == [false, false, false, true])
        #expect(week.map(\.isMissed) == [false, false, false, false])
    }

    @Test func aLoggedSetChangesNothingOnTheWeek() {
        let open = WidgetSnapshot.Open(
            planDayID: days[0].id, name: "Upper A", colorHex: "#C8202F", startedAt: TimeFixtures.local(2026, 3, 15, 18),
            setsDone: 5, setsAll: 17, picture: "a"
        )
        var next = open
        next.setsDone = 6
        next.picture = "b"
        #expect(!snapshot(open: next).changesWeek(comparedWith: snapshot(open: open)))
        #expect(snapshot().changesWeek(comparedWith: snapshot(open: open)))
    }

    @Test func fileFormRoundTripsAndRefusesAnotherVersion() throws {
        var value = snapshot(finished: [finished(0, at: TimeFixtures.local(2026, 3, 15, 18))])
        let data = try value.encoded()
        #expect(WidgetSnapshot.decode(data) == value)
        #expect(try value.encoded() == data)
        value.version = 2
        #expect(WidgetSnapshot.decode(try value.encoded()) == nil)
        #expect(WidgetSnapshot.decode(Data("nonsense".utf8)) == nil)
    }

    // MARK: Before the first workout

    private func untrained(days: [WidgetSnapshot.Day]? = nil, open: WidgetSnapshot.Open? = nil) -> WidgetSnapshot {
        var value = snapshot(days: days, open: open)
        value.neverTrained = true
        return value
    }

    /// Tuesday is a rest day of this plan, but nobody who has not trained yet is told to rest.
    @Test func beforeTheFirstWorkoutEveryDayOffersTheNextOne() {
        let tuesday = page(untrained(), TimeFixtures.local(2026, 3, 17))
        #expect(tuesday.state == .due(days[2]))
        #expect(tuesday.week.map(\.isMissed) == [false, false, false, false])
        // A planned day stays the planned workout.
        #expect(page(untrained(), TimeFixtures.local(2026, 3, 15)).state == .due(days[0]))
        // After Thursday's the next one is Sunday's.
        #expect(page(untrained(), TimeFixtures.local(2026, 3, 20)).state == .due(days[0]))
    }

    @Test func beforeTheFirstWorkoutAnOpenOneStillWinsAndAnEmptyPlanStaysAsItWas() {
        let open = WidgetSnapshot.Open(
            planDayID: days[0].id, name: "Upper A", colorHex: "#C8202F", startedAt: TimeFixtures.local(2026, 3, 17, 8),
            setsDone: 0, setsAll: 17, picture: nil
        )
        #expect(page(untrained(open: open), TimeFixtures.local(2026, 3, 17, 9)).state == .open(open))
        let empty = days.map { day in
            var day = day
            day.exercises = 0
            return day
        }
        #expect(page(untrained(days: empty), TimeFixtures.local(2026, 3, 17)).state == .rest(next: .init(day: empty[2], weekday: 4, isTomorrow: true)))
        // A next workout without exercises gives way to the first that has some.
        var some = empty
        some[3].exercises = 5
        #expect(page(untrained(days: some), TimeFixtures.local(2026, 3, 17)).state == .due(some[3]))
    }

    @Test func daysBeforeTheFirstWorkoutAreNotMissed() {
        // The first workout ever was on Monday: Sunday was not missed, Wednesday was.
        var value = snapshot(finished: [finished(1, at: TimeFixtures.local(2026, 3, 16, 18))])
        value.neverTrained = false
        value.firstWorkoutAt = TimeFixtures.local(2026, 3, 16, 18)
        let friday = page(value, TimeFixtures.local(2026, 3, 20))
        #expect(friday.week.map(\.isMissed) == [false, false, true, true])
        // On the very first day of training that day counts.
        value.firstWorkoutAt = TimeFixtures.local(2026, 3, 15, 8)
        #expect(page(value, TimeFixtures.local(2026, 3, 20)).week.map(\.isMissed) == [true, false, true, true])
    }

    @Test func aFileWithoutTheNewFieldsMeansHasTrained() throws {
        let data = try snapshot().encoded()
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("neverTrained") && !text.contains("firstWorkoutAt"))
        let read = try #require(WidgetSnapshot.decode(data))
        #expect(read.neverTrained == nil && read.firstWorkoutAt == nil)
        #expect(page(read, TimeFixtures.local(2026, 3, 17)).state == .rest(next: .init(day: days[2], weekday: 4, isTomorrow: true)))
    }
}
