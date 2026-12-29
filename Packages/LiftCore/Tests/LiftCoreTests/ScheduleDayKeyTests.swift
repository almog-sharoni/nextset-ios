import Foundation
import Testing
@testable import LiftCore

@Suite("Schedule: day keys")
struct DayKeyTests {
    typealias T = TimeFixtures

    // MARK: Text form

    @Test func textFormIsZeroPaddedYearMonthDay() {
        #expect(DayKey(T.local(2026, 3, 5, 9), calendar: T.jerusalem).string == "2026-03-05")
        #expect(DayKey(year: 987, month: 1, day: 2)?.string == "0987-01-02")
        #expect(DayKey(year: 2026, month: 12, day: 31)?.description == "2026-12-31")
        #expect(DayKey.string(for: T.local(2026, 11, 9, 23, 59, 59), calendar: T.jerusalem) == "2026-11-09")
    }

    @Test func parsesTheTextForm() {
        let key = DayKey("2026-05-28")
        #expect(key?.year == 2026)
        #expect(key?.month == 5)
        #expect(key?.day == 28)
        #expect(key?.string == "2026-05-28")
    }

    @Test(arguments: [
        "", "2026-5-28", "2026-05-8", "26-05-28", "2026/05/28", "2026-05-28 ", " 2026-05-28",
        "2026-13-01", "2026-00-10", "2026-01-00", "2026-01-32", "2026-04-31", "2026-02-29",
        "0000-01-01", "2026-05-2x", "٢٠٢٦-٠٥-٢٨", "2026-05-28T10:00:00Z", "+026-05-28", "2026-05--1",
    ])
    func rejectsTextThatIsNotADay(text: String) {
        #expect(DayKey(text) == nil)
    }

    @Test func knowsLeapYears() {
        #expect(DayKey("2024-02-29") != nil)
        #expect(DayKey("2000-02-29") != nil)
        #expect(DayKey("1900-02-29") == nil)
        #expect(DayKey("2026-02-29") == nil)
        #expect(DayKey(year: 2028, month: 2, day: 29) != nil)
        #expect(DayKey(year: 2100, month: 2, day: 29) == nil)
    }

    @Test func rejectsPartsOutOfRange() {
        #expect(DayKey(year: 0, month: 1, day: 1) == nil)
        #expect(DayKey(year: 10_000, month: 1, day: 1) == nil)
        #expect(DayKey(year: 2026, month: 0, day: 1) == nil)
        #expect(DayKey(year: 2026, month: 13, day: 1) == nil)
        #expect(DayKey(year: 2026, month: 6, day: 0) == nil)
        #expect(DayKey(year: 2026, month: 6, day: 31) == nil)
        #expect(DayKey(year: 2026, month: 6, day: -1) == nil)
    }

    // MARK: Arithmetic

    @Test func addsCalendarDaysAcrossMonthsAndYears() {
        #expect(T.key("2026-01-31").adding(days: 1) == T.key("2026-02-01"))
        #expect(T.key("2026-02-28").adding(days: 1) == T.key("2026-03-01"))
        #expect(T.key("2024-02-28").adding(days: 1) == T.key("2024-02-29"))
        #expect(T.key("2024-02-28").adding(days: 2) == T.key("2024-03-01"))
        #expect(T.key("2026-12-31").adding(days: 1) == T.key("2027-01-01"))
        #expect(T.key("2026-01-01").adding(days: -1) == T.key("2025-12-31"))
        #expect(T.key("2026-05-28").adding(days: 0) == T.key("2026-05-28"))
        #expect(T.key("2026-05-28").adding(days: 365) == T.key("2027-05-28"))
        #expect(T.key("2026-05-28").adding(days: -7) == T.key("2026-05-21"))
        #expect(T.key("2026-05-31").next == T.key("2026-06-01"))
        #expect(T.key("2026-03-01").previous == T.key("2026-02-28"))
    }

