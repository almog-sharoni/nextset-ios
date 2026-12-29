import Foundation

/// The date format of the backup file: ISO 8601 in UTC with fractional seconds, for example
/// `2026-05-28T20:26:40.125Z`.
///
/// Foundation's `.iso8601` strategy drops fractions of a second, so a restored record would not equal
/// the exported one and `updatedAt` comparisons would be off. This type formats and parses dates
/// with integer arithmetic only (no `DateFormatter`, no `Calendar`, no locale), so the result is the
/// same on Linux and on Apple platforms.
///
/// **Writing.** A date is written in UTC with at least three fractional digits. More digits (up to
/// nine) are added only when they are needed to get back exactly the same `Date`, so the round trip
/// `date(from: string(from: date))` is exact, not merely exact to the millisecond. A date that
/// already sits on a millisecond is written with exactly three digits.
///
/// **Reading.** The parser accepts `YYYY-MM-DD`, then `T` (or `t`, or one space), then `hh:mm` or
/// `hh:mm:ss`, an optional fraction of any length after `.` or `,`, and a mandatory zone: `Z`, or an
/// offset `+hh:mm`, `+hhmm` or `+hh`. A text without a zone is rejected, because it would not name
/// one moment in time.
///
/// Years `0000` to `9999` of the proleptic Gregorian calendar are supported. Leap seconds (`:60`) are
/// not.
public enum BackupDate {
    // MARK: Formatting

    /// The backup text of `date`: UTC, at least millisecond precision, exact round trip.
    ///
    /// - Parameter date: The moment to write.
    /// - Returns: For example `2026-05-28T20:26:40.000Z`, or `nil` when the date cannot be written
    ///   (not finite, or outside the years 0000 to 9999).
    public static func string(from date: Date) -> String? {
        let interval = date.timeIntervalSinceReferenceDate
        guard interval.isFinite, abs(interval) < 1e12 else { return nil }
        let wholeDouble = interval.rounded(.down)
        let whole = Int64(wholeDouble)
        // Exact: the difference of a double and its floor is representable.
        let fraction = interval - wholeDouble

        var seconds = whole
        var digits: UInt64 = 0
        var digitCount = minimumFractionDigits
        for count in minimumFractionDigits...maximumWrittenFractionDigits {
            let scale = powersOfTen[count]
            var candidateSeconds = whole
            var candidateDigits = UInt64((fraction * Double(scale)).rounded())
            if candidateDigits >= scale {
                candidateDigits -= scale
                candidateSeconds += 1
            }
            seconds = candidateSeconds
            digits = candidateDigits
            digitCount = count
            if compose(seconds: candidateSeconds, digits: candidateDigits, digitCount: count) == interval {
                break
            }
        }

        guard let stamp = civilText(unixSeconds: seconds + referenceDateUnixSeconds, separator: "T") else {
            return nil
        }
        return stamp + "." + padded(digits, width: digitCount) + "Z"
    }

    /// The local wall-clock text of `date` in `timeZone`, to the second and without a zone, for
    /// example `2026-05-28T23:26:40`. This is the date format of the CSV export.
    ///
    /// The Gregorian calendar is always used, whatever calendar the user's device shows.
    ///
    /// - Parameters:
    ///   - date: The moment to write.
    ///   - timeZone: The zone whose wall clock is wanted (normally `calendar.timeZone`).
    /// - Returns: `YYYY-MM-DDThh:mm:ss`, or `nil` when the date cannot be written.
    public static func localDateTimeString(from date: Date, timeZone: TimeZone) -> String? {
        let interval = date.timeIntervalSince1970
        guard interval.isFinite, abs(interval) < 1e12 else { return nil }
        let unixSeconds = Int64(interval.rounded(.down))
        let offset = Int64(timeZone.secondsFromGMT(for: date))
        return civilText(unixSeconds: unixSeconds + offset, separator: "T")
    }

    // MARK: Parsing

