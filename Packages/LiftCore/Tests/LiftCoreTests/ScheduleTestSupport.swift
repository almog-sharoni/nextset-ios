import Foundation
import Testing
@testable import LiftCore

/// Calendars, instants and comparisons shared by the Schedule, Trend, Nutrition and RestTimer tests.
enum TimeFixtures {
    static let jerusalemZone = TimeZone(identifier: "Asia/Jerusalem")!
    static let utcZone = TimeZone(identifier: "UTC")!
    static let losAngelesZone = TimeZone(identifier: "America/Los_Angeles")!

    /// A Gregorian calendar in `zone`.
    static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    /// Gregorian calendar in Israel time: UTC+2 in winter, UTC+3 in summer.
    static let jerusalem = calendar(jerusalemZone)
    static let utcCalendar = calendar(utcZone)
    static let losAngeles = calendar(losAngelesZone)

    /// The instant of a wall-clock time in `calendar` (Israel by default). Do not use it for a time
    /// that is skipped or repeated by a clock change: use ``utc(_:_:_:_:_:_:)`` for those.
    static func local(
        _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, _ second: Int = 0,
        in calendar: Calendar = jerusalem
    ) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        return calendar.date(from: components)!
    }

    /// The instant of a UTC wall-clock time.
    static func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        local(year, month, day, hour, minute, second, in: utcCalendar)
    }

    /// Parses `"yyyy-MM-dd"`, failing the test when the text is not a day.
    static func key(_ text: String) -> DayKey {
        DayKey(text)!
    }

    /// `true` when `value` is within `tolerance` of `expected`. `nil` is never close.
    static func close(_ value: Double?, _ expected: Double, tolerance: Double = 1e-9) -> Bool {
        guard let value else { return false }
        return abs(value - expected) <= tolerance
    }

    static let hour: TimeInterval = 3_600
}

/// Plans and workouts for the schedule tests. The example plan is the one from the spec:
/// Upper A on Sunday, Lower A on Monday, Upper B on Wednesday, Lower B on Thursday.
enum ScheduleFixtures {
    static let upperA = Fixed.uuid(2001)
    static let lowerA = Fixed.uuid(2002)
    static let upperB = Fixed.uuid(2003)
    static let lowerB = Fixed.uuid(2004)

    static func planDay(_ id: UUID, _ name: String, weekday: Int?, sortOrder: Int) -> PlanDayRecord {
        PlanDayRecord(id: id, name: name, weekday: weekday, colorHex: "#C8202F", sortOrder: sortOrder, updatedAt: Fixed.now)
    }

    static func plan(
        _ days: [PlanDayRecord],
        blockStartDate: Date? = nil,
        blockLengthWeeks: Int? = nil,
        deloadEveryWeeks: Int? = nil
    ) -> PlanRecord {
        PlanRecord(
            id: Fixed.uuid(2000),
            name: "Test plan",
            isActive: true,
            days: days,
            blockStartDate: blockStartDate,
            blockLengthWeeks: blockLengthWeeks,
            deloadEveryWeeks: deloadEveryWeeks,
            updatedAt: Fixed.now
        )
    }

    static let exampleDays = [
        planDay(upperA, "Upper A", weekday: 1, sortOrder: 0),
        planDay(lowerA, "Lower A", weekday: 2, sortOrder: 1),
        planDay(upperB, "Upper B", weekday: 4, sortOrder: 2),
        planDay(lowerB, "Lower B", weekday: 5, sortOrder: 3),
    ]

    static let examplePlan = plan(exampleDays)

    /// A finished workout started from `planDay` at `start`, lasting `minutes`.
    static func done(_ number: Int, _ planDay: UUID?, start: Date, minutes: Double = 60) -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(3000 + number),
            planDayID: planDay,
            name: "Workout \(number)",
            colorHex: "#C8202F",
            startedAt: start,
            endedAt: start.addingTimeInterval(minutes * 60),
            status: .done,
            updatedAt: Fixed.now
        )
    }

    /// An open workout started from `planDay` at `start`.
    static func open(_ number: Int, _ planDay: UUID?, start: Date) -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(3000 + number),
            planDayID: planDay,
            name: "Workout \(number)",
            colorHex: "#C8202F",
            startedAt: start,
            updatedAt: Fixed.now
        )
    }

    static func workoutID(_ number: Int) -> UUID { Fixed.uuid(3000 + number) }
}