    @Test func countsCalendarDaysBetweenKeys() {
        #expect(T.key("2026-05-01").days(to: T.key("2026-05-01")) == 0)
        #expect(T.key("2026-05-01").days(to: T.key("2026-05-08")) == 7)
        #expect(T.key("2026-05-08").days(to: T.key("2026-05-01")) == -7)
        #expect(T.key("2026-01-01").days(to: T.key("2027-01-01")) == 365)
        #expect(T.key("2024-01-01").days(to: T.key("2025-01-01")) == 366)
        #expect(T.key("1970-01-01").ordinal == 0)
        #expect(T.key("1969-12-31").ordinal == -1)
        #expect(T.key("2000-03-01").ordinal == 11_017)
    }

    @Test func weekdayFollowsTheCalendarConvention() {
        // 1 = Sunday … 7 = Saturday.
        #expect(T.key("1970-01-01").weekday == 5) // Thursday
        #expect(T.key("2026-05-03").weekday == 1) // Sunday
        #expect(T.key("2026-05-04").weekday == 2)
        #expect(T.key("2026-05-08").weekday == 6) // Friday
        #expect(T.key("2026-05-09").weekday == 7) // Saturday
        #expect(T.key("2026-03-27").weekday == 6) // spring clock change in Israel: a Friday
        #expect(T.key("2026-10-25").weekday == 1) // autumn clock change in Israel: a Sunday
        #expect(T.key("1900-01-01").weekday == 2) // Monday
    }

    @Test func ordersChronologically() {
        let keys = ["2026-05-10", "2025-12-31", "2026-01-02", "2026-05-09", "2026-01-01"].map(T.key)
        #expect(keys.sorted().map(\.string) == ["2025-12-31", "2026-01-01", "2026-01-02", "2026-05-09", "2026-05-10"])
        #expect(T.key("2026-02-01") > T.key("2026-01-31"))
        #expect(!(T.key("2026-02-01") < T.key("2026-02-01")))
    }

    /// Three years of days, stepped with `Calendar`, must agree with the key's own arithmetic.
    @Test func agreesWithCalendarForEveryDayOfThreeYears() throws {
        let calendar = T.jerusalem
        var date = T.local(2025, 1, 1, 12)
        var key = DayKey(date, calendar: calendar)
        #expect(key.string == "2025-01-01")
        for _ in 0..<(365 * 3 + 1) {
            #expect(key.weekday == calendar.component(.weekday, from: date))
            #expect(DayKey(key.string) == key)
            #expect(DayKey(ordinal: key.ordinal) == key)
            #expect(DayKey(key.startDate(in: calendar), calendar: calendar) == key)
            date = try #require(calendar.date(byAdding: .day, value: 1, to: date))
            let next = DayKey(date, calendar: calendar)
            #expect(key.adding(days: 1) == next)
            #expect(key.days(to: next) == 1)
            key = next
        }
        #expect(key.string == "2028-01-02")
    }

    // MARK: Days depend on the time zone, not on the calendar's identifier

    @Test func theSameInstantIsADifferentDayInDifferentTimeZones() {
        let instant = T.utc(2026, 5, 3, 21, 30) // 00:30 on 4 May in Israel, 14:30 on 3 May in Los Angeles
        #expect(DayKey(instant, calendar: T.jerusalem).string == "2026-05-04")
        #expect(DayKey(instant, calendar: T.utcCalendar).string == "2026-05-03")
        #expect(DayKey(instant, calendar: T.losAngeles).string == "2026-05-03")
    }

    @Test(arguments: [Calendar.Identifier.hebrew, .buddhist, .islamicUmmAlQura, .persian, .japanese])
    func keysAreGregorianWhateverTheDeviceCalendarIs(identifier: Calendar.Identifier) {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = T.jerusalemZone
        let instant = T.utc(2026, 5, 3, 21, 30)
        #expect(DayKey(instant, calendar: calendar).string == "2026-05-04")
        #expect(DayKey.string(for: instant, calendar: calendar) == "2026-05-04")
        #expect(T.key("2026-05-04").startDate(in: calendar) == T.utc(2026, 5, 3, 21, 0))
    }