    /// Parses a backup date. See the type documentation for the accepted forms.
    ///
    /// - Parameter string: The text to read, without surrounding white space.
    /// - Returns: The moment in time, or `nil` when the text is not a valid date with a zone.
    public static func date(from string: String) -> Date? {
        var scanner = ByteScanner(bytes: Array(string.utf8))

        guard let year = scanner.number(digits: 4), scanner.skip("-"),
              let month = scanner.number(digits: 2), scanner.skip("-"),
              let day = scanner.number(digits: 2)
        else { return nil }
        guard scanner.skip("T") || scanner.skip("t") || scanner.skip(" ") else { return nil }
        guard let hour = scanner.number(digits: 2), scanner.skip(":"),
              let minute = scanner.number(digits: 2)
        else { return nil }
        var second = 0
        if scanner.skip(":") {
            guard let value = scanner.number(digits: 2) else { return nil }
            second = value
        }

        var digits: UInt64 = 0
        var digitCount = 0
        if scanner.skip(".") || scanner.skip(",") {
            var seen = 0
            while let digit = scanner.digit() {
                seen += 1
                // Digits beyond what a `Date` can hold are read and ignored.
                if digitCount < maximumReadFractionDigits {
                    digits = digits * 10 + UInt64(digit)
                    digitCount += 1
                }
            }
            guard seen > 0 else { return nil }
        }

        var offsetSeconds = 0
        if scanner.skip("Z") || scanner.skip("z") {
            offsetSeconds = 0
        } else {
            let sign: Int
            if scanner.skip("+") {
                sign = 1
            } else if scanner.skip("-") {
                sign = -1
            } else {
                return nil
            }
            guard let offsetHours = scanner.number(digits: 2) else { return nil }
            var offsetMinutes = 0
            if !scanner.isAtEnd {
                _ = scanner.skip(":")
                guard let value = scanner.number(digits: 2) else { return nil }
                offsetMinutes = value
            }
            guard offsetHours <= 23, offsetMinutes <= 59 else { return nil }
            offsetSeconds = sign * (offsetHours * 3600 + offsetMinutes * 60)
        }
        guard scanner.isAtEnd else { return nil }

        guard (0...9999).contains(year), (1...12).contains(month),
              (1...daysInMonth(month, year: year)).contains(day),
              hour <= 23, minute <= 59, second <= 59
        else { return nil }

        let days = daysFromCivil(year: Int64(year), month: month, day: day)
        let unixSeconds = days * 86_400 + Int64(hour * 3600 + minute * 60 + second) - Int64(offsetSeconds)
        let interval = compose(
            seconds: unixSeconds - referenceDateUnixSeconds,
            digits: digits,
            digitCount: digitCount
        )
        return Date(timeIntervalSinceReferenceDate: interval)
    }

    // MARK: JSON strategies

