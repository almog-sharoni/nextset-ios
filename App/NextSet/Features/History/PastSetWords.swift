import Foundation
import LiftCore

/// The words of the sets of a past workout (docs/DESIGN.md 6.3). The workout screen has its own
/// (``WorkoutWords/answer(_:language:)``). Pure functions; pass a language in tests.
enum PastSetWords {
    /// "could do 2 more"; `nil` for a set without an answer.
    static func answer(_ rir: Double?, language: DisplayLanguage = .app) -> String? {
        guard let rir = RIR.normalized(rir) else { return nil }
        let bundle = language.bundle, low = Int(rir.rounded(.down))
        if rir != rir.rounded(.down), low < 4 {
            return String(localized: "could do \(low) or \(low + 1) more", bundle: bundle, locale: language.locale, comment: "Past workout: how many more repetitions were possible")
        }
        switch low {
        case 0: return String(localized: "could do no more", bundle: bundle, comment: "Past workout: how many more repetitions were possible")
        case 1: return String(localized: "could do 1 more", bundle: bundle, comment: "Past workout: how many more repetitions were possible")
        case 2, 3: return String(localized: "could do \(low) more", bundle: bundle, locale: language.locale, comment: "Past workout: how many more repetitions were possible")
        default: return String(localized: "could do 4+ more", bundle: bundle, comment: "Past workout: how many more repetitions were possible")
        }
    }

    /// Consecutive sets with the same weight, kind and answer: they share one line.
    static func groups(_ sets: [SetRecord]) -> [[SetRecord]] {
        var groups: [[SetRecord]] = []
        for set in sets {
            if let last = groups.last?.last, belong(last, set) {
                groups[groups.count - 1].append(set)
            } else {
                groups.append([set])
            }
        }
        return groups
    }

    private static func belong(_ a: SetRecord, _ b: SetRecord) -> Bool {
        let sameWeight = switch (a.weightKg, b.weightKg) {
        case (nil, nil): true
        case let (old?, new?): Units.isSameWeight(old, new)
        default: false
        }
        return sameWeight && a.type == b.type && RIR.normalized(a.rir) == RIR.normalized(b.rir)
    }

    /// The sets of one line: "35 kg × 15, 15, 15", "12, 12, 10 reps", "25 kg of help × 8, 8"; a drop set and a set to
    /// failure are named. One set reads as everywhere (``WorkoutWords/result(of:exercise:unit:language:)``).
    static func line(
        _ group: [SetRecord], exercise: ExerciseRecord?, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String {
        guard let first = group.first else { return "" }
        var text = values(group, exercise: exercise, unit: unit, language: language)
        if first.type != .working {
            text += ", " + first.type.displayName(in: language)
        }
        return text
    }

    private static func values(
        _ group: [SetRecord], exercise: ExerciseRecord?, unit: WeightUnit, language: DisplayLanguage
    ) -> String {
        guard let first = group.first else { return "" }
        guard group.count > 1 else {
            return WorkoutWords.result(of: first, exercise: exercise, unit: unit, language: language)
        }
        let reps = group.map { RepsText.value($0.reps) }
        if exercise?.equipment == .bodyweight, (first.weightKg ?? 0) == 0 {
            return String(localized: "\(LTR.isolate(reps.joined(separator: ", "))) reps", bundle: language.bundle, comment: "Past workout: the repetitions of several sets, own body")
        }
        var load = Formatting.blank
        if let weight = first.weightKg {
            let amount = "\(Formatting.weight(kilograms: weight, in: unit)) \(unit.shortName(in: language))"
            load = exercise?.loadType == .assistance
                ? String(localized: "\(amount) of help", bundle: language.bundle, comment: "A weight of a machine that helps: 25 kg of help")
                : amount
        }
        // Number, unit and the first repetitions never break apart; the list may wrap after a comma.
        let start = "\(load) \(Formatting.timesSign) \(reps[0])".replacing(" ", with: "\u{00A0}")
        return LTR.measure(([start] + reps.dropFirst()).joined(separator: ", "), in: language)
    }
}