    @Test func startDateIsLocalMidnight() {
        #expect(T.key("2026-05-04").startDate(in: T.jerusalem) == T.utc(2026, 5, 3, 21, 0))
        #expect(T.key("2026-01-15").startDate(in: T.jerusalem) == T.utc(2026, 1, 14, 22, 0))
        #expect(T.key("2026-05-04").startDate(in: T.utcCalendar) == T.utc(2026, 5, 4))
        #expect(T.key("2026-05-04").startDate(in: T.losAngeles) == T.utc(2026, 5, 4, 7, 0))
        #expect(T.key("2026-05-04").dateInterval(in: T.jerusalem).duration == 24 * T.hour)
    }

    // MARK: Codable

    @Test func encodesAsAPlainString() throws {
        #expect(try TestJSON.string([T.key("2026-05-28")]) == "[\"2026-05-28\"]")
        #expect(try TestJSON.decode([DayKey].self, from: "[\"2024-02-29\",\"2026-01-01\"]") == [T.key("2024-02-29"), T.key("2026-01-01")])
        #expect(try TestJSON.roundTrip(["a": T.key("2026-10-25")]) == ["a": T.key("2026-10-25")])
    }

    @Test func decodingAnInvalidDayThrows() {
        #expect(throws: DecodingError.self) { try TestJSON.decode([DayKey].self, from: "[\"2026-02-30\"]") }
        #expect(throws: DecodingError.self) { try TestJSON.decode([DayKey].self, from: "[20260528]") }
    }

    @Test func isHashableAndSendable() {
        requireSendable(DayKey.self)
        requireSendable(CalendarWeek.self)
        #expect(Set([T.key("2026-05-28"), T.key("2026-05-28"), T.key("2026-05-29")]).count == 2)
    }
}

@Suite("Schedule: day keys when the clocks change in Israel")
struct DayKeyClockChangeTests {
    typealias T = TimeFixtures

    /// Guards the assumptions of this suite: in 2026 Israel moves to summer time on Friday 27 March
    /// at 02:00 and back on Sunday 25 October at 02:00.
    @Test func timeZoneDataHasTheExpectedTransitions() {
        let zone = T.jerusalemZone
        #expect(zone.secondsFromGMT(for: T.utc(2026, 3, 26, 23, 59, 59)) == 2 * 3_600)
        #expect(zone.secondsFromGMT(for: T.utc(2026, 3, 27, 0, 0, 0)) == 3 * 3_600)
        #expect(zone.secondsFromGMT(for: T.utc(2026, 10, 24, 22, 59, 59)) == 3 * 3_600)
        #expect(zone.secondsFromGMT(for: T.utc(2026, 10, 24, 23, 0, 0)) == 2 * 3_600)
    }

    @Test func springForwardDayKeys() {
        let calendar = T.jerusalem
        // Thursday 26 March still runs on winter time (UTC+2).
        #expect(DayKey(T.utc(2026, 3, 26, 21, 59, 59), calendar: calendar).string == "2026-03-26") // 23:59:59
        #expect(DayKey(T.utc(2026, 3, 26, 22, 0, 0), calendar: calendar).string == "2026-03-27") // 00:00
        // 01:59:59 is followed by 03:00:00.
        #expect(DayKey(T.utc(2026, 3, 26, 23, 59, 59), calendar: calendar).string == "2026-03-27")
        #expect(DayKey(T.utc(2026, 3, 27, 0, 0, 0), calendar: calendar).string == "2026-03-27")
        // The day ends at midnight summer time (UTC+3).
        #expect(DayKey(T.utc(2026, 3, 27, 20, 59, 59), calendar: calendar).string == "2026-03-27")
        #expect(DayKey(T.utc(2026, 3, 27, 21, 0, 0), calendar: calendar).string == "2026-03-28")
    }

