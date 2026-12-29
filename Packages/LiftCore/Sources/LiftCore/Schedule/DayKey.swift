import Foundation

/// A calendar day ("2026-03-27") without a time or a time zone.
///
/// A `DayKey` is what NextSet means by "a day": the local day a workout was started on, the day a
/// weigh-in belongs to, the key of a ``DailyNutritionRecord``. Its text form is `"yyyy-MM-dd"`.
///
/// **Which day an instant belongs to** is decided once, by ``init(_:calendar:)``, from the time zone
/// of the calendar the caller passes. After that all arithmetic (``adding(days:)``, ``days(to:)``,
/// ``weekday``) is done on calendar dates and never on seconds, so it cannot go wrong on days that
/// last 23 or 25 hours when the clocks change.
///
/// **The key is always a Gregorian date**, whatever calendar the device uses (Hebrew, Buddhist, …):
/// only the calendar's *time zone* is read. This keeps keys stable in backups and between devices.
/// The seven-day week and the moment a day starts are the same in every calendar Foundation offers,
/// so nothing else depends on the calendar's identifier.
///
/// Valid keys are the days from `0001-01-01` to `9999-12-31` of the proleptic Gregorian calendar.
public struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    /// The Gregorian year, 1…9999.
    public let year: Int
    /// The month, 1 = January … 12 = December.
    public let month: Int
    /// The day of the month, starting at 1.
    public let day: Int

    // MARK: Creating a key

    /// Creates a key from its parts, or `nil` when they do not name a real day (month 13, 30 February,
    /// 29 February outside a leap year, a year outside 1…9999).
    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month),
              day >= 1, day <= DayKey.daysInMonth(year: year, month: month)
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The local day `date` falls on, in the time zone of `calendar`.
    ///
    /// Only the calendar's time zone is used; the key is a Gregorian date even when `calendar` is
    /// not Gregorian (see the type documentation).
    /// - Parameters:
    ///   - date: Any instant.
    ///   - calendar: The calendar whose time zone decides where days start and end.
    public init(_ date: Date, calendar: Calendar) {
        self.init(date, gregorian: DayKey.gregorian(matching: calendar))
    }

    /// Parses the text form `"yyyy-MM-dd"`: exactly four, two and two ASCII digits separated by
    /// hyphens. Returns `nil` for any other text and for dates that do not exist.
    public init?(_ string: String) {
        let bytes = Array(string.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-") else {
            return nil
        }
        func number(_ range: Range<Int>) -> Int? {
            var value = 0
            for byte in bytes[range] {
                guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else { return nil }
                value = value * 10 + Int(byte - UInt8(ascii: "0"))
            }
            return value
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10) else {
            return nil
        }
        self.init(year: year, month: month, day: day)
    }

    // MARK: Text form

    /// The text form `"yyyy-MM-dd"`, zero padded, with ASCII digits in every locale.
    public var string: String {
        DayKey.padded(year, to: 4) + "-" + DayKey.padded(month, to: 2) + "-" + DayKey.padded(day, to: 2)
    }

    /// Same as ``string``.
    public var description: String { string }

    /// The text form of the local day `date` falls on: `DayKey(date, calendar: calendar).string`.
    /// This is the value to store in ``DailyNutritionRecord/dayKey``.
    public static func string(for date: Date, calendar: Calendar) -> String {
        DayKey(date, calendar: calendar).string
    }

    // MARK: Day arithmetic (calendar days, never seconds)

    /// The weekday in `Calendar` convention: 1 = Sunday … 7 = Saturday.
    public var weekday: Int {
        // 1970-01-01 (ordinal 0) was a Thursday (5).
        DayKey.floorMod(ordinal + 4, 7) + 1
    }

    /// The day `days` calendar days after this one (before it when `days` is negative).
    public func adding(days: Int) -> DayKey {
        DayKey(ordinal: ordinal + days)
    }

    /// The following day.
    public var next: DayKey { adding(days: 1) }

    /// The preceding day.
    public var previous: DayKey { adding(days: -1) }

    /// The number of calendar days from this day to `other`: positive when `other` is later, `0` for
    /// the same day. A day that lasts 23 or 25 hours still counts as exactly one.
    public func days(to other: DayKey) -> Int {
        other.ordinal - ordinal
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    // MARK: Back to instants

    /// The first instant of this day in the time zone of `calendar`.
    ///
    /// Normally that is local midnight. In a time zone whose clock change skips midnight it is the
    /// first instant that exists on the day.
    public func startDate(in calendar: Calendar) -> Date {
        let gregorian = DayKey.gregorian(matching: calendar)
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        // Noon exists on every day in every time zone, so the lookup cannot land in a clock-change
        // gap. A valid key always resolves; the fallback only keeps the function total.
        guard let noon = gregorian.date(from: components) else { return .distantPast }
        return gregorian.startOfDay(for: noon)
    }

    /// The span of this day in the time zone of `calendar`: from its first instant up to the first
    /// instant of the next day. It lasts 24 hours, or 23 / 25 hours when the clocks change.
    public func dateInterval(in calendar: Calendar) -> DateInterval {
        let start = startDate(in: calendar)
        let end = next.startDate(in: calendar)
        return DateInterval(start: start, end: max(start, end))
    }

    // MARK: Codable

    /// Decodes the text form `"yyyy-MM-dd"`. Throws `DecodingError.dataCorrupted` for any other text.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let key = DayKey(text) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "\"\(text)\" is not a day in the form yyyy-MM-dd"
            )
        }
        self = key
    }

    /// Encodes the text form `"yyyy-MM-dd"` as a single string.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(string)
    }

    // MARK: Internals

    /// A Gregorian calendar in the time zone of `calendar`. Day keys and week math only ever read
    /// the caller's time zone, so results do not depend on the device calendar's identifier.
    static func gregorian(matching calendar: Calendar) -> Calendar {
        if calendar.identifier == .gregorian { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    /// The local day of `date`, read with a calendar that is already known to be Gregorian. Lets
    /// callers that convert many dates build the calendar once.
    init(_ date: Date, gregorian: Calendar) {
        let components = gregorian.dateComponents([.year, .month, .day], from: date)
        self.init(
            uncheckedYear: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    /// Creates a key from the number of days since 1970-01-01 (negative for earlier days).
    init(ordinal: Int) {
        // Civil-from-days algorithm for the proleptic Gregorian calendar (H. Hinnant).
        let shifted = ordinal + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        self.init(uncheckedYear: year, month: month, day: day)
    }

    /// The number of days since 1970-01-01 (negative for earlier days).
    var ordinal: Int {
        // Days-from-civil algorithm for the proleptic Gregorian calendar (H. Hinnant).
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    private init(uncheckedYear year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 4, 6, 9, 11: return 30
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        default: return 31
        }
    }

    private static func padded(_ value: Int, to width: Int) -> String {
        let digits = String(value)
        return digits.count >= width ? digits : String(repeating: "0", count: width - digits.count) + digits
    }

    static func floorMod(_ value: Int, _ modulus: Int) -> Int {
        let remainder = value % modulus
        return remainder < 0 ? remainder + modulus : remainder
    }
}
