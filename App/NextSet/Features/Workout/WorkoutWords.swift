import Foundation
import LiftCore

/// Every sentence of the workout screen that is put together from data (docs/DESIGN.md 5.4 to 5.7).
/// Pass a language in tests; the app uses its own.
enum WorkoutWords {
    // MARK: Numbers

    /// "45 kg": number and unit as one piece.
    static func weight(_ kilograms: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        LTR.measure(amount(kilograms, unit: unit, language: language), in: language)
    }

    /// "45 kg × 11", or "12 reps" for an exercise with the own body and nothing added.
    static func result(
        weightKg: Double?, reps: Int?, isBodyweight: Bool = false, isHelp: Bool = false, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String {
        if isBodyweight, (weightKg ?? 0) == 0 {
            return reps.map { RepsText.count($0, language: language) } ?? Formatting.blank
        }
        let load = isHelp && weightKg != nil
            ? String(localized: "\(amount(weightKg, unit: unit, language: language)) of help", bundle: language.bundle, comment: "A weight of a machine that helps: 25 kg of help")
            : amount(weightKg, unit: unit, language: language)
        // One piece: it never breaks between the number and its unit.
        return LTR.measure("\(load) \(Formatting.timesSign) \(RepsText.value(reps))".replacing(" ", with: "\u{00A0}"), in: language)
    }

    static func result(of set: SetRecord, exercise: ExerciseRecord?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        result(
            weightKg: set.weightKg, reps: set.reps, isBodyweight: exercise?.equipment == .bodyweight,
            isHelp: exercise?.loadType == .assistance, unit: unit, language: language
        )
    }

    private static func amount(_ kilograms: Double?, unit: WeightUnit, language: DisplayLanguage) -> String {
        guard kilograms != nil else { return Formatting.blank }
        return "\(Formatting.weight(kilograms: kilograms, in: unit)) \(unit.shortName(in: language))"
    }

    /// Under the big weight: "kg", "kg in each hand".
    static func unitLine(_ unit: WeightUnit, load: LoadType, language: DisplayLanguage = .app) -> String {
        let name = unit.shortName(in: language), bundle = language.bundle
        switch load {
        case .total: return name
        case .perHand: return String(localized: "\(name) in each hand", bundle: bundle, comment: "Under the weight: kg in each hand")
        case .perLeg: return String(localized: "\(name) on each leg", bundle: bundle, comment: "Under the weight: kg on each leg")
        case .platesOnly: return String(localized: "\(name), only the plates", bundle: bundle, comment: "Under the weight: kg, only the plates")
        case .assistance: return String(localized: "\(name) of help", bundle: bundle, comment: "Under the weight of a machine that helps: kg of help")
        }
    }

    /// "45 kilograms in each hand".
    static func spokenWeight(_ kilograms: Double?, exercise: ExerciseRecord?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        if exercise?.equipment == .bodyweight, (kilograms ?? 0) == 0 { return noWeight(language: language) }
        let weight = WeightDisplay.spoken(kilograms, unit: unit, language: language)
        guard kilograms != nil else { return weight }
        switch exercise?.loadType {
        case .perHand: return String(localized: "\(weight) in each hand", bundle: bundle, comment: "Under the weight: kg in each hand")
        case .perLeg: return String(localized: "\(weight) on each leg", bundle: bundle, comment: "Under the weight: kg on each leg")
        case .assistance: return String(localized: "\(weight) of help", bundle: bundle, comment: "Under the weight of a machine that helps: kg of help")
        default: return weight
        }
    }

    static func noWeight(language: DisplayLanguage = .app) -> String {
        String(localized: "No weight", bundle: language.bundle, comment: "Instead of a number: an exercise with the own body, nothing added")
    }

    /// An exercise that is no longer in the library.
    static var missingExercise: String { String(localized: "Exercise", bundle: .appLanguage, comment: "Stands for the name of an exercise that is no longer there") }

    static func setCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        count == 1
            ? String(localized: "1 set", bundle: language.bundle)
            : String(localized: "\(count) sets", bundle: language.bundle, locale: language.locale)
    }

    static func minuteCount(_ count: Int, language: DisplayLanguage = .app) -> String {
        count == 1
            ? String(localized: "1 minute", bundle: language.bundle, comment: "A length of time")
            : String(localized: "\(count) minutes", bundle: language.bundle, locale: language.locale, comment: "A length of time")
    }

    static func minutes(of duration: TimeInterval) -> Int { max(1, Int((duration / 60).rounded())) }

    // MARK: Answers (5.4)

