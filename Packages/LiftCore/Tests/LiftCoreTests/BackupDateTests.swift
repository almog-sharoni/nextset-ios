import Foundation
import Testing
@testable import LiftCore

@Suite("Backup: dates")
struct BackupDateTests {
    /// Parses a backup date that must be valid.
    private func instant(_ text: String) throws -> Date {
        try #require(BackupDate.date(from: text), "\(text) should parse")
    }

    // MARK: Writing

    @Test func wholeSecondIsWrittenWithThreeZeroDigits() {
        #expect(BackupDate.string(from: Fixed.now) == "2026-05-28T20:26:40.000Z")
    }

    @Test(arguments: [
        (0.0, "1970-01-01T00:00:00.000Z"),
        (978_307_200.0, "2001-01-01T00:00:00.000Z"),
        (951_782_400.0, "2000-02-29T00:00:00.000Z"),
        (1_709_251_199.0, "2024-02-29T23:59:59.000Z"),
        (1_709_251_200.0, "2024-03-01T00:00:00.000Z"),
        (946_684_799.0, "1999-12-31T23:59:59.000Z"),
        (-1.0, "1969-12-31T23:59:59.000Z"),
        (-0.5, "1969-12-31T23:59:59.500Z"),
        (-86_400.0, "1969-12-31T00:00:00.000Z"),
        (-2_208_988_800.0, "1900-01-01T00:00:00.000Z"),
        (4_102_444_800.0, "2100-01-01T00:00:00.000Z"),
        (1_780_000_000.5, "2026-05-28T20:26:40.500Z"),
        (1_780_000_000.25, "2026-05-28T20:26:40.250Z"),
        (1_780_000_000.125, "2026-05-28T20:26:40.125Z"),
    ])
    func knownMoments(secondsSince1970: Double, expected: String) {
        #expect(BackupDate.string(from: Date(timeIntervalSince1970: secondsSince1970)) == expected)
    }

    @Test func millisecondTextsRoundTripUnchanged() throws {
        var random = SyntheticRandom(seed: 11)
        for _ in 0..<5000 {
            let milliseconds = random.int(0...999)
            let second = random.int(0...59)
            let minute = random.int(0...59)
            let hour = random.int(0...23)
            let day = random.int(1...28)
            let month = random.int(1...12)
            let year = random.int(1990...2060)
            let text = BackupDate.padded(UInt64(year), width: 4) + "-" + BackupDate.padded(UInt64(month), width: 2)
                + "-" + BackupDate.padded(UInt64(day), width: 2) + "T" + BackupDate.padded(UInt64(hour), width: 2)
                + ":" + BackupDate.padded(UInt64(minute), width: 2) + ":" + BackupDate.padded(UInt64(second), width: 2)
                + "." + BackupDate.padded(UInt64(milliseconds), width: 3) + "Z"
            let date = try #require(BackupDate.date(from: text))
            #expect(BackupDate.string(from: date) == text)
        }
    }

    @Test func anyDateRoundTripsExactly() throws {
        var random = SyntheticRandom(seed: 12)
        for _ in 0..<20_000 {
            // 1902 to 2100 with whatever fraction a double holds, leaving out the 100 days on either
            // side of 2001-01-01, where a double is finer than the nine digits that are written.
            let magnitude = Double.random(in: 8_640_000..<3_124_137_600, using: &random)
            let interval = random.chance(0.5) ? magnitude : -magnitude
            let date = Date(timeIntervalSinceReferenceDate: interval)
            let text = try #require(BackupDate.string(from: date))
            let back = try #require(BackupDate.date(from: text))
            #expect(back == date, "\(text) lost precision")
            #expect(back.timeIntervalSinceReferenceDate == interval)
        }
    }

    @Test func datesNextToTheReferenceDateKeepNanoseconds() throws {
        var random = SyntheticRandom(seed: 18)
        for _ in 0..<5000 {
            let interval = Double.random(in: -8_640_000..<8_640_000, using: &random)
            let date = Date(timeIntervalSinceReferenceDate: interval)
            let text = try #require(BackupDate.string(from: date))
            let back = try #require(BackupDate.date(from: text))
            #expect(abs(back.timeIntervalSinceReferenceDate - interval) <= 1e-9, "\(text)")
        }
    }