    /// A `JSONDecoder` strategy that reads dates in the backup format.
    public static var decodingStrategy: JSONDecoder.DateDecodingStrategy {
        .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = BackupDate.date(from: text) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "\"\(text)\" is not an ISO 8601 date and time with a zone, "
                        + "such as 2026-05-28T20:26:40.000Z"
                )
            }
            return date
        }
    }

    /// A `JSONEncoder` strategy that writes dates in the backup format.
    ///
    /// The backup itself is written by ``BackupCoder``; this strategy is for other encoders that
    /// want the same lossless dates.
    public static var encodingStrategy: JSONEncoder.DateEncodingStrategy {
        .custom { date, encoder in
            guard let text = BackupDate.string(from: date) else {
                throw EncodingError.invalidValue(
                    date,
                    EncodingError.Context(
                        codingPath: encoder.codingPath,
                        debugDescription: "The date is outside the years 0000 to 9999"
                    )
                )
            }
            var container = encoder.singleValueContainer()
            try container.encode(text)
        }
    }

    // MARK: Internals

    /// Seconds from 1970-01-01T00:00:00Z to the reference date 2001-01-01T00:00:00Z.
    static let referenceDateUnixSeconds: Int64 = 978_307_200
    /// Every written date has at least millisecond digits.
    static let minimumFractionDigits = 3
    /// A nanosecond is finer than a `Date` can resolve for any date later than April 2001.
    static let maximumWrittenFractionDigits = 9
    /// The largest digit count whose value fits in `UInt64`.
    static let maximumReadFractionDigits = 18

    /// 10^0 ... 10^18.
    static let powersOfTen: [UInt64] = {
        var powers: [UInt64] = [1]
        for _ in 1...18 { powers.append(powers[powers.count - 1] * 10) }
        return powers
    }()

    /// The one place where a date's seconds and its fraction digits become a time interval, used by
    /// both the formatter (to check a candidate) and the parser, so that the two always agree.
    static func compose(seconds: Int64, digits: UInt64, digitCount: Int) -> Double {
        guard digits != 0 else { return Double(seconds) }
        return Double(seconds) + Double(digits) / Double(powersOfTen[digitCount])
    }

    /// `YYYY-MM-DD<separator>hh:mm:ss` for a count of seconds since 1970 that is already shifted to
    /// the wanted zone. `nil` outside the years 0000 to 9999.
    static func civilText(unixSeconds: Int64, separator: String) -> String? {
        let days = floorDivide(unixSeconds, 86_400)
        let secondOfDay = Int(unixSeconds - days * 86_400)
        let civil = civilFromDays(days)
        guard (0...9999).contains(civil.year) else { return nil }
        return padded(UInt64(civil.year), width: 4) + "-" + padded(UInt64(civil.month), width: 2) + "-"
            + padded(UInt64(civil.day), width: 2) + separator
            + padded(UInt64(secondOfDay / 3600), width: 2) + ":"
            + padded(UInt64(secondOfDay % 3600 / 60), width: 2) + ":"
            + padded(UInt64(secondOfDay % 60), width: 2)
    }

    /// Days since 1970-01-01 of a proleptic Gregorian date (Howard Hinnant's `days_from_civil`).
    static func daysFromCivil(year: Int64, month: Int, day: Int) -> Int64 {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = floorDivide(shiftedYear, 400)
        let yearOfEra = shiftedYear - era * 400
        let shiftedMonth = Int64(month > 2 ? month - 3 : month + 9)
        let dayOfYear = (153 * shiftedMonth + 2) / 5 + Int64(day) - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The proleptic Gregorian date of a count of days since 1970-01-01 (`civil_from_days`).
    static func civilFromDays(_ days: Int64) -> (year: Int64, month: Int, day: Int) {
        let shifted = days + 719_468
        let era = floorDivide(shifted, 146_097)
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let day = Int(dayOfYear - (153 * shiftedMonth + 2) / 5 + 1)
        let month = Int(shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9)
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }

    /// The number of days of `month` in the proleptic Gregorian `year`.
    static func daysInMonth(_ month: Int, year: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }

    /// Integer division rounding towards negative infinity (`divisor` must be positive).
    static func floorDivide(_ value: Int64, _ divisor: Int64) -> Int64 {
        let quotient = value / divisor
        return value % divisor < 0 ? quotient - 1 : quotient
    }

    /// `value` in decimal, left-padded with zeros to `width` characters.
    static func padded(_ value: UInt64, width: Int) -> String {
        let text = String(value)
        return text.count >= width ? text : String(repeating: "0", count: width - text.count) + text
    }

    /// A cursor over the ASCII bytes of a date text.
    private struct ByteScanner {
        let bytes: [UInt8]
        var index = 0

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        var isAtEnd: Bool { index >= bytes.count }

        /// Consumes `character` when it is next.
        mutating func skip(_ character: Unicode.Scalar) -> Bool {
            guard index < bytes.count, UInt32(bytes[index]) == character.value else { return false }
            index += 1
            return true
        }

        /// Consumes one ASCII digit when it is next.
        mutating func digit() -> Int? {
            guard index < bytes.count, (0x30...0x39).contains(bytes[index]) else { return nil }
            defer { index += 1 }
            return Int(bytes[index]) - 0x30
        }

        /// Consumes exactly `digits` ASCII digits and returns their value.
        mutating func number(digits: Int) -> Int? {
            let start = index
            var value = 0
            for _ in 0..<digits {
                guard let next = digit() else {
                    index = start
                    return nil
                }
                value = value * 10 + next
            }
            return value
        }
    }
}
