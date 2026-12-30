import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The wording of the History tab (`HistoryText`) in English and Hebrew, in kg and lb.
@MainActor
@Suite("History text")
struct HistoryTextTests {
    /// The text without the invisible left-to-right isolates.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: LTR.start, with: "").replacingOccurrences(of: LTR.end, with: "")
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? Sample.base
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> DayKey {
        DayKey(date(year, month, day), calendar: utc)
    }

    private func summary(
        name: String = "Upper A",
        start: Date,
        duration: TimeInterval? = 52 * 60,
        sets: Int = 18,
        volumeKg: Double? = 8420.4,
        records: Int = 2
    ) -> HistoryWorkoutSummary {
        HistoryWorkoutSummary(
            id: Sample.id(1),
            name: name,
            colorHex: "#C8202F",
            startedAt: start,
            day: DayKey(start, calendar: utc),
            duration: duration,
            setCount: sets,
            volumeKg: volumeKg,
            recordCount: records,
            cardioCount: 0
        )
    }

    // MARK: Numbers

    @Test("Whole numbers are grouped in thousands, the same in every language")
    func grouping() {
        #expect(HistoryText.grouped(0) == "0")
        #expect(HistoryText.grouped(7) == "7")
        #expect(HistoryText.grouped(999.4) == "999")
        #expect(HistoryText.grouped(1000) == "1,000")
        #expect(HistoryText.grouped(8420.4) == "8,420")
        #expect(HistoryText.grouped(123_456.7) == "123,457")
        #expect(HistoryText.grouped(1_234_567) == "1,234,567")
        #expect(HistoryText.grouped(-1500) == "-1,500")
        #expect(HistoryText.grouped(-0.2) == "0")
        #expect(HistoryText.grouped(.infinity) == "–")
        #expect(HistoryText.grouped(.nan) == "–")
    }

    @Test("A volume is shown in the display unit; an unknown volume is blank, never 0")
    func volumes() {
        #expect(plain(HistoryText.volume(8420.4, unit: .kg)) == "8,420 kg")
        #expect(plain(HistoryText.volume(1000, unit: .lb)) == "2,205 lb")
        #expect(HistoryText.volume(nil, unit: .kg) == "–")
        #expect(HistoryText.volume(.nan, unit: .lb) == "–")
        #expect(HistoryText.volumeNumber(nil, unit: .kg) == "–")
        #expect(plain(HistoryText.volume(0, unit: .kg)) == "0 kg")
        // One left-to-right fragment, so the number and the unit stay together in Hebrew.
        #expect(HistoryText.volume(500, unit: .kg).hasPrefix(LTR.start))
        #expect(HistoryText.volume(500, unit: .kg).hasSuffix(LTR.end))

        #expect(HistoryText.spokenVolume(8420.4, unit: .kg, language: .english) == "Volume 8,420 kilograms")
        #expect(HistoryText.spokenVolume(1000, unit: .lb, language: .english) == "Volume 2,205 pounds")
        #expect(HistoryText.spokenVolume(nil, unit: .kg, language: .english).isEmpty)
        let hebrew = HistoryText.spokenVolume(8420.4, unit: .kg, language: .hebrew)
        #expect(hasHebrewLetters(hebrew) && hebrew.contains("8,420") && !hebrew.contains("%"))
    }

    @Test("Sets and records in words, singular and plural, in both languages")
    func counts() {
        #expect(HistoryText.sets(0, language: .english) == "No sets logged")
        #expect(HistoryText.sets(1, language: .english) == "1 set")
        #expect(HistoryText.sets(18, language: .english) == "18 sets")
        #expect(HistoryText.records(0, language: .english).isEmpty)
        #expect(HistoryText.records(1, language: .english) == "1 record")
        #expect(HistoryText.records(3, language: .english) == "3 records")
        for count in [0, 1, 18] {
            let text = HistoryText.sets(count, language: .hebrew)
            #expect(hasHebrewLetters(text) && !text.contains("%"), "sets \(count): \(text)")
        }
        for count in [1, 3] {
            let text = HistoryText.records(count, language: .hebrew)
            #expect(hasHebrewLetters(text) && !text.contains("%"), "records \(count): \(text)")
        }
        #expect(HistoryText.sets(18, language: .hebrew).contains("18"))
        #expect(HistoryText.records(3, language: .hebrew).contains("3"))
    }

    // MARK: Dates

    @Test("Month and day titles follow the language")
    func titles() throws {
        let march = HistoryMonth(containing: day(2026, 3, 15))
        #expect(HistoryText.monthTitle(march, language: .english) == "March 2026")
        let hebrewMonth = HistoryText.monthTitle(march, language: .hebrew)
        #expect(hasHebrewLetters(hebrewMonth) && hebrewMonth.contains("2026"))
        // The first and the last day of a month are in that month in every time zone.
        let december = HistoryMonth(containing: day(2025, 12, 31))
        #expect(HistoryText.monthTitle(december, language: .english) == "December 2025")
        #expect(HistoryText.monthTitle(december.next, language: .english) == "January 2026")

        let english = HistoryText.dayTitle(day(2026, 3, 8), language: .english)
        #expect(english.contains("Sunday") && english.contains("March") && english.contains("8"))
        #expect(!english.contains("2026"))
        let hebrew = HistoryText.dayTitle(day(2026, 3, 8), language: .hebrew)
        #expect(hasHebrewLetters(hebrew) && hebrew.contains("8"))
    }

