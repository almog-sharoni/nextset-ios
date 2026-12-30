import Foundation
import LiftCore
import LiftData

/// The texts of the Today screen that are put together from data: dates, states, the lines of an
/// exercise, a cardio entry. Everything returns a finished `String` for `Text(verbatim:)`.
///
/// Numbers with units come from the presentation layer and are left-to-right isolated there, so they
/// read the same inside a Hebrew line. An unknown value is "–", never 0.
enum TodayText {
    /// The separator between the parts of a line: " · ".
    static let separator = " \u{00B7} "

    // MARK: Day

    /// Weekday and date of today without the year: "Sunday, March 15", "יום ראשון, 15 במרץ".
    static func dateTitle(_ now: Date, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        now.formatted(
            Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.wide)
                .day()
                .month(.wide)
        )
    }

    // MARK: Week

    /// The weekday a plan day is planned for ("Sun", "Sunday"), or "Any day" when it has none.
    static func weekday(
        of planDay: PlanDayRecord,
        style: DateText.WeekdayStyle,
        language: DisplayLanguage = .app
    ) -> String {
        guard let weekday = Schedule.scheduledWeekday(of: planDay) else {
            return String(localized: "Any day", bundle: language.bundle)
        }
        return DateText.weekdayName(weekday, style: style, language: language)
    }

    /// The state of a plan day in the week, in a word: "Completed", "Open", "In progress".
    static func stateName(_ state: PlanDayState, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch state {
        case .done: return String(localized: "Completed", bundle: bundle)
        case .open: return String(localized: "Open", bundle: bundle)
        case .inProgress: return String(localized: "In progress", bundle: bundle)
        }
    }

    /// The SF Symbol of a state. The state is never shown by colour alone: the symbol and
    /// ``stateName(_:language:)`` always come together.
    static func stateSymbol(_ state: PlanDayState) -> String {
        switch state {
        case .done: return Theme.Symbol.done
        case .open: return Theme.Symbol.open
        case .inProgress: return Theme.Symbol.inProgress
        }
    }

    /// What VoiceOver says for a plan day of the week: "Upper A, Sunday, Today, Open".
    static func spokenDay(_ status: PlanDayStatus, language: DisplayLanguage = .app) -> String {
        var parts = [status.planDay.name, weekday(of: status.planDay, style: .full, language: language)]
        if status.isScheduledToday {
            parts.append(String(localized: "Today", bundle: language.bundle))
        }
        parts.append(stateName(status.state, language: language))
        return parts.joined(separator: ", ")
    }

    /// When the next workout is planned: "Tomorrow", otherwise the weekday ("Wednesday"). `nil` for an
    /// "any day" workout, which has no day.
    static func when(_ next: UpcomingWorkout, language: DisplayLanguage = .app) -> String? {
        guard let day = next.day else { return nil }
        if next.daysFromToday == 1 {
            return String(localized: "Tomorrow", bundle: language.bundle)
        }
        return DateText.weekdayName(day.weekday, style: .full, language: language)
    }

    // MARK: Open workout

    /// How far the open workout is: "5 of 18 sets done".
    static func progress(of workout: WorkoutRecord, language: DisplayLanguage = .app) -> String {
        let done = workout.doneSetCount
        let all = TodayContent.setCount(of: workout)
        return String(localized: "\(done) of \(all) sets done", bundle: language.bundle, locale: language.locale)
    }

    /// When the open workout was started: "Started at 18:05"; the day comes first when that was not
    /// today: "Yesterday · Started at 18:05".
    static func started(
        _ workout: WorkoutRecord,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        let time = LTR.isolate(DateText.time(workout.startedAt, calendar: calendar, language: language))
        let started = String(localized: "Started at \(time)", bundle: language.bundle)
        if DayKey(workout.startedAt, calendar: calendar) == DayKey(now, calendar: calendar) {
            return started
        }
        let day = DateText.relativeDay(workout.startedAt, now: now, calendar: calendar, language: language)
        return day + separator + started
    }

    // MARK: Exercise rows

    /// The line with the last result of a plan item: "Last time: 40 kg × 12, 12, 11 · RIR 2 · 8 Mar".
    ///
    /// `nil` when there is no last result and the suggestion already says so ("No history yet · start
    /// light"); "Last time: –" when there is no last result and nothing else explains it.
    static func lastLine(
        for item: PlanItemPreview,
        unit: WeightUnit,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String? {
        guard let last = item.lastResult else {
            if let suggestion = item.suggestion, case .noHistory = suggestion.reason {
                return nil
            }
            let blank = LastResultPresenter.blank
            return String(localized: "Last time: \(blank)", bundle: language.bundle)
        }
        let result = LastResultPresenter.text(for: last, unit: unit)
        let line = String(localized: "Last time: \(result)", bundle: language.bundle)
        let caption = LastResultPresenter.caption(for: last, now: now, calendar: calendar, language: language)
        return line + separator + caption
    }

    /// What VoiceOver says after the name of an exercise: the last result and the suggestion with its
    /// reason, in sentences.
    static func spoken(
        for item: PlanItemPreview,
        unit: WeightUnit,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        var sentences: [String] = []
        if let last = item.lastResult {
            let result = LastResultPresenter.spoken(for: last, unit: unit, language: language)
            let caption = LastResultPresenter.caption(for: last, now: now, calendar: calendar, language: language)
            sentences.append(result + ", " + caption)
        }
        if let suggestion = item.suggestion {
            sentences.append(SuggestionPresenter.spoken(for: suggestion, unit: unit, language: language))
        }
        return sentences.joined(separator: ". ")
    }

    /// The direction of the suggestion of a plan item as a stable word for accessibility identifiers:
    /// `increase`, `hold`, `decrease`, `firstTime`, or `none` when the item has no suggestion.
    static func directionName(of item: PlanItemPreview) -> String {
        item.suggestion.map { SuggestionDirection($0).rawValue } ?? "none"
    }

    // MARK: Cardio

    /// A speed in km/h: "5 km/h", "5.5 km/h". Left-to-right isolated.
    static func speedText(_ kmh: Double) -> String {
        LTR.isolate("\(number(kmh)) km/h")
    }

    /// An incline in percent: "6%". Left-to-right isolated.
    static func inclineText(_ percent: Double) -> String {
        LTR.isolate("\(number(percent))%")
    }

    /// The values of a cardio entry in one line: "40 min · 5 km/h · 6%". Only what was recorded is
    /// listed; "–" when nothing was.
    static func cardioValues(of entry: CardioRecord, language: DisplayLanguage = .app) -> String {
        var parts: [String] = []
        if let minutes = entry.minutes {
            parts.append(DurationText.minutes(minutes, language: language))
        }
        if let speed = entry.speedKmh {
            parts.append(speedText(speed))
        }
        if let incline = entry.inclinePercent {
            parts.append(inclineText(incline))
        }
        return parts.isEmpty ? Formatting.blank : parts.joined(separator: separator)
    }

    /// A number with at most one decimal, Western digits: "5", "5.5".
    static func number(_ value: Double) -> String {
        Formatting.number(value, maxDecimals: 1)
    }

    // MARK: Errors

    /// The sentence shown when an action of the Today screen failed. The technical reason follows a
    /// plain sentence, left to right.
    static func message(for error: any Error, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        if case .openWorkoutExists? = error as? StoreError {
            return String(localized: "Finish the open workout before you start another one.", bundle: bundle)
        }
        let unchanged = String(localized: "Your data was not changed.", bundle: bundle)
        return unchanged + "\n" + LTR.isolate(String(describing: error))
    }
}
