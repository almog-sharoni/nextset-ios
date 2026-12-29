import Foundation

/// Seven consecutive calendar days that start on the configured first weekday.
///
/// The week is a list of days, not a number of hours: the week of a clock change lasts 167 or 169
/// hours and still has exactly seven days.
public struct CalendarWeek: Hashable, Sendable {
    /// The first day of the week.
    public let firstDay: DayKey

    /// The week that contains `day`.
    /// - Parameters:
    ///   - day: Any day.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday. A value outside 1…7
    ///     is read as Sunday (see ``Schedule/normalizedFirstWeekday(_:)``).
    public init(containing day: DayKey, firstWeekday: Int = Schedule.defaultFirstWeekday) {
        let first = Schedule.normalizedFirstWeekday(firstWeekday)
        let offset = CivilDate.floorMod(day.weekday - first, 7)
        firstDay = day.adding(days: -offset)
    }

    /// The week that contains the local day of `date` in the time zone of `calendar`.
    ///
    /// `calendar.firstWeekday` is **not** read: the first weekday is an app setting and is passed
    /// explicitly.
    public init(containing date: Date, calendar: Calendar, firstWeekday: Int = Schedule.defaultFirstWeekday) {
        self.init(containing: DayKey(date, calendar: calendar), firstWeekday: firstWeekday)
    }

    private init(firstDay: DayKey) {
        self.firstDay = firstDay
    }

    /// The last (seventh) day of the week.
    public var lastDay: DayKey { firstDay.adding(days: 6) }

    /// The seven days of the week, in order.
    public var days: [DayKey] { (0..<7).map { firstDay.adding(days: $0) } }

    /// The weekday this week starts on, 1 = Sunday … 7 = Saturday.
    public var firstWeekday: Int { firstDay.weekday }

    /// Whether `day` is one of the seven days.
    public func contains(_ day: DayKey) -> Bool {
        firstDay <= day && day <= lastDay
    }

    /// Whether the local day of `date` (in the time zone of `calendar`) is one of the seven days.
    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        contains(DayKey(date, calendar: calendar))
    }

    /// The day of this week that falls on `weekday` (1 = Sunday … 7 = Saturday), or `nil` when
    /// `weekday` is outside 1…7.
    public func day(forWeekday weekday: Int) -> DayKey? {
        guard (1...7).contains(weekday) else { return nil }
        return firstDay.adding(days: CivilDate.floorMod(weekday - firstWeekday, 7))
    }

    /// The week `weeks` weeks after this one (before it when negative), starting on the same weekday.
    public func adding(weeks: Int) -> CalendarWeek {
        CalendarWeek(firstDay: firstDay.adding(days: weeks * 7))
    }

    /// The following week.
    public var next: CalendarWeek { adding(weeks: 1) }

    /// The preceding week.
    public var previous: CalendarWeek { adding(weeks: -1) }

    /// The number of whole weeks from this week to `other`: `0` for the same week, positive when
    /// `other` is later. Both weeks are expected to start on the same weekday; if they do not, the
    /// result is rounded down.
    public func weeks(to other: CalendarWeek) -> Int {
        let days = firstDay.days(to: other.firstDay)
        return (days - CivilDate.floorMod(days, 7)) / 7
    }

    /// The span of the week in the time zone of `calendar`: from the first instant of its first day
    /// up to the first instant of the next week. 168 hours, or 167 / 169 when the clocks change.
    public func dateInterval(in calendar: Calendar) -> DateInterval {
        let start = firstDay.startDate(in: calendar)
        let end = next.firstDay.startDate(in: calendar)
        return DateInterval(start: start, end: max(start, end))
    }
}
