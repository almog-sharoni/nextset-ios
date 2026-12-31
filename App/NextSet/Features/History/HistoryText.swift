import Foundation
import LiftCore

/// The wording of the History tab: volumes, month titles, the lines of a row and what VoiceOver reads
/// for a row and for a day of the calendar.
///
/// Every function takes the language, so unit tests render both languages in one process
/// (`DisplayLanguage`). Numbers with units are left-to-right fragments (`LTR.isolate`).
enum HistoryText {
    /// The separator between the parts of one line: `"Yesterday · 52 min"`.
    static let separator = " \u{00B7} "

    // MARK: Numbers

    /// A whole number with thousands separators, the same in every language: `8420.4` → `"8,420"`.
    /// A value that is not finite is `"–"`.
    static func grouped(_ value: Double) -> String {
        guard value.isFinite else { return Formatting.blank }
        let digits = Formatting.number(value.magnitude, maxDecimals: 0)
        guard digits.allSatisfy(\.isNumber) else { return digits }
        var text = ""
        for (offset, character) in digits.enumerated() {
            if offset > 0 && (digits.count - offset) % 3 == 0 {
                text.append(",")
            }
            text.append(character)
        }
        return value < 0 && text != "0" ? "-" + text : text
    }

    /// The number of a training volume in the display unit, without the unit: `"8,420"`; `"–"` when
    /// the workout has no set that counts.
    static func volumeNumber(_ kilograms: Double?, unit: WeightUnit) -> String {
        guard let kilograms, kilograms.isFinite else { return Formatting.blank }
        return grouped(Units.convert(kilograms, from: .kg, to: unit))
    }

    /// A training volume with its unit as one left-to-right fragment: `"8,420 kg"`, `"18,563 lb"`;
    /// `"–"` when the workout has no set that counts (never `"0 kg"`).
    static func volume(_ kilograms: Double?, unit: WeightUnit) -> String {
        guard let kilograms, kilograms.isFinite else { return Formatting.blank }
        return unit.measure(volumeNumber(kilograms, unit: unit))
    }

    /// What VoiceOver says for a volume: "Volume 8,420 kilograms"; empty when it is not known.
    static func spokenVolume(_ kilograms: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        guard let kilograms, kilograms.isFinite else { return "" }
        let bundle = language.bundle
        let number = volumeNumber(kilograms, unit: unit)
        let amount: String
        switch unit {
        case .kg: amount = String(localized: "\(number) kilograms", bundle: bundle)
        case .lb: amount = String(localized: "\(number) pounds", bundle: bundle)
        }
        return String(localized: "Volume \(amount)", bundle: bundle)
    }

    /// The number of done sets in words: "18 sets", "1 set", "No sets logged".
    static func sets(_ count: Int, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch count {
        case ...0: return String(localized: "No sets logged", bundle: bundle)
        case 1: return String(localized: "1 set", bundle: bundle)
        default: return String(localized: "\(count) sets", bundle: bundle)
        }
    }

    /// The number of records in words: "2 records", "1 record"; empty for none.
    static func records(_ count: Int, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch count {
        case ...0: return ""
        case 1: return String(localized: "1 record", bundle: bundle)
        default: return String(localized: "\(count) records", bundle: bundle)
        }
    }

    /// The length of a workout in minutes: at least one.
    static func minutes(_ duration: TimeInterval) -> Int {
        max(1, Int((duration / 60).rounded()))
    }

    // MARK: Dates

    /// "Sunday, March 15"; with the year when it is not this year.
    static func day(_ date: Date, now: Date, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        let day = DayKey(date, calendar: calendar)
        return day.year == DayKey(now, calendar: calendar).year
            ? dayTitle(day, language: language)
            : DateText.fullDay(date, calendar: calendar, language: language)
    }

