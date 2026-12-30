import Foundation
import LiftCore

/// Which way a suggestion points. The symbol carries it, never the colour alone.
enum SuggestionDirection: String, CaseIterable, Sendable {
    /// One progression step: arrow up.
    case increase
    /// Keep the weight: equal sign.
    case hold
    /// A lighter weight than last time (a planned lighter week): arrow down.
    case decrease
    /// No history: the weight is blank. Information icon.
    case firstTime

    /// The direction of a suggestion.
    init(_ suggestion: Suggestion) {
        switch suggestion.kind {
        case .increase: self = .increase
        case .firstTime: self = .firstTime
        case .hold: self = suggestion.reason == .deloadWeek ? .decrease : .hold
        }
    }

    /// The kind of `ReasonLine` that shows this direction.
    var reasonKind: ReasonLine.Kind {
        switch self {
        case .increase: .increase
        case .hold: .hold
        case .decrease: .decrease
        case .firstTime: .info
        }
    }

    /// The SF Symbol: `arrow.up`, `equal`, `arrow.down`, `info.circle`.
    var symbolName: String {
        reasonKind.systemImage
    }

    /// The direction in a word, for VoiceOver: "Increase", "Keep the weight", "Lighter weight", "First time".
    func spokenName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .increase: return String(localized: "Increase", bundle: bundle)
        case .hold: return String(localized: "Keep the weight", bundle: bundle)
        case .decrease: return String(localized: "Lighter weight", bundle: bundle)
        case .firstTime: return String(localized: "First time", bundle: bundle)
        }
    }
}

/// Turns a LiftCore `Suggestion` into the texts the app shows: the headline ("42.5 kg × 10"), the one-line
/// reason, the rule-6 alternative and the rule-7 notice (docs/SPEC.md, progression rules).
///
/// ```swift
/// if let suggestion = entry.suggestion {
///     let direction = SuggestionDirection(suggestion)
///     Label {
///         Text(verbatim: SuggestionPresenter.headline(for: suggestion, unit: settings.weightUnit))
///     } icon: {
///         Image(systemName: direction.symbolName)
///     }
///     if let reason = SuggestionPresenter.reason(for: suggestion) {
///         ReasonLine(direction.reasonKind, verbatim: reason)
///     }
/// }
/// ```
enum SuggestionPresenter {
    /// Weight and rep target as one left-to-right fragment: `"42.5 kg × 10"`, `"40 kg × 8–12"`.
    /// A suggestion without a weight (no history, or the weight was never recorded) shows the rep target
    /// alone ("8–12 reps"); `"–"` when it has neither.
    static func headline(for suggestion: Suggestion, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        guard let weight = suggestion.weightKg else {
            return RepsText.target(low: suggestion.repsLow, high: suggestion.repsHigh, language: language)
        }
        let load = "\(WeightFormat.number(kilograms: weight, in: unit)) \(unit.symbol)"
        guard suggestion.repsLow != nil || suggestion.repsHigh != nil else {
            return LTR.isolate(load)
        }
        let reps = Formatting.repRange(low: suggestion.repsLow, high: suggestion.repsHigh)
        return LTR.isolate("\(load) \(Formatting.timesSign) \(reps)")
    }

    /// The one short line that says why: "All sets hit 12 with RIR 2+", "Only 2 of 3 sets done".
    /// `nil` for `SuggestionReason.unspecified`: the suggestion is then shown without a reason line.
    static func reason(for suggestion: Suggestion, language: DisplayLanguage = .app) -> String? {
        reason(suggestion.reason, kind: suggestion.kind, language: language)
    }