    /// "2 more possible"; `nil` for a set without an answer.
    static func answer(_ rir: Double?, language: DisplayLanguage = .app) -> String? {
        guard let rir = RIR.normalized(rir) else { return nil }
        let bundle = language.bundle, low = Int(rir.rounded(.down))
        if rir != rir.rounded(.down), low < 4 {
            return String(localized: "\(low) or \(low + 1) more possible", bundle: bundle, locale: language.locale, comment: "Answer: how many more repetitions were possible")
        }
        switch low {
        case 0: return String(localized: "no more possible", bundle: bundle, comment: "Answer: how many more repetitions were possible")
        case 1: return String(localized: "1 more possible", bundle: bundle, comment: "Answer: how many more repetitions were possible")
        case 2, 3: return String(localized: "\(low) more possible", bundle: bundle, locale: language.locale, comment: "Answer: how many more repetitions were possible")
        default: return String(localized: "4+ more possible", bundle: bundle, comment: "Answer: how many more repetitions were possible")
        }
    }

    // MARK: Sets

    /// "Set 2", "Warm-up".
    static func setName(number: Int?, language: DisplayLanguage = .app) -> String {
        guard let number else { return String(localized: "Warm-up", bundle: language.bundle) }
        return String(localized: "Set \(number)", bundle: language.bundle, locale: language.locale)
    }

    /// "Set 1: 45 kg × 11, 2 more possible", on another exercise with its name in front.
    static func setLine(
        _ location: WorkoutLogic.SetLocation, exercise: ExerciseRecord?, showsName: Bool, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        let result = Self.result(of: location.set, exercise: exercise, unit: unit, language: language)
        var line: String
        if showsName, let exercise {
            let name = LTR.isolate(exercise.name)
            if let number = location.number {
                line = String(localized: "\(name), set \(number): \(result)", bundle: bundle, locale: language.locale, comment: "Line above the sets: exercise, number of the set, weight and repetitions")
            } else {
                line = String(localized: "\(name), warm-up: \(result)", bundle: bundle, comment: "Line above the sets: exercise, weight and repetitions of a warm-up")
            }
        } else if let number = location.number {
            line = String(localized: "Set \(number): \(result)", bundle: bundle, locale: language.locale, comment: "A set with weight and repetitions")
        } else {
            line = String(localized: "Warm-up: \(result)", bundle: bundle, comment: "A warm-up with weight and repetitions")
        }
        if let answer = Self.answer(location.set.rir, language: language) {
            line = String(localized: "\(line), \(answer)", bundle: bundle, comment: "Joins two parts of a line")
        }
        return line
    }

    static func deleted(number: Int?, language: DisplayLanguage = .app) -> String {
        guard let number else { return String(localized: "Warm-up deleted", bundle: language.bundle, comment: "Line above the sets") }
        return String(localized: "Set \(number) deleted", bundle: language.bundle, locale: language.locale, comment: "Line above the sets")
    }

    static func reopened(number: Int?, language: DisplayLanguage = .app) -> String {
        guard let number else { return String(localized: "The warm-up is open again", bundle: language.bundle, comment: "Line above the sets") }
        return String(localized: "Set \(number) is open again", bundle: language.bundle, locale: language.locale, comment: "Line above the sets")
    }

    /// "last time 40 kg × 12".
    static func lastTime(_ result: String, language: DisplayLanguage = .app) -> String {
        String(localized: "last time \(result)", bundle: language.bundle, comment: "Line above the sets: the same set last time")
    }