    @Test("The time range is one left-to-right fragment; a missing end leaves the start alone")
    func timeRanges() {
        let start = date(2026, 3, 8, 18, 0)
        let range = HistoryText.timeRange(from: start, to: start.addingTimeInterval(52 * 60), calendar: utc, language: .hebrew)
        #expect(range.hasPrefix(LTR.start) && range.hasSuffix(LTR.end))
        #expect(plain(range) == "18:00 – 18:52")
        #expect(plain(HistoryText.timeRange(from: start, to: nil, calendar: utc, language: .hebrew)) == "18:00")
        let english = plain(HistoryText.timeRange(from: start, to: start.addingTimeInterval(52 * 60), calendar: utc, language: .english))
        #expect(english.contains("6:00") && english.contains("6:52") && english.contains("–"))
    }

    // MARK: Rows

    @Test("A workout row: relative day and duration, sets and volume; what is unknown is left out")
    func workoutRow() {
        let now = date(2026, 3, 15, 9, 30)
        let yesterday = summary(start: date(2026, 3, 14, 18))
        let whenLine = HistoryText.whenLine(of: yesterday, now: now, calendar: utc, language: .english)
        #expect(whenLine.hasPrefix("Yesterday · "))
        #expect(whenLine.contains("52"))
        #expect(plain(HistoryText.workLine(of: yesterday, unit: .kg, language: .english)) == "18 sets · 8,420 kg")
        #expect(plain(HistoryText.workLine(of: yesterday, unit: .lb, language: .english)) == "18 sets · 18,564 lb")

        let earlier = summary(start: date(2026, 3, 8, 18))
        let earlierLine = HistoryText.whenLine(of: earlier, now: now, calendar: utc, language: .english)
        #expect(earlierLine.contains("Sun") && earlierLine.contains("Mar") && earlierLine.contains("8"))
        #expect(!earlierLine.contains("2026"))
        let lastYear = HistoryText.whenLine(of: summary(start: date(2025, 3, 8, 18)), now: now, calendar: utc, language: .english)
        #expect(lastYear.contains("2025"))

        // No end time and no weights: no invented "0 min" and no "0 kg".
        let bare = summary(start: date(2026, 3, 14, 18), duration: nil, sets: 0, volumeKg: nil, records: 0)
        #expect(HistoryText.whenLine(of: bare, now: now, calendar: utc, language: .english) == "Yesterday")
        #expect(HistoryText.workLine(of: bare, unit: .kg, language: .english) == "No sets logged")

        let hebrew = HistoryText.workLine(of: yesterday, unit: .kg, language: .hebrew)
        #expect(hasHebrewLetters(hebrew) && plain(hebrew).contains("8,420 kg"))
    }

    @Test("VoiceOver reads a workout row in full: name, date, duration, sets, volume, records")
    func spokenWorkout() {
        let workout = summary(start: date(2026, 3, 12, 18))
        let english = HistoryText.spoken(workout, unit: .kg, calendar: utc, language: .english)
        #expect(english.hasPrefix("Upper A, Thursday"))
        #expect(english.contains("2026"))
        #expect(english.contains("52 minutes"))
        #expect(english.contains("18 sets"))
        #expect(english.contains("Volume 8,420 kilograms"))
        #expect(english.hasSuffix("2 records"))
        #expect(HistoryText.spoken(workout, unit: .lb, calendar: utc, language: .english).contains("pounds"))

        let hebrew = HistoryText.spoken(workout, unit: .kg, calendar: utc, language: .hebrew)
        #expect(hebrew.hasPrefix("Upper A, "))
        #expect(hasHebrewLetters(hebrew) && !hebrew.contains("%"))

        let bare = summary(start: date(2026, 3, 12, 18), duration: nil, sets: 0, volumeKg: nil, records: 0)
        let bareText = HistoryText.spoken(bare, unit: .kg, calendar: utc, language: .english)
        #expect(bareText.hasSuffix("No sets logged"))
        #expect(!bareText.contains("Volume") && !bareText.contains("record"))
    }

    // MARK: Cardio