    /// The one-line text of a reason.
    /// - Parameter kind: The kind of the suggestion the reason belongs to. `allSetsAtTop` reads differently
    ///   when the step was earned but cannot be taken (`hold`).
    static func reason(
        _ reason: SuggestionReason,
        kind: SuggestionKind = .hold,
        language: DisplayLanguage = .app
    ) -> String? {
        let bundle = language.bundle
        let locale = language.locale
        switch reason {
        case let .allSetsAtTop(_, topReps, _):
            if kind == .increase {
                // "RIR 2+" is one left-to-right fragment: in Hebrew the plus would jump to the other side.
                let threshold = LTR.isolate("RIR \(RIR.display(ProgressionEngine.minimumRIRForIncrease))+")
                return String(localized: "All sets hit \(topReps) with \(threshold)", bundle: bundle, locale: locale)
            }
            return String(localized: "All sets hit \(topReps) · no further step to take", bundle: bundle, locale: locale)
        case let .repsBelowTop(setsAtTop, sets, topReps):
            return String(localized: "\(setsAtTop) of \(sets) sets hit \(topReps)", bundle: bundle, locale: locale)
        case let .lowRIR(lowestRIR):
            let rir = LTR.isolate(RIRText.value(lowestRIR))
            return String(localized: "Lowest RIR was \(rir) · keep the weight", bundle: bundle, locale: locale)
        case let .missingRIR(missing, _):
            if missing == 1 {
                return String(localized: "RIR missing on 1 set", bundle: bundle)
            }
            return String(localized: "RIR missing on \(missing) sets", bundle: bundle, locale: locale)
        case let .missingSets(done, planned):
            return String(localized: "Only \(done) of \(planned) sets done", bundle: bundle, locale: locale)
        case let .missingWeight(missing, _):
            if missing == 1 {
                return String(localized: "Weight missing on 1 set", bundle: bundle)
            }
            return String(localized: "Weight missing on \(missing) sets", bundle: bundle, locale: locale)
        case let .missingReps(missing, _):
            if missing == 1 {
                return String(localized: "Reps missing on 1 set", bundle: bundle)
            }
            return String(localized: "Reps missing on \(missing) sets", bundle: bundle, locale: locale)
        case let .increaseTooHard(lowestRIR):
            let rir = LTR.isolate(RIRText.value(lowestRIR))
            return String(localized: "RIR fell to \(rir) after the increase", bundle: bundle, locale: locale)
        case .noHistory:
            return String(localized: "No history yet · start light", bundle: bundle)
        case .notFeelingWell:
            return String(localized: "Not feeling well · no increases", bundle: bundle)
        case .deloadWeek:
            return String(localized: "Lighter week · less weight on purpose", bundle: bundle)
        case .unspecified:
            return nil
        }
    }

    /// Rule 6: the label of the second weight offered next to the suggestion: "Or go back to 40 kg".
    /// `nil` when the suggestion has no alternative.
    static func alternativeLabel(for suggestion: Suggestion, unit: WeightUnit, language: DisplayLanguage = .app) -> String? {
        guard let alternative = suggestion.alternativeWeightKg else { return nil }
        let weight = WeightFormat.text(kilograms: alternative, in: unit)
        return String(localized: "Or go back to \(weight)", bundle: language.bundle)
    }

    /// Rule 7: the notice for an increase beyond the recommended number per workout:
    /// "More than 2 increases in this workout". `nil` when the suggestion is within the recommendation.
    static func increaseNotice(for suggestion: Suggestion, language: DisplayLanguage = .app) -> String? {
        guard suggestion.exceedsRecommendedIncreases else { return nil }
        let limit = ProgressionEngine.recommendedMaxIncreases
        return String(localized: "More than \(limit) increases in this workout", bundle: language.bundle, locale: language.locale)
    }

    /// Rule 1: a note for a suggestion that had to use the exercise's last session in a different workout:
    /// "Based on another workout". `nil` when the same workout was compared or there is no history.
    static func comparisonNote(for suggestion: Suggestion, language: DisplayLanguage = .app) -> String? {
        guard suggestion.basedOnWorkoutID != nil, !suggestion.comparedSameDay else { return nil }
        return String(localized: "Based on another workout", bundle: language.bundle)
    }

    /// What VoiceOver says for the whole suggestion:
    /// "Suggestion: Increase, 42.5 kilograms, 10 reps. All sets hit 12 with RIR 2+".
    static func spoken(for suggestion: Suggestion, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        var parts = [SuggestionDirection(suggestion).spokenName(in: language)]
        if suggestion.weightKg != nil {
            parts.append(WeightDisplay.spoken(suggestion.weightKg, unit: unit, language: language))
        }
        let reps = RepsText.spokenTarget(low: suggestion.repsLow, high: suggestion.repsHigh, language: language)
        if !reps.isEmpty {
            parts.append(reps)
        }
        let summary = parts.joined(separator: ", ")
        var sentences = [String(localized: "Suggestion: \(summary)", bundle: language.bundle)]
        sentences.append(contentsOf: [
            reason(for: suggestion, language: language),
            alternativeLabel(for: suggestion, unit: unit, language: language),
            increaseNotice(for: suggestion, language: language),
        ].compactMap { $0 })
        return sentences.joined(separator: ". ")
    }
}