    @Test func datesFromTheClockRoundTripExactly() throws {
        // Shapes a real clock produces: seconds since 1970 with nanoseconds, microseconds, milliseconds.
        var random = SyntheticRandom(seed: 13)
        for _ in 0..<5000 {
            let seconds = Double(random.int(1_600_000_000...1_900_000_000))
            for scale in [1e3, 1e6, 1e9] {
                let fraction = Double(random.int(0...Int(scale) - 1)) / scale
                let date = Date(timeIntervalSince1970: seconds + fraction)
                let text = try #require(BackupDate.string(from: date))
                #expect(BackupDate.date(from: text) == date)
            }
        }
    }

    @Test func fractionHasThreeToNineDigits() throws {
        var random = SyntheticRandom(seed: 14)
        for _ in 0..<2000 {
            let date = random.date(after: BackupFixtures.historyStart, within: 1e8)
            let text = try #require(BackupDate.string(from: date))
            let fraction = try #require(text.split(separator: ".").last).dropLast()
            #expect((3...9).contains(fraction.count), "\(text)")
            #expect(text.hasSuffix("Z"))
            #expect(text.count == 20 + fraction.count + 1)
        }
    }

    @Test func writingIsIdempotent() throws {
        var random = SyntheticRandom(seed: 15)
        for _ in 0..<2000 {
            let date = random.date(after: BackupFixtures.historyStart, within: 1e8)
            let text = try #require(BackupDate.string(from: date))
            let again = try #require(BackupDate.string(from: try instant(text)))
            #expect(again == text)
        }
    }

    @Test func oneMicrosecondApartStaysApart() throws {
        let first = Date(timeIntervalSinceReferenceDate: 801_692_800.123456)
        let second = Date(timeIntervalSinceReferenceDate: 801_692_800.123457)
        let firstText = try #require(BackupDate.string(from: first))
        let secondText = try #require(BackupDate.string(from: second))
        #expect(firstText != secondText)
        let firstBack = try #require(BackupDate.date(from: firstText))
        let secondBack = try #require(BackupDate.date(from: secondText))
        #expect(firstBack < secondBack)
        #expect(firstBack == first)
        #expect(secondBack == second)
    }

    @Test func roundingUpToTheNextSecondCarries() throws {
        // Closer to the next whole second than nine digits can show.
        let date = Date(timeIntervalSinceReferenceDate: 0.999_999_999_9)
        let text = try #require(BackupDate.string(from: date))
        #expect(text == "2001-01-01T00:00:01.000000000Z")
        let back = try #require(BackupDate.date(from: text))
        #expect(abs(back.timeIntervalSince(date)) < 1e-9)
    }

    @Test func datesThatCannotBeWrittenGiveNil() {
        #expect(BackupDate.string(from: Date(timeIntervalSinceReferenceDate: .infinity)) == nil)
        #expect(BackupDate.string(from: Date(timeIntervalSinceReferenceDate: -.infinity)) == nil)
        #expect(BackupDate.string(from: Date(timeIntervalSinceReferenceDate: .nan)) == nil)
        // Year 10000 and the year before year 0.
        #expect(BackupDate.string(from: Date(timeIntervalSince1970: 253_402_300_800)) == nil)
        #expect(BackupDate.string(from: Date(timeIntervalSince1970: -62_167_219_201)) == nil)
    }

    @Test func firstAndLastSupportedSeconds() throws {
        #expect(BackupDate.string(from: Date(timeIntervalSince1970: -62_167_219_200)) == "0000-01-01T00:00:00.000Z")
        #expect(BackupDate.string(from: Date(timeIntervalSince1970: -62_135_596_800)) == "0001-01-01T00:00:00.000Z")
        #expect(BackupDate.string(from: Date(timeIntervalSince1970: 253_402_300_799)) == "9999-12-31T23:59:59.000Z")
        // Foundation's far-away sentinels can be written and read back.
        for sentinel in [Date.distantPast, Date.distantFuture] {
            let text = try #require(BackupDate.string(from: sentinel))
            #expect(BackupDate.date(from: text) == sentinel)
        }
    }

    // MARK: Reading