    @Test("A cardio entry shows only the figures that were recorded")
    func cardio() {
        let now = date(2026, 3, 15, 9, 30)
        let walk = CardioRecord(
            id: Sample.id(2), date: date(2026, 3, 12, 20), type: .walk, minutes: 40, speedKmh: 5, updatedAt: now
        )
        #expect(HistoryText.cardioName(walk, language: .english) == "Walk")
        #expect(hasHebrewLetters(HistoryText.cardioName(walk, language: .hebrew)))
        let details = plain(HistoryText.cardioDetails(walk, language: .english))
        #expect(details.contains("40") && details.contains("5 km/h") && !details.contains("Incline"))
        let line = plain(HistoryText.cardioLine(of: walk, now: now, calendar: utc, language: .english))
        #expect(line.contains("Thu") && line.contains("12") && line.contains("5 km/h"))

        let treadmill = CardioRecord(
            id: Sample.id(3), date: date(2026, 3, 9, 19), type: .treadmill,
            minutes: 12, speedKmh: 5.5, inclinePercent: 6, updatedAt: now
        )
        let full = plain(HistoryText.cardioDetails(treadmill, language: .english))
        #expect(full.contains("12") && full.contains("5.5 km/h") && full.hasSuffix("Incline 6%"))
        let hebrew = HistoryText.cardioDetails(treadmill, language: .hebrew)
        #expect(hasHebrewLetters(hebrew) && plain(hebrew).contains("6%") && plain(hebrew).contains("5.5"))

        // A type the user typed is shown as typed; nothing recorded gives no figures at all.
        let custom = CardioRecord(id: Sample.id(4), date: date(2026, 3, 9, 19), type: "Padel", updatedAt: now)
        #expect(HistoryText.cardioName(custom, language: .hebrew) == "Padel")
        #expect(HistoryText.cardioDetails(custom, language: .english).isEmpty)
        #expect(!HistoryText.cardioLine(of: custom, now: now, calendar: utc, language: .english).contains("·"))

        let spoken = HistoryText.spoken(walk, calendar: utc, language: .english)
        #expect(spoken.hasPrefix("Cardio, Walk, Thursday"))
        #expect(hasHebrewLetters(HistoryText.spoken(walk, calendar: utc, language: .hebrew)))

        #expect(HistoryCardioSymbol.name(for: walk) == "figure.walk")
        #expect(HistoryCardioSymbol.name(for: treadmill) == "figure.walk.treadmill")
        #expect(HistoryCardioSymbol.name(for: custom) == HistoryCardioSymbol.general)
    }

    // MARK: Calendar

    @Test("A day's marker is a letter or a count next to the colour, never the colour alone")
    func markers() {
        #expect(HistoryText.initial(of: "Upper A") == "U")
        #expect(HistoryText.initial(of: "  lower b") == "L")
        #expect(HistoryText.initial(of: "רגליים") == "ר")
        #expect(HistoryText.initial(of: "#1 Push") == "1")
        #expect(HistoryText.initial(of: "!!") == "!")
        #expect(HistoryText.initial(of: "   ") == "–")

        let upper = summary(name: "Upper A", start: date(2026, 3, 8, 18))
        let lower = summary(name: "Lower B", start: date(2026, 3, 8, 20))
        let walk = CardioRecord(id: Sample.id(2), date: date(2026, 3, 8, 21), type: .walk, updatedAt: Sample.base)
        #expect(HistoryText.marker(for: HistoryDay(workouts: [upper])) == "U")
        #expect(plain(HistoryText.marker(for: HistoryDay(workouts: [upper, lower]))) == "2")
        #expect(plain(HistoryText.marker(for: HistoryDay(workouts: [upper], cardio: [walk]))) == "2")
        // Cardio alone has no letter: the cell shows the cardio symbol instead.
        #expect(HistoryText.marker(for: HistoryDay(cardio: [walk])).isEmpty)
        #expect(plain(HistoryText.marker(for: HistoryDay(cardio: [walk, walk]))) == "2")
    }

    @Test("VoiceOver reads a calendar day as one sentence: weekday, date, what was done")
    func spokenDays() {
        let sunday = day(2026, 3, 8)
        let upper = summary(name: "Upper A", start: date(2026, 3, 8, 18))
        let walk = CardioRecord(id: Sample.id(2), date: date(2026, 3, 8, 21), type: .walk, updatedAt: Sample.base)

        let done = HistoryText.spokenDay(sunday, entries: HistoryDay(workouts: [upper]), isToday: false, language: .english)
        #expect(done.hasPrefix("Sunday"))
        #expect(done.hasSuffix(", Upper A done"))
        #expect(!done.contains("Today") && !done.contains("No workouts"))

        let both = HistoryText.spokenDay(sunday, entries: HistoryDay(workouts: [upper], cardio: [walk]), isToday: false, language: .english)
        #expect(both.hasSuffix(", Upper A done, Walk"))

        let today = HistoryText.spokenDay(day(2026, 3, 15), entries: nil, isToday: true, language: .english)
        #expect(today.hasSuffix(", Today, No workouts"))
        let empty = HistoryText.spokenDay(day(2026, 3, 10), entries: HistoryDay(), isToday: false, language: .english)
        #expect(empty.hasPrefix("Tuesday") && empty.hasSuffix(", No workouts"))

        let hebrew = HistoryText.spokenDay(sunday, entries: HistoryDay(workouts: [upper]), isToday: true, language: .hebrew)
        #expect(hasHebrewLetters(hebrew) && hebrew.contains("Upper A") && !hebrew.contains("%"))
        #expect(!hebrew.contains("done") && !hebrew.contains("Today"))
    }
}