    /// "Sets 2 and 3 change to 50 kg too."
    static func followers(_ numbers: [Int], weightKg: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String? {
        guard let first = numbers.first else { return nil }
        let weight = Self.weight(weightKg, unit: unit, language: language)
        if numbers.count == 1 {
            return String(localized: "Set \(first) changes to \(weight) too.", bundle: language.bundle, locale: language.locale, comment: "Change a set: another set takes the new weight")
        }
        return String(localized: "Sets \(numberList(numbers, language: language)) change to \(weight) too.", bundle: language.bundle, comment: "Change a set: other sets take the new weight; first the numbers, 2 and 3")
    }

    /// "Sets 2 and 3 take this weight too."
    static func takers(_ numbers: [Int], language: DisplayLanguage = .app) -> String? {
        guard let first = numbers.first else { return nil }
        if numbers.count == 1 {
            return String(localized: "Set \(first) takes this weight too.", bundle: language.bundle, locale: language.locale, comment: "Keypad: another set takes the typed weight")
        }
        return String(localized: "Sets \(numberList(numbers, language: language)) take this weight too.", bundle: language.bundle, comment: "Keypad: other sets take the typed weight; the numbers, 2 and 3")
    }

    /// "2 and 3", "2, 3 and 4", "2 ו-3".
    static func numberList(_ numbers: [Int], language: DisplayLanguage = .app) -> String {
        guard numbers.count > 1, let last = numbers.last else { return numbers.map(String.init).joined() }
        let first = numbers.dropLast().map(String.init).joined(separator: ", ")
        return String(localized: "\(first) and \(last)", bundle: language.bundle, locale: language.locale, comment: "Numbers of sets: 2 and 3")
    }

    /// What VoiceOver says for a set: "Set 1, done, 45 kilograms, 11 repetitions, 2 more possible".
    static func spokenSet(
        _ location: WorkoutLogic.SetLocation, isCurrent: Bool, exercise: ExerciseRecord?, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        var parts = [setName(number: location.number, language: language)]
        if isCurrent {
            parts.append(String(localized: "current", bundle: bundle, comment: "VoiceOver: the set that is next"))
        } else if location.set.isDone {
            parts.append(String(localized: "done", bundle: bundle))
            parts.append(spokenWeight(location.set.weightKg, exercise: exercise, unit: unit, language: language))
            parts.append(RepsText.spoken(location.set.reps, language: language))
            if location.set.type != .warmup {
                parts.append(answer(location.set.rir, language: language) ?? String(localized: "no answer yet", bundle: bundle, comment: "VoiceOver: a set whose question is open"))
            }
        } else {
            parts.append(String(localized: "not done", bundle: bundle))
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Why this weight (5.6)

    /// - Parameter otherWorkout: The name of the workout the numbers come from, when it is another one than today's.
    static func reason(
        _ entry: WorkoutExerciseRecord, exercise: ExerciseRecord?, otherWorkout: String? = nil, language: DisplayLanguage = .app
    ) -> String? {
        guard let suggestion = entry.suggestion, let sentence = Self.sentence(entry, suggestion, exercise, language) else { return nil }
        guard let otherWorkout, !otherWorkout.isEmpty else { return sentence }
        let from = String(localized: "Last time in \(LTR.isolate(otherWorkout)).", bundle: language.bundle, comment: "Added to the reason for a weight: the numbers come from another workout")
        return "\(sentence) \(from)"
    }

    private static func sentence(
        _ entry: WorkoutExerciseRecord, _ suggestion: Suggestion, _ exercise: ExerciseRecord?, _ language: DisplayLanguage
    ) -> String? {
        let bundle = language.bundle, locale = language.locale, helps = exercise?.loadType == .assistance
        switch suggestion.reason {
        case .allSetsAtTop(_, let top, _):
            let holds = entry.holdsIncrease(loadType: exercise?.loadType ?? .total)
            if suggestion.exceedsRecommendedIncreases, !holds || entry.suggestionAccepted == true {
                return String(localized: "\(top) in every set. A third step up today is a lot.", bundle: bundle, locale: locale, comment: "Why this weight")
            }
            if !suggestion.isIncrease {
                return String(localized: "\(top) in every set. That is as far as this one goes.", bundle: bundle, locale: locale, comment: "Why this weight")
            }
            if !holds {
                return helps
                    ? String(localized: "\(top) in every set. You can take less help.", bundle: bundle, locale: locale, comment: "Why this weight: the lighter help is offered below")
                    : String(localized: "\(top) in every set. You can go up today.", bundle: bundle, locale: locale, comment: "Why this weight: the heavier weight is offered below")
            }
            return helps
                ? String(localized: "You did \(top) in every set. Today a bit less help.", bundle: bundle, locale: locale, comment: "Why this weight")
                : String(localized: "You did \(top) in every set. Today a bit heavier.", bundle: bundle, locale: locale, comment: "Why this weight")
        case .repsBelowTop(_, _, let top):
            return helps
                ? String(localized: "Do \(top) in every set, then take less help.", bundle: bundle, locale: locale, comment: "Why this weight")
                : String(localized: "Do \(top) in every set, then add weight.", bundle: bundle, locale: locale, comment: "Why this weight")
        case .lowRIR:
            return String(localized: "Close to your limit last time. Same weight.", bundle: bundle, comment: "Why this weight")
        case .missingRIR(let missing, _):
            return missing == 1
                ? String(localized: "One set has no answer. Same weight.", bundle: bundle, comment: "Why this weight")
                : String(localized: "\(missing) sets have no answer. Same weight.", bundle: bundle, locale: locale, comment: "Why this weight")
        case .missingSets(let done, let planned):
            return String(localized: "You did \(done) of \(planned) sets. Same weight.", bundle: bundle, locale: locale, comment: "Why this weight")
        case .missingWeight, .missingReps:
            return String(localized: "A number is missing from last time. Same weight.", bundle: bundle, comment: "Why this weight")
        case .increaseTooHard:
            return String(localized: "You moved up and it was hard. Stay here.", bundle: bundle, comment: "Why this weight")
        case .noHistory:
            let range = LTR.isolate(Formatting.repRange(entry.repMin, entry.repMax))
            return String(localized: "First time: start light, aim for \(range).", bundle: bundle, comment: "Why this weight; the placeholder is a range of repetitions, 10–12")
        case .notFeelingWell:
            return String(localized: "Same as last time, no more.", bundle: bundle, comment: "Why this weight, on an easy day")
        case .deloadWeek:
            return String(localized: "A lighter week, on purpose.", bundle: bundle, comment: "Why this weight")
        case .unspecified:
            return nil
        }
    }

    // MARK: The end

    /// "17 sets in 48 minutes, 6,123 kg lifted."
    static func finished(sets: Int, minutes: Int, volumeKg: Double, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle, setsText = setCount(sets, language: language), time = minuteCount(minutes, language: language)
        let total = Units.displayValue(kilograms: volumeKg, in: unit).rounded()
        guard total > 0 else {
            return prefixJoined(String(localized: "\(setsText) in \(time).", bundle: bundle, comment: "End of a workout: 17 sets in 48 minutes."))
        }
        let number = Int(total).formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
        let lifted = LTR.measure("\(number) \(unit.shortName(in: language))", in: language)
        return prefixJoined(String(localized: "\(setsText) in \(time), \(lifted) lifted.", bundle: bundle, comment: "End of a workout: 17 sets in 48 minutes, 6,123 kg lifted."))
    }

    /// Hebrew "in" is a letter that takes a hyphen before digits ("ב-48 דקות") but none before a word:
    /// "one minute" is the only length of time that starts with a word. The localized pattern can put a
    /// direction mark around it.
    static func prefixJoined(_ sentence: String) -> String {
        sentence.replacingOccurrences(
            of: "ב-([\\x{2066}-\\x{2069}\\x{200E}\\x{200F}]*)דקה", with: "ב$1דקה", options: .regularExpression
        )
    }

    /// The first true sentence of docs/DESIGN.md 5.7 "The end".
    static func comparison(_ comparison: WorkoutComparison, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        if comparison.moreCount > 0 {
            return comparison.comparedCount == 1
                ? String(localized: "More than last time.", bundle: bundle, comment: "End of a workout with one exercise")
                : String(localized: "More than last time in \(comparison.moreCount) of \(comparison.comparedCount) exercises.", bundle: bundle, locale: language.locale, comment: "End of a workout")
        }
        if comparison.comparedCount > 0, comparison.exercises.allSatisfy({ $0.outcome == .same }) {
            return String(localized: "The same as last time.", bundle: bundle, comment: "End of a workout")
        }
        return String(localized: "Every set counts.", bundle: bundle, comment: "End of a workout")
    }

    /// "Heaviest Chest Press yet" and "42.5 kg × 10, up from 40 kg".
    static func record(_ event: PersonalRecordEvent, exercise: ExerciseRecord, unit: WeightUnit, language: DisplayLanguage = .app) -> (title: String, detail: String) {
        let bundle = language.bundle, name = LTR.isolate(exercise.name)
        let set = result(
            weightKg: event.weightKg, reps: event.reps, isBodyweight: exercise.equipment == .bodyweight,
            isHelp: exercise.loadType == .assistance, unit: unit, language: language
        )
        switch event.kind {
        case .heaviestWeight:
            let old = weight(event.oldValue, unit: unit, language: language)
            if exercise.loadType == .assistance {
                return (
                    String(localized: "Least help on \(name) yet", bundle: bundle, comment: "End of a workout: a record"),
                    String(localized: "\(set), down from \(old)", bundle: bundle, comment: "A record: the set and the value before")
                )
            }
            return (
                String(localized: "Heaviest \(name) yet", bundle: bundle, comment: "End of a workout: a record"),
                String(localized: "\(set), up from \(old)", bundle: bundle, comment: "A record: the set and the value before")
            )
        case .bestRepsAtWeight:
            return (
                String(localized: "Most reps on \(name) yet", bundle: bundle, comment: "End of a workout: a record"),
                String(localized: "\(set), up from \(Int(event.oldValue))", bundle: bundle, locale: language.locale, comment: "A record: the set and the repetitions before")
            )
        case .bestE1RM:
            return (
                String(localized: "Strongest \(name) yet", bundle: bundle, comment: "End of a workout: a record"),
                set
            )
        }
    }

    /// "Next: Lower A, tomorrow".
    static func next(_ upcoming: UpcomingWorkout, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle, name = LTR.isolate(upcoming.planDay.name)
        guard let days = upcoming.daysFromToday, days > 0 else {
            return String(localized: "Next: \(name)", bundle: bundle, comment: "The next workout")
        }
        if days == 1 { return String(localized: "Next: \(name), tomorrow", bundle: bundle, comment: "The next workout") }
        guard let weekday = Schedule.scheduledWeekday(of: upcoming.planDay) else {
            return String(localized: "Next: \(name)", bundle: bundle, comment: "The next workout")
        }
        let day = DateText.weekdayName(weekday, language: language)
        return String(localized: "Next: \(name), on \(day)", bundle: bundle, comment: "The next workout and its weekday")
    }
}