    /// The title of a month: "March 2026", "מרץ 2026".
    static func monthTitle(_ month: HistoryMonth, language: DisplayLanguage = .app) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        // Noon of the first day in UTC: the same month in every time zone the formatter could use.
        let date = month.firstDay.startDate(in: calendar).addingTimeInterval(12 * 3600)
        return date.formatted(
            Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
                .month(.wide)
                .year()
        )
    }

    /// A day in full, without the year: "Sunday, 15 March". The header of the day that is selected in
    /// the calendar, and what VoiceOver reads for a day of the grid.
    static func dayTitle(_ day: DayKey, language: DisplayLanguage = .app) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let date = day.startDate(in: calendar).addingTimeInterval(12 * 3600)
        return date.formatted(
            Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.wide)
                .day()
                .month(.wide)
        )
    }

    // MARK: Rows

    /// What VoiceOver reads for a workout row: "Upper A, Thursday, 12 March 2026, 52 minutes, 18 sets,
    /// Volume 8,420 kilograms, 2 records".
    static func spoken(
        _ workout: HistoryWorkoutSummary,
        unit: WeightUnit,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [workout.name, DateText.fullDay(workout.startedAt, calendar: calendar, language: language)]
        let duration = DurationText.spoken(workout.duration, language: language)
        if !duration.isEmpty {
            parts.append(duration)
        }
        parts.append(sets(workout.setCount, language: language))
        let volumeText = spokenVolume(workout.volumeKg, unit: unit, language: language)
        if !volumeText.isEmpty {
            parts.append(volumeText)
        }
        let recordText = records(workout.recordCount, language: language)
        if !recordText.isEmpty {
            parts.append(recordText)
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Cardio

    /// The name of a cardio entry: "Walk", "Treadmill", or the name the user typed.
    static func cardioName(_ cardio: CardioRecord, language: DisplayLanguage = .app) -> String {
        CardioType.displayName(ofStoredType: cardio.type, in: language)
    }

    /// The figures of a cardio entry that were recorded, in order: minutes, speed, incline:
    /// "40 min · 5 km/h · Incline 6%". Empty when nothing was recorded.
    static func cardioDetails(
        _ cardio: CardioRecord,
        language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        var parts: [String] = []
        if let minutes = cardio.minutes, minutes.isFinite, minutes >= 0 {
            parts.append(DurationText.minutes(minutes, language: language))
        }
        if let speed = cardio.speedKmh, speed.isFinite, speed >= 0 {
            let unit = String(localized: "km/h", bundle: bundle, comment: "Unit of speed")
            parts.append(LTR.measure(Formatting.number(speed, maxDecimals: 1), unit: unit, in: language))
        }
        if let incline = cardio.inclinePercent, incline.isFinite {
            let number = LTR.isolate(Formatting.number(incline, maxDecimals: 1) + "%")
            parts.append(String(localized: "Incline \(number)", bundle: bundle))
        }
        return parts.joined(separator: separator)
    }

    /// What VoiceOver reads for a cardio row: "Cardio, Walk, Thursday, 12 March 2026, 40 min · 5 km/h".
    static func spoken(_ cardio: CardioRecord, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        var parts = [
            String(localized: "Cardio", bundle: language.bundle),
            cardioName(cardio, language: language),
            DateText.fullDay(cardio.date, calendar: calendar, language: language),
        ]
        let details = cardioDetails(cardio, language: language)
        if !details.isEmpty {
            parts.append(details)
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Calendar

    /// What VoiceOver reads for a day of the month grid: "Sunday, 8 March, Upper A done",
    /// "Thursday, 12 March, Lower B done, Walk", "Sunday, 15 March, Today, No workouts".
    static func spokenDay(
        _ day: DayKey,
        entries: HistoryDay?,
        isToday: Bool,
        language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        var parts = [dayTitle(day, language: language)]
        if isToday {
            parts.append(String(localized: "Today", bundle: bundle))
        }
        let workouts = entries?.workouts ?? []
        let cardio = entries?.cardio ?? []
        if workouts.isEmpty && cardio.isEmpty {
            parts.append(String(localized: "No workouts", bundle: bundle))
        }
        for workout in workouts {
            parts.append(String(localized: "\(workout.name) done", bundle: bundle))
        }
        for entry in cardio {
            parts.append(cardioName(entry, language: language))
        }
        return parts.joined(separator: ", ")
    }
}