    @Test(arguments: [
        "2026-05-28T20:26:40Z",
        "2026-05-28T20:26:40.0Z",
        "2026-05-28T20:26:40.000Z",
        "2026-05-28T20:26:40.000000000Z",
        "2026-05-28T20:26:40,000Z",
        "2026-05-28t20:26:40z",
        "2026-05-28 20:26:40Z",
        "2026-05-28T23:26:40+03:00",
        "2026-05-28T23:26:40+0300",
        "2026-05-28T23:26:40+03",
        "2026-05-28T15:26:40-05:00",
        "2026-05-29T01:56:40+05:30",
        "2026-05-28T20:26:40+00:00",
        "2026-05-28T20:26:40-00:00",
    ])
    func acceptedFormsOfTheSameMoment(text: String) {
        #expect(BackupDate.date(from: text) == Fixed.now)
    }

    @Test func minutesWithoutSecondsAreAccepted() {
        #expect(BackupDate.date(from: "2026-05-28T20:26Z") == Fixed.now.addingTimeInterval(-40))
        #expect(BackupDate.date(from: "2026-05-28T23:26+03:00") == Fixed.now.addingTimeInterval(-40))
    }

    @Test func fractionsOfAnyLengthAreRead() throws {
        #expect(BackupDate.date(from: "2026-05-28T20:26:40.5Z") == Fixed.now.addingTimeInterval(0.5))
        #expect(BackupDate.date(from: "2026-05-28T20:26:40.25Z") == Fixed.now.addingTimeInterval(0.25))
        #expect(BackupDate.date(from: "2026-05-28T20:26:40.125Z") == Fixed.now.addingTimeInterval(0.125))
        let long = try instant("2026-05-28T20:26:40.123456789012345678901234567890Z")
        #expect(abs(long.timeIntervalSince(Fixed.now) - 0.123456789) < 1e-6)
    }

    @Test func israelClockChangeOffsets() {
        // The same moments written with the winter (+02:00) and summer (+03:00) offsets.
        #expect(BackupDate.date(from: "2026-03-27T01:30:00+02:00") == BackupDate.date(from: "2026-03-26T23:30:00Z"))
        #expect(BackupDate.date(from: "2026-03-27T03:30:00+03:00") == BackupDate.date(from: "2026-03-27T00:30:00Z"))
    }

    @Test(arguments: [
        "",
        "2026-05-28",
        "2026-05-28T20:26:40",
        "2026-05-28T20:26:40.123",
        "20260528T202640Z",
        "2026-5-28T20:26:40Z",
        "2026-13-01T00:00:00Z",
        "2026-00-10T00:00:00Z",
        "2026-02-30T00:00:00Z",
        "2026-02-29T00:00:00Z",
        "2100-02-29T00:00:00Z",
        "2026-04-31T00:00:00Z",
        "2026-05-00T00:00:00Z",
        "2026-05-28T24:00:00Z",
        "2026-05-28T23:60:00Z",
        "2026-05-28T23:59:60Z",
        "2026-05-28T20:26:40.Z",
        "2026-05-28T20:26:40Zjunk",
        " 2026-05-28T20:26:40Z",
        "2026-05-28T20:26:40Z ",
        "2026-05-28T20:26:40+3",
        "2026-05-28T20:26:40+24:00",
        "2026-05-28T20:26:40+03:60",
        "2026-05-28T20:26:40+03:0",
        "٢٠٢٦-05-28T20:26:40Z",
        "1780000000",
        "not a date",
    ])
    func rejectedTexts(text: String) {
        #expect(BackupDate.date(from: text) == nil)
    }

    @Test func leapDaysAreAccepted() {
        #expect(BackupDate.date(from: "2024-02-29T00:00:00Z") != nil)
        #expect(BackupDate.date(from: "2000-02-29T00:00:00Z") != nil)
    }

    // MARK: Against Foundation

    @Test func agreesWithFoundationOnWholeSeconds() throws {
        let formatter = ISO8601DateFormatter()
        var random = SyntheticRandom(seed: 16)
        for _ in 0..<2000 {
            let date = Date(timeIntervalSince1970: Double(random.int(-2_000_000_000...4_000_000_000)))
            let foundationText = formatter.string(from: date)
            let ours = try #require(BackupDate.string(from: date))
            #expect(ours == foundationText.dropLast() + ".000Z")
            #expect(BackupDate.date(from: foundationText) == date)
            #expect(formatter.date(from: foundationText) == BackupDate.date(from: ours))
        }
    }

