import Foundation

/// Integer arithmetic on dates of the proleptic Gregorian calendar, shared by ``DayKey`` (calendar
/// days) and ``BackupDate`` (the date text of the backup file).
///
/// Nothing here uses `Calendar`, `DateFormatter` or a locale, so the results are the same on Linux
/// and on Apple platforms. Day counts are days since 1970-01-01 and are negative before it. The
/// algorithms are Howard Hinnant's `days_from_civil` and `civil_from_days`; they are exact for every
/// year this package handles (0…9999) and far beyond.
enum CivilDate {
    /// Days since 1970-01-01 of a proleptic Gregorian date (negative for earlier days).
    ///
    /// - Parameters:
    ///   - year: The Gregorian year.
    ///   - month: 1 = January … 12 = December.
    ///   - day: The day of the month, starting at 1.
    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = floorDivide(shiftedYear, 400)
        let yearOfEra = shiftedYear - era * 400
        let shiftedMonth = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * shiftedMonth + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The proleptic Gregorian date of a count of days since 1970-01-01.
    static func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = days + 719_468
        let era = floorDivide(shifted, 146_097)
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }

    /// Whether `year` is a leap year of the proleptic Gregorian calendar.
    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// The number of days of `month` (1…12) in the proleptic Gregorian `year`.
    static func daysInMonth(_ month: Int, year: Int) -> Int {
        switch month {
        case 2: return isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Integer division rounding towards negative infinity (`divisor` must be positive).
    static func floorDivide<Value: SignedInteger>(_ value: Value, _ divisor: Value) -> Value {
        let quotient = value / divisor
        return value % divisor < 0 ? quotient - 1 : quotient
    }

    /// The remainder of ``floorDivide(_:_:)``: always in `0..<modulus` (`modulus` must be positive).
    static func floorMod<Value: SignedInteger>(_ value: Value, _ modulus: Value) -> Value {
        let remainder = value % modulus
        return remainder < 0 ? remainder + modulus : remainder
    }

    /// `value` in decimal with ASCII digits, left-padded with zeros to `width` characters. A value
    /// with more digits is not cut.
    static func padded<Value: BinaryInteger>(_ value: Value, width: Int) -> String {
        let text = String(value)
        return text.count >= width ? text : String(repeating: "0", count: width - text.count) + text
    }
}
