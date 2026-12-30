import Foundation
import LiftCore

/// Dates and weekdays as text. Names come from the system calendar data of the language, never from the
/// String Catalog, except "Today", "Yesterday" and "Tomorrow".
enum DateText {
    /// How long a weekday name is.
    enum WeekdayStyle: Sendable {
        /// "Sunday", "יום ראשון".
        case full
        /// "Sun", "יום א׳".
        case short
        /// "S", "א׳": one column of a week strip. Never the only carrier: add the full name for VoiceOver.
        case veryShort
    }

    /// The stand-alone name of a weekday.
    /// - Parameters:
    ///   - weekday: 1 (Sunday) … 7 (Saturday), as in `Calendar` and `SharedSettings.firstWeekday`.
    ///   - style: The length of the name.
    /// - Returns: The name; empty for a number outside 1…7.
    static func weekdayName(_ weekday: Int, style: WeekdayStyle = .full, language: DisplayLanguage = .app) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = language.locale
        let names: [String]
        switch style {
        case .full: names = calendar.standaloneWeekdaySymbols
        case .short: names = calendar.shortStandaloneWeekdaySymbols
        case .veryShort: names = calendar.veryShortStandaloneWeekdaySymbols
        }
        guard (1...names.count).contains(weekday) else { return "" }
        return names[weekday - 1]
    }

    /// The weekday numbers of one week in display order, starting at `firstWeekday`:
    /// `orderedWeekdays(firstWeekday: 2)` is `[2, 3, 4, 5, 6, 7, 1]`.
    static func orderedWeekdays(firstWeekday: Int) -> [Int] {
        let first = (1...7).contains(firstWeekday) ? firstWeekday : 1
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }

    /// A day relative to now: "Today", "Yesterday", "Tomorrow", otherwise the date ("14 Nov", with the
    /// year when it is not this year: "14 Nov 2023").
    /// - Parameters:
    ///   - date: The moment to describe.
    ///   - now: The current time: `services.now()`.
    ///   - calendar: Decides where a day starts; the user's calendar by default.
    ///   - includesWeekday: Adds the short weekday to a date: "Tue, 14 Nov".
    static func relativeDay(
        _ date: Date,
        now: Date,
        calendar: Calendar = .current,
        includesWeekday: Bool = false,
        language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        let days = DayKey(now, calendar: calendar).days(to: DayKey(date, calendar: calendar))
        switch days {
        case 0: return String(localized: "Today", bundle: bundle)
        case -1: return String(localized: "Yesterday", bundle: bundle)
        case 1: return String(localized: "Tomorrow", bundle: bundle)
        default: return day(date, relativeTo: now, calendar: calendar, includesWeekday: includesWeekday, language: language)
        }
    }

    /// A date without the time: "14 Nov", or "14 Nov 2023" when the year differs from the year of `now`.
    /// - Parameter includesWeekday: Adds the short weekday: "Tue, 14 Nov".
    static func day(
        _ date: Date,
        relativeTo now: Date,
        calendar: Calendar = .current,
        includesWeekday: Bool = false,
        language: DisplayLanguage = .app
    ) -> String {
        var style = Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
            .day()
            .month(.abbreviated)
        if includesWeekday {
            style = style.weekday(.abbreviated)
        }
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) {
            style = style.year()
        }
        return date.formatted(style)
    }

    /// A date in full, for VoiceOver and detail screens: "Tuesday, 14 November 2023".
    static func fullDay(_ date: Date, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        date.formatted(
            Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.wide)
                .day()
                .month(.wide)
                .year()
        )
    }

    /// The time of day: "18:05" or "6:05 PM", as the language's region writes it.
    static func time(_ date: Date, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        date.formatted(
            Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
                .hour()
                .minute()
        )
    }
}