    @Test func civilDayConversionsAreInverse() {
        #expect(BackupDate.daysFromCivil(year: 1970, month: 1, day: 1) == 0)
        #expect(BackupDate.daysFromCivil(year: 2000, month: 3, day: 1) == 11_017)
        #expect(BackupDate.daysFromCivil(year: 1969, month: 12, day: 31) == -1)
        var previous = BackupDate.civilFromDays(-300_001)
        var failures = 0
        for days in Int64(-300_000)...Int64(300_000) {
            let civil = BackupDate.civilFromDays(days)
            if BackupDate.daysFromCivil(year: civil.year, month: civil.month, day: civil.day) != days {
                failures += 1
            }
            // Consecutive days: either the next day of the month, or the first of the next month.
            let sameMonth = civil.year == previous.year && civil.month == previous.month
                && civil.day == previous.day + 1
            let nextMonth = civil.day == 1
                && previous.day == BackupDate.daysInMonth(previous.month, year: Int(previous.year))
                && (civil.month == previous.month % 12 + 1)
            if !(sameMonth || nextMonth) {
                failures += 1
            }
            previous = civil
        }
        #expect(failures == 0)
    }

    // MARK: Local wall-clock text

    @Test func localTextInJerusalemFollowsTheClockChange() throws {
        let jerusalem = try #require(TimeZone(identifier: "Asia/Jerusalem"))
        // Winter, UTC+2.
        #expect(
            BackupDate.localDateTimeString(from: try instant("2026-01-15T21:30:00Z"), timeZone: jerusalem)
                == "2026-01-15T23:30:00"
        )
        // Summer, UTC+3, crossing midnight.
        #expect(
            BackupDate.localDateTimeString(from: try instant("2026-07-15T21:30:00Z"), timeZone: jerusalem)
                == "2026-07-16T00:30:00"
        )
        // The night the clock goes forward (Friday 27 March 2026, 02:00 becomes 03:00).
        #expect(
            BackupDate.localDateTimeString(from: try instant("2026-03-26T23:59:59Z"), timeZone: jerusalem)
                == "2026-03-27T01:59:59"
        )
        #expect(
            BackupDate.localDateTimeString(from: try instant("2026-03-27T00:00:00Z"), timeZone: jerusalem)
                == "2026-03-27T03:00:00"
        )
        // The night it goes back (Sunday 25 October 2026, 02:00 becomes 01:00).
        #expect(
            BackupDate.localDateTimeString(from: try instant("2026-10-24T22:30:00Z"), timeZone: jerusalem)
                == "2026-10-25T01:30:00"
        )
        #expect(
            BackupDate.localDateTimeString(from: try instant("2026-10-24T23:30:00Z"), timeZone: jerusalem)
                == "2026-10-25T01:30:00"
        )
    }

    @Test func localTextDropsFractionsAndUsesTheZone() throws {
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        let date = Fixed.now.addingTimeInterval(0.999)
        #expect(BackupDate.localDateTimeString(from: date, timeZone: utc) == "2026-05-28T20:26:40")
        #expect(BackupDate.localDateTimeString(from: date, timeZone: newYork) == "2026-05-28T16:26:40")
        #expect(BackupDate.localDateTimeString(from: Date(timeIntervalSinceReferenceDate: .nan), timeZone: utc) == nil)
    }

    // MARK: JSON strategies

    @Test func strategiesRoundTripThroughFoundationCoders() throws {
        var random = SyntheticRandom(seed: 17)
        let dates = (0..<500).map { _ in random.date(after: BackupFixtures.historyStart, within: 1e8) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = BackupDate.encodingStrategy
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = BackupDate.decodingStrategy
        let data = try encoder.encode(dates)
        #expect(try decoder.decode([Date].self, from: data) == dates)
        #expect(String(decoding: try encoder.encode([Fixed.now]), as: UTF8.self) == "[\"2026-05-28T20:26:40.000Z\"]")
    }

    @Test func decodingStrategyRejectsBadTextAndNumbers() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = BackupDate.decodingStrategy
        #expect(throws: DecodingError.self) {
            _ = try decoder.decode([Date].self, from: Data("[\"2026-05-28\"]".utf8))
        }
        #expect(throws: DecodingError.self) {
            _ = try decoder.decode([Date].self, from: Data("[1780000000]".utf8))
        }
    }

    @Test func encodingStrategyRejectsDatesOutOfRange() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = BackupDate.encodingStrategy
        #expect(throws: EncodingError.self) {
            _ = try encoder.encode([Date(timeIntervalSinceReferenceDate: .infinity)])
        }
    }
}