    @Test func springForwardDayLasts23Hours() {
        let calendar = T.jerusalem
        let day = T.key("2026-03-27")
        #expect(day.startDate(in: calendar) == T.utc(2026, 3, 26, 22, 0))
        #expect(day.next.startDate(in: calendar) == T.utc(2026, 3, 27, 21, 0))
        #expect(day.dateInterval(in: calendar).duration == 23 * T.hour)
        #expect(day.previous.dateInterval(in: calendar).duration == 24 * T.hour)
        #expect(day.next.dateInterval(in: calendar).duration == 24 * T.hour)
    }

    @Test func fallBackDayKeys() {
        let calendar = T.jerusalem
        #expect(DayKey(T.utc(2026, 10, 24, 20, 59, 59), calendar: calendar).string == "2026-10-24") // 23:59:59 summer time
        #expect(DayKey(T.utc(2026, 10, 24, 21, 0, 0), calendar: calendar).string == "2026-10-25") // 00:00
        // 01:30 happens twice; both are Sunday 25 October.
        #expect(DayKey(T.utc(2026, 10, 24, 22, 30), calendar: calendar).string == "2026-10-25")
        #expect(DayKey(T.utc(2026, 10, 24, 23, 30), calendar: calendar).string == "2026-10-25")
        // The day ends at midnight winter time (UTC+2), 25 hours after it began.
        #expect(DayKey(T.utc(2026, 10, 25, 21, 59, 59), calendar: calendar).string == "2026-10-25")
        #expect(DayKey(T.utc(2026, 10, 25, 22, 0, 0), calendar: calendar).string == "2026-10-26")
    }

    @Test func fallBackDayLasts25Hours() {
        let calendar = T.jerusalem
        let day = T.key("2026-10-25")
        #expect(day.startDate(in: calendar) == T.utc(2026, 10, 24, 21, 0))
        #expect(day.next.startDate(in: calendar) == T.utc(2026, 10, 25, 22, 0))
        #expect(day.dateInterval(in: calendar).duration == 25 * T.hour)
        #expect(day.previous.dateInterval(in: calendar).duration == 24 * T.hour)
        #expect(day.next.dateInterval(in: calendar).duration == 24 * T.hour)
    }

    /// Why day arithmetic must never add 86 400 seconds: on the 25-hour day that stays on the same
    /// day, and on the 23-hour day it can skip a whole day.
    @Test func addingDaysIsNotAdding86400Seconds() {
        let calendar = T.jerusalem

        let autumn = T.utc(2026, 10, 24, 21, 30) // 00:30 on 25 October
        let autumnKey = DayKey(autumn, calendar: calendar)
        #expect(autumnKey.string == "2026-10-25")
        #expect(DayKey(autumn.addingTimeInterval(86_400), calendar: calendar).string == "2026-10-25") // 23:30, same day
        #expect(autumnKey.adding(days: 1).string == "2026-10-26")

        let spring = T.utc(2026, 3, 26, 21, 30) // 23:30 on 26 March
        let springKey = DayKey(spring, calendar: calendar)
        #expect(springKey.string == "2026-03-26")
        #expect(DayKey(spring.addingTimeInterval(86_400), calendar: calendar).string == "2026-03-28") // skips the 27th
        #expect(springKey.adding(days: 1).string == "2026-03-27")
    }

    @Test func daysBetweenKeysCountTheShortAndTheLongDayAsOne() {
        #expect(T.key("2026-03-26").days(to: T.key("2026-03-28")) == 2)
        #expect(T.key("2026-10-24").days(to: T.key("2026-10-26")) == 2)
        #expect(T.key("2026-03-01").days(to: T.key("2026-11-01")) == 245)
    }

    @Test func everyDayOfTheTransitionWeeksRoundTripsThroughItsStartDate() {
        let calendar = T.jerusalem
        for first in ["2026-03-22", "2026-10-22"] {
            for offset in 0..<8 {
                let key = T.key(first).adding(days: offset)
                let start = key.startDate(in: calendar)
                #expect(DayKey(start, calendar: calendar) == key)
                #expect(DayKey(start.addingTimeInterval(-1), calendar: calendar) == key.previous)
                #expect(calendar.component(.hour, from: start) == 0)
            }
        }
    }
}

@Suite("Schedule: weeks")
struct CalendarWeekTests {
    typealias T = TimeFixtures

