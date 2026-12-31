import Foundation
import LiftCore
import LiftData

/// The texts of the Today screen that are put together from data: dates, states, the lines of an
/// exercise, a cardio entry. Everything returns a finished `String` for `Text(verbatim:)`.
///
/// Numbers with units come from the presentation layer and are left-to-right isolated there, so they
/// read the same inside a Hebrew line. An unknown value is "–", never 0.
enum TodayText {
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

    // MARK: Sentences

    /// "7 exercises, about 50 minutes"; without minutes only the exercises.
    static func daySentence(exercises: Int, minutes: Int?, language: DisplayLanguage = .app) -> String {
        joined(exerciseCount(exercises, language: language), minutes: minutes, language: language)
    }

    /// "17 sets, about 50 minutes".
    static func setSentence(sets: Int, minutes: Int?, language: DisplayLanguage = .app) -> String {
        joined(setCount(sets, language: language), minutes: minutes, language: language)
    }

    private static func joined(_ first: String, minutes: Int?, language: DisplayLanguage) -> String {
        guard let minutes else { return first }
        let time = minuteCount(minutes, language: language)
        return String(localized: "\(first), about \(time)", bundle: language.bundle)
    }

    static func exerciseCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        count == 1
            ? String(localized: "1 exercise", bundle: language.bundle)
            : String(localized: "\(count) exercises", bundle: language.bundle, locale: language.locale)
    }

    static func setCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        count == 1
            ? String(localized: "1 set", bundle: language.bundle)
            : String(localized: "\(count) sets", bundle: language.bundle, locale: language.locale)
    }

    static func minuteCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        count == 1
            ? String(localized: "1 minute", bundle: language.bundle)
            : String(localized: "\(count) minutes", bundle: language.bundle, locale: language.locale)
    }

    /// Whole minutes since a workout was started.
    static func minutesIn(since start: Date?, now: Date = Date()) -> Int? {
        guard let start else { return nil }
        let minutes = Int(now.timeIntervalSince(start) / 60)
        // A workout left open for days says nothing about time.
        return (0..<600).contains(minutes) ? minutes : nil
    }

    /// "5 of 17 sets, 14 minutes in".
    static func openSentence(done: Int, all: Int, minutes: Int?, language: DisplayLanguage = .app) -> String {
        let sets = String(localized: "\(done) of \(all) sets", bundle: language.bundle, locale: language.locale)
        guard let minutes else { return sets }
        let time = minutes == 1
            ? String(localized: "1 minute in", bundle: language.bundle)
            : String(localized: "\(minutes) minutes in", bundle: language.bundle, locale: language.locale)
        return String(localized: "\(sets), \(time)", bundle: language.bundle)
    }

    /// "Upper A, 17 sets in 48 minutes"; the time only when it is known.
    static func doneSentence(of workout: WorkoutRecord, language: DisplayLanguage = .app) -> String {
        let name = workout.name.isEmpty ? String(localized: "Workout", bundle: language.bundle) : LTR.isolate(workout.name)
        let sets = setCount(workout.doneSetCount, language: language)
        guard let duration = workout.duration, duration >= 60 else {
            return String(localized: "\(name), \(sets)", bundle: language.bundle)
        }
        let time = minuteCount(Int((duration / 60).rounded()), language: language)
        return String(localized: "\(name), \(sets) in \(time)", bundle: language.bundle)
    }

    /// "Two workouts done, two to go."
    static func weekSentence(done: Int, all: Int, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        let first: String
        switch done {
        case 0: first = String(localized: "No workout done yet", bundle: bundle)
        case 1: first = String(localized: "One workout done", bundle: bundle)
        case 2: first = String(localized: "Two workouts done", bundle: bundle)
        case 3: first = String(localized: "Three workouts done", bundle: bundle)
        default: first = String(localized: "\(done) workouts done", bundle: bundle, locale: language.locale)
        }
        let second: String
        let left = max(all - done, 0)
        switch left {
        case 1: second = String(localized: "one to go", bundle: bundle)
        case 2: second = String(localized: "two to go", bundle: bundle)
        case 3: second = String(localized: "three to go", bundle: bundle)
        case 4: second = String(localized: "four to go", bundle: bundle)
        default: second = String(localized: "\(left) to go", bundle: bundle, locale: language.locale)
        }
        // The pattern has no letter of its own: without the mark the Hebrew sentence would run from the left.
        return (language.isRightToLeft ? "\u{200F}" : "") + String(localized: "\(first), \(second).", bundle: bundle)
    }

    /// "Four workouts. Well earned rest."
    static func weekDoneSentence(count: Int, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch count {
        case 1: return String(localized: "One workout. Well earned rest.", bundle: bundle)
        case 2: return String(localized: "Two workouts. Well earned rest.", bundle: bundle)
        case 3: return String(localized: "Three workouts. Well earned rest.", bundle: bundle)
        case 4: return String(localized: "Four workouts. Well earned rest.", bundle: bundle)
        default: return String(localized: "\(count) workouts. Well earned rest.", bundle: bundle, locale: language.locale)
        }
    }

    /// "Upper B tomorrow", "Upper A on Sunday"; the name alone for a workout for any day.
    static func nextTitle(_ next: UpcomingWorkout, language: DisplayLanguage = .app) -> String {
        let name = LTR.isolate(next.planDay.name)
        guard let day = next.day else { return name }
        if next.daysFromToday == 1 {
            return String(localized: "\(name) tomorrow", bundle: language.bundle)
        }
        let weekday = DateText.weekdayName(day.weekday, style: .full, language: language)
        return String(localized: "\(name) on \(weekday)", bundle: language.bundle)
    }

    // MARK: News

    /// Why a weight goes up, in a sentence.
    static func increaseReason(_ suggestion: Suggestion, language: DisplayLanguage = .app) -> String? {
        guard case let .allSetsAtTop(_, topReps, _) = suggestion.reason else { return nil }
        return String(
            localized: "\(topReps) in every set last time, with reps to spare.",
            bundle: language.bundle, locale: language.locale
        )
    }

    /// "More than 2 increases in this workout"; `nil` when the suggestion is within the recommendation (rule 7).
    static func increaseNotice(for suggestion: Suggestion, language: DisplayLanguage = .app) -> String? {
        guard suggestion.exceedsRecommendedIncreases else { return nil }
        let limit = ProgressionEngine.recommendedMaxIncreases
        return String(localized: "More than \(limit) increases in this workout", bundle: language.bundle, locale: language.locale)
    }

    // MARK: Week

    /// One plate of the week: its name, the word below it and what VoiceOver reads.
    static func weekItem(_ status: PlanDayStatus, index: Int, today: DayKey, language: DisplayLanguage = .app) -> WeekRow.Day {
        let bundle = language.bundle
        let weekday = Schedule.scheduledWeekday(of: status.planDay)
        let day = weekday.map { DateText.weekdayName($0, style: .full, language: language) }
            ?? String(localized: "Any day", bundle: bundle)
        let note: String
        let state: WeekPlate.State
        var spoken = [status.planDay.name, day]
        switch status.state {
        case .done:
            state = .done
            note = String(localized: "Workout or set is done", bundle: bundle)
            spoken.append(note)
        case .inProgress:
            state = .today
            note = String(localized: "Open", bundle: bundle)
            spoken.append(note)
        case .open:
            if status.isScheduledToday {
                state = .today
                note = String(localized: "Today", bundle: bundle)
                spoken.append(note)
            } else {
                state = .waiting
                if let scheduled = status.scheduledDay, scheduled < today {
                    note = String(localized: "Not done yet", bundle: bundle)
                } else {
                    note = weekday.map { DateText.weekdayName($0, style: .short, language: language) } ?? day
                }
            }
            spoken.append(String(localized: "not done", bundle: bundle))
        }
        return WeekRow.Day(
            id: status.id,
            colors: WorkoutColors(hex: status.planDay.colorHex),
            name: status.planDay.name,
            note: note,
            state: state,
            spoken: spoken.joined(separator: ", "),
            identifier: "today.week.\(index).\(status.state.rawValue)"
        )
    }

    // MARK: The list of a workout

    /// One line, "45 kg × 11, as last time", when today is what was done last; else today above last time.
    /// Without history only today's set.
    static func listLines(
        weightKg: Double?, reps: Int?, lastWeightKg: Double?, lastReps: Int?, hasLast: Bool, perHand: Bool,
        isBodyweight: Bool = false, isHelp: Bool = false, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> [String] {
        let bundle = language.bundle
        func set(_ weight: Double?, _ reps: Int?) -> String {
            let summary = WorkoutWords.result(
                weightKg: weight, reps: reps, isBodyweight: isBodyweight, isHelp: isHelp, unit: unit, language: language
            )
            return perHand ? String(localized: "\(summary) each hand", bundle: bundle) : summary
        }
        let today = set(weightKg, reps)
        guard hasLast else {
            return [today, String(localized: "Not done yet", bundle: bundle)]
        }
        if weightKg == lastWeightKg, reps == lastReps {
            return [String(localized: "\(today), as last time", bundle: bundle)]
        }
        let last = set(lastWeightKg, lastReps)
        return [
            String(localized: "Today \(today)", bundle: bundle),
            String(localized: "Last time \(last)", bundle: bundle),
        ]
    }

    /// The direction of the suggestion of a plan item as a stable word for accessibility identifiers:
    /// `increase`, `hold`, `decrease`, `firstTime`, or `none` when the item has no suggestion.
    static func directionName(of item: PlanItemPreview) -> String {
        guard let suggestion = item.suggestion else { return "none" }
        switch suggestion.kind {
        case .increase: return "increase"
        case .firstTime: return "firstTime"
        case .hold: return suggestion.reason == .deloadWeek ? "decrease" : "hold"
        }
    }

    // MARK: Walks and runs

    /// "Walk, 30 minutes"; without minutes only the kind.
    static func cardioRow(_ entry: CardioRecord, language: DisplayLanguage = .app) -> String {
        let kind = CardioType.displayName(ofStoredType: entry.type, in: language)
        guard let minutes = entry.minutes else { return kind }
        return String(localized: "\(kind), \(minuteCount(Int(minutes.rounded()), language: language))", bundle: language.bundle)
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
