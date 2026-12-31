import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The presentation layer (`App/NextSet/Presentation`): LiftCore values as English and Hebrew text.
@MainActor
@Suite("Presentation")
struct PresentationTests {
    private static let languages: [DisplayLanguage] = [.english, .hebrew]

    /// The text without the invisible left-to-right isolates.
    private func plain(_ text: String) -> String {
        String(text.filter { !"\u{2066}\u{2067}\u{2069}".contains($0) }.map { $0 == "\u{00A0}" ? " " : $0 })
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    /// A finished text: not empty, and no format placeholder left in it.
    private func isRendered(_ text: String) -> Bool {
        !plain(text).trimmingCharacters(in: .whitespaces).isEmpty && !text.contains("%")
    }

    private func expectBothLanguages(_ make: (DisplayLanguage) -> String, _ what: String) {
        let english = make(.english)
        let hebrew = make(.hebrew)
        #expect(isRendered(english), "English of \(what): \(english)")
        #expect(isRendered(hebrew), "Hebrew of \(what): \(hebrew)")
        #expect(!hasHebrewLetters(english), "English of \(what) must not be Hebrew: \(english)")
        #expect(hasHebrewLetters(hebrew), "Hebrew of \(what) is missing: \(hebrew)")
    }


    // MARK: Notice

    @Test("Rule 7: an increase beyond the recommended number has a notice")
    func increaseNotice() throws {
        let third = Suggestion(kind: .increase, weightKg: 42.5, reason: .unspecified, exceedsRecommendedIncreases: true)
        let notice = try #require(TodayText.increaseNotice(for: third, language: .english))
        #expect(notice == "More than 2 increases in this workout")
        expectBothLanguages({ TodayText.increaseNotice(for: third, language: $0) ?? "" }, "notice")
        #expect(TodayText.increaseNotice(for: Suggestion(kind: .increase, weightKg: 42.5, reason: .unspecified)) == nil)
    }



    // MARK: Reps, weights

    @Test("Reps with their word")
    func repsText() {
        #expect(RepsText.value(nil) == "–")
        #expect(RepsText.value(12) == "12")
        #expect(RepsText.count(1, language: .english) == "1 rep")
        #expect(RepsText.count(12, language: .english) == "12 reps")
        expectBothLanguages({ RepsText.count(1, language: $0) }, "1 rep")
        expectBothLanguages({ RepsText.count(5, language: $0) }, "5 reps")
        expectBothLanguages({ RepsText.spoken(nil, language: $0) }, "blank reps")
    }

    @Test("Weights follow the unit and stay blank when unknown")
    func weightDisplay() {
        #expect(plain(WeightDisplay.text(42.5, unit: .kg)) == "42.5 kg")
        #expect(plain(WeightDisplay.text(42.5, unit: .lb)) == "93.5 lb")
        #expect(WeightDisplay.text(nil, unit: .kg) == "–")
        // In Hebrew the unit stands left of the number, and the number itself still reads from left to right.
        let hebrew = WeightUnit.kg.measure("42.5", in: .hebrew)
        #expect(plain(hebrew) == "42.5 ק״ג")
        #expect(hebrew.hasPrefix(LTR.rightToLeftStart) && hebrew.contains(LTR.isolate("42.5")))
        #expect(WeightDisplay.spoken(42.5, unit: .kg, language: .english) == "42.5 kilograms")
        #expect(WeightDisplay.spoken(42.5, unit: .lb, language: .english) == "93.5 pounds")
        #expect(WeightDisplay.spoken(42.5, unit: .kg, language: .app) == WeightFormat.spoken(kilograms: 42.5, in: .kg))
        expectBothLanguages({ WeightDisplay.spoken(42.5, unit: .kg, language: $0) }, "spoken kg")
        expectBothLanguages({ WeightDisplay.spoken(42.5, unit: .lb, language: $0) }, "spoken lb")
        expectBothLanguages({ WeightDisplay.spoken(nil, unit: .kg, language: $0) }, "spoken blank weight")
    }

    // MARK: Names

    @Test("Every enum case has a name in both languages")
    func names() {
        for value in MuscleGroup.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "muscle group \(value)")
        }
        for value in Equipment.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "equipment \(value)")
        }
        for value in LoadType.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "load type \(value)")
        }
        for value in SetType.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "set type \(value)")
        }
        for value in CardioType.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "cardio \(value)")
        }
        for value in MeasurementKind.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "measurement \(value)")
        }
        for value in PersonalRecordKind.allCases {
            expectBothLanguages({ value.displayName(in: $0) }, "record \(value)")
            expectBothLanguages({ value.displayName(loadType: .assistance, in: $0) }, "assistance record \(value)")
        }
        #expect(MuscleGroup.back.displayName(in: .hebrew) == "גב")
        // The key differs from the navigation button "Back"; the catalog gives the English text (D-279).
        #expect(MuscleGroup.back.displayName(in: .english) == "Back")
        #expect(MuscleGroup.sideDelts.displayName(in: .english) == "Side delts")
        #expect(PersonalRecordKind.heaviestWeight.displayName(loadType: .assistance, in: .english) == "Least assistance")
    }

    @Test("Load types have a short caption, except a total weight")
    func loadTypeCaptions() {
        #expect(LoadType.total.shortCaption(in: .english) == nil)
        #expect(LoadType.total.shortCaption(in: .hebrew) == nil)
        #expect(LoadType.perHand.shortCaption(in: .english) == "per hand")
        #expect(LoadType.perLeg.shortCaption(in: .english) == "per leg")
        #expect(LoadType.platesOnly.shortCaption(in: .english) == "plates only")
        #expect(LoadType.assistance.shortCaption(in: .english) == "assistance")
        for value in LoadType.allCases where value != .total {
            expectBothLanguages({ value.shortCaption(in: $0) ?? "" }, "caption of \(value)")
        }
    }

    @Test("A cardio type the user typed is shown as typed")
    func storedCardioType() {
        #expect(CardioType.displayName(ofStoredType: "walk", in: .english) == "Walk")
        #expect(CardioType.displayName(ofStoredType: "walk", in: .hebrew) == CardioType.walk.displayName(in: .hebrew))
        #expect(CardioType.displayName(ofStoredType: " Zumba ", in: .hebrew) == "Zumba")
        #expect(CardioType.displayName(ofStoredType: "", in: .english) == "Other")
    }


    // MARK: Dates and durations

    @Test("Weekday names come from the system calendar")
    func weekdays() {
        #expect(DateText.weekdayName(1, language: .english) == "Sunday")
        #expect(DateText.weekdayName(7, language: .english) == "Saturday")
        #expect(DateText.weekdayName(2, style: .short, language: .english) == "Mon")
        #expect(DateText.weekdayName(1, language: .hebrew) == "יום ראשון")
        #expect(DateText.weekdayName(0, language: .english).isEmpty)
        #expect(DateText.weekdayName(8, language: .hebrew).isEmpty)
        for weekday in 1...7 {
            for style in [DateText.WeekdayStyle.full, .short, .veryShort] {
                expectBothLanguages({ DateText.weekdayName(weekday, style: style, language: $0) }, "weekday \(weekday)")
            }
        }
        #expect(DateText.orderedWeekdays(firstWeekday: 1) == [1, 2, 3, 4, 5, 6, 7])
        #expect(DateText.orderedWeekdays(firstWeekday: 2) == [2, 3, 4, 5, 6, 7, 1])
        #expect(DateText.orderedWeekdays(firstWeekday: 9) == [1, 2, 3, 4, 5, 6, 7])
    }

    @Test("Relative days: today, yesterday, tomorrow, then the date")
    func relativeDays() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let now = Date(timeIntervalSince1970: 1_700_086_400) // 15 November 2023, 22:13 UTC
        func text(_ days: Double, _ language: DisplayLanguage) -> String {
            DateText.relativeDay(now.addingTimeInterval(days * 86_400), now: now, calendar: utc, language: language)
        }
        #expect(text(0, .english) == "Today")
        #expect(text(-1, .english) == "Yesterday")
        #expect(text(1, .english) == "Tomorrow")
        for days in [0.0, -1, 1] {
            expectBothLanguages({ text(days, $0) }, "relative day \(days)")
        }
        let earlier = text(-3, .english)
        #expect(earlier.contains("12") && earlier.contains("Nov") && !earlier.contains("2023"))
        let lastYear = text(-400, .english)
        #expect(lastYear.contains("2022"))
        #expect(hasHebrewLetters(text(-3, .hebrew)))
        // Late in the evening the day before is still "yesterday", not "today".
        let lateYesterday = now.addingTimeInterval(-23 * 3600)
        #expect(DateText.relativeDay(lateYesterday, now: now, calendar: utc, language: .english) == "Yesterday")
        #expect(DateText.fullDay(now, calendar: utc, language: .english).contains("Wednesday"))
        #expect(!DateText.time(now, calendar: utc, language: .english).isEmpty)
    }

    @Test("Durations: a clock, short words, full words")
    func durations() {
        #expect(plain(DurationText.clock(90)) == "1:30")
        #expect(DurationText.short(nil, language: .english) == "–")
        #expect(DurationText.short(-5, language: .english) == "–")
        #expect(DurationText.spoken(nil, language: .hebrew).isEmpty)
        #expect(DurationText.minutes(nil, language: .hebrew) == "–")
        let hourAndMinutes = DurationText.short(3950, language: .english)
        #expect(hourAndMinutes.contains("1") && hourAndMinutes.contains("5") && !hourAndMinutes.contains("50"))
        #expect(DurationText.short(2700, language: .english).contains("45"))
        #expect(DurationText.short(40, language: .english).contains("40"))
        #expect(DurationText.minutes(45, language: .english).contains("45"))
        expectBothLanguages({ DurationText.short(3950, language: $0) }, "short duration")
        expectBothLanguages({ DurationText.spoken(3950, language: $0) }, "spoken duration")
        expectBothLanguages({ DurationText.minutes(45, language: $0) }, "minutes")
    }

    // MARK: Languages

    @Test("The test languages read their own String Catalog")
    func languages() {
        #expect(DisplayLanguage.hebrew.isRightToLeft)
        #expect(!DisplayLanguage.english.isRightToLeft)
        #expect(DisplayLanguage.app.bundle == Bundle.main)
        #expect(DisplayLanguage.hebrew.bundle != Bundle.main, "The app bundle has a he.lproj folder")
        #expect(MuscleGroup.chest.displayName(in: .english) == "Chest")
        #expect(MuscleGroup.chest.displayName(in: .hebrew) == "חזה")
    }
}