    @Test func weekStartsOnSundayByDefault() {
        let week = CalendarWeek(containing: T.key("2026-05-06")) // a Wednesday
        #expect(week.firstDay.string == "2026-05-03")
        #expect(week.lastDay.string == "2026-05-09")
        #expect(week.firstWeekday == 1)
        #expect(week.days.map(\.string) == [
            "2026-05-03", "2026-05-04", "2026-05-05", "2026-05-06", "2026-05-07", "2026-05-08", "2026-05-09",
        ])
        #expect(Schedule.defaultFirstWeekday == 1)
    }

    @Test func weekCanStartOnMonday() {
        let week = CalendarWeek(containing: T.key("2026-05-06"), firstWeekday: 2)
        #expect(week.firstDay.string == "2026-05-04")
        #expect(week.lastDay.string == "2026-05-10")
        #expect(week.firstWeekday == 2)
    }

    @Test func sundayBelongsToDifferentWeeksForSundayAndMondayStart() {
        let sunday = T.key("2026-05-10")
        #expect(CalendarWeek(containing: sunday, firstWeekday: 1).firstDay.string == "2026-05-10")
        #expect(CalendarWeek(containing: sunday, firstWeekday: 2).firstDay.string == "2026-05-04")
        let saturday = T.key("2026-05-09")
        #expect(CalendarWeek(containing: saturday, firstWeekday: 1).firstDay.string == "2026-05-03")
        #expect(CalendarWeek(containing: saturday, firstWeekday: 2).firstDay.string == "2026-05-04")
        #expect(CalendarWeek(containing: saturday, firstWeekday: 7).firstDay.string == "2026-05-09")
    }

    @Test(arguments: 1...7)
    func everyDayOfAWeekMapsToThatWeek(firstWeekday: Int) {
        let week = CalendarWeek(containing: T.key("2026-05-06"), firstWeekday: firstWeekday)
        #expect(week.firstWeekday == firstWeekday)
        #expect(week.contains(T.key("2026-05-06")))
        for day in week.days {
            #expect(CalendarWeek(containing: day, firstWeekday: firstWeekday) == week)
            #expect(week.contains(day))
            #expect(week.day(forWeekday: day.weekday) == day)
        }
        #expect(!week.contains(week.firstDay.previous))
        #expect(!week.contains(week.lastDay.next))
    }

    @Test(arguments: [0, 8, -3, 100])
    func aFirstWeekdayOutOfRangeMeansSunday(firstWeekday: Int) {
        #expect(Schedule.normalizedFirstWeekday(firstWeekday) == 1)
        #expect(CalendarWeek(containing: T.key("2026-05-06"), firstWeekday: firstWeekday).firstDay.string == "2026-05-03")
    }

    @Test func dayForWeekdayRejectsNumbersThatAreNotWeekdays() {
        let week = CalendarWeek(containing: T.key("2026-05-06"))
        #expect(week.day(forWeekday: 0) == nil)
        #expect(week.day(forWeekday: 8) == nil)
        #expect(week.day(forWeekday: 1)?.string == "2026-05-03")
        #expect(week.day(forWeekday: 7)?.string == "2026-05-09")
        let mondayWeek = CalendarWeek(containing: T.key("2026-05-06"), firstWeekday: 2)
        #expect(mondayWeek.day(forWeekday: 1)?.string == "2026-05-10") // Sunday is the last day
        #expect(mondayWeek.day(forWeekday: 2)?.string == "2026-05-04")
    }

    @Test func movesByWholeWeeks() {
        let week = CalendarWeek(containing: T.key("2026-05-06"))
        #expect(week.next.firstDay.string == "2026-05-10")
        #expect(week.previous.firstDay.string == "2026-04-26")
        #expect(week.adding(weeks: 5).firstDay.string == "2026-06-07")
        #expect(week.adding(weeks: -18).firstDay.string == "2025-12-28")
        #expect(week.weeks(to: week) == 0)
        #expect(week.weeks(to: week.adding(weeks: 5)) == 5)
        #expect(week.weeks(to: week.adding(weeks: -3)) == -3)
    }

    @Test func theCalendarsOwnFirstWeekdayIsNotRead() {
        var calendar = T.jerusalem
        calendar.firstWeekday = 2
        let now = T.local(2026, 5, 10, 10) // a Sunday
        #expect(CalendarWeek(containing: now, calendar: calendar).firstDay.string == "2026-05-10")
        #expect(Schedule.week(containing: now, calendar: calendar).firstDay.string == "2026-05-10")
        #expect(Schedule.week(containing: now, calendar: calendar, firstWeekday: 2).firstDay.string == "2026-05-04")
    }

    @Test func aNormalWeekLasts168Hours() {
        let week = CalendarWeek(containing: T.key("2026-05-06"))
        let interval = week.dateInterval(in: T.jerusalem)
        #expect(interval.start == T.utc(2026, 5, 2, 21, 0))
        #expect(interval.duration == 168 * T.hour)
    }

    @Test func theSpringForwardWeekLasts167Hours() {
        let calendar = T.jerusalem
        let week = CalendarWeek(containing: T.key("2026-03-25"))
        #expect(week.firstDay.string == "2026-03-22")
        #expect(week.lastDay.string == "2026-03-28")
        let interval = week.dateInterval(in: calendar)
        #expect(interval.start == T.utc(2026, 3, 21, 22, 0))
        #expect(interval.end == T.utc(2026, 3, 28, 21, 0))
        #expect(interval.duration == 167 * T.hour)
        #expect(week.contains(interval.start, calendar: calendar))
        #expect(week.contains(interval.end.addingTimeInterval(-1), calendar: calendar))
        #expect(!week.contains(interval.end, calendar: calendar))
        #expect(!week.contains(interval.start.addingTimeInterval(-1), calendar: calendar))
        // With Monday as the first weekday the short Friday is in the week of 23 March.
        let mondayWeek = CalendarWeek(containing: T.key("2026-03-27"), firstWeekday: 2)
        #expect(mondayWeek.firstDay.string == "2026-03-23")
        #expect(mondayWeek.dateInterval(in: calendar).duration == 167 * T.hour)
    }

    @Test func theFallBackWeekLasts169Hours() {
        let calendar = T.jerusalem
        // Sunday first: the 25-hour Sunday opens its week.
        let week = CalendarWeek(containing: T.key("2026-10-27"))
        #expect(week.firstDay.string == "2026-10-25")
        let interval = week.dateInterval(in: calendar)
        #expect(interval.start == T.utc(2026, 10, 24, 21, 0))
        #expect(interval.end == T.utc(2026, 10, 31, 22, 0))
        #expect(interval.duration == 169 * T.hour)
        #expect(week.previous.dateInterval(in: calendar).duration == 168 * T.hour)
        #expect(week.next.dateInterval(in: calendar).duration == 168 * T.hour)
        // Monday first: the 25-hour Sunday closes the week before.
        let mondayWeek = CalendarWeek(containing: T.key("2026-10-25"), firstWeekday: 2)
        #expect(mondayWeek.firstDay.string == "2026-10-19")
        #expect(mondayWeek.dateInterval(in: calendar).duration == 169 * T.hour)
        #expect(mondayWeek.next.dateInterval(in: calendar).duration == 168 * T.hour)
    }

    @Test func bothOccurrencesOfTheRepeatedHourAreInTheSameWeek() {
        let calendar = T.jerusalem
        let first = T.utc(2026, 10, 24, 22, 30) // 01:30 summer time
        let second = T.utc(2026, 10, 24, 23, 30) // 01:30 winter time
        #expect(Schedule.week(containing: first, calendar: calendar) == Schedule.week(containing: second, calendar: calendar))
        #expect(Schedule.week(containing: first, calendar: calendar).firstDay.string == "2026-10-25")
        // One hour before midnight on Saturday is still the week before.
        #expect(Schedule.week(containing: T.utc(2026, 10, 24, 20, 30), calendar: calendar).firstDay.string == "2026-10-18")
    }
}
