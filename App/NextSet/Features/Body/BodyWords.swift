import LiftCore
import LiftData
import SwiftUI

/// The words of the body-weight screens (docs/DESIGN.md 6.3): the judgement in a few words and the weekly change.
enum BodyWords {
    /// "on track"; `nil` when there is nothing to judge.
    static func short(_ judgement: TrendJudgement, language: DisplayLanguage = .app) -> String? {
        let bundle = language.bundle
        switch judgement {
        case .onTrack: return String(localized: "on track", bundle: bundle)
        case .fasterThanNeeded: return String(localized: "faster than you need", bundle: bundle)
        case .slowerThanNeeded: return String(localized: "slower than you need", bundle: bundle)
        case .inRange: return String(localized: "you’re there", bundle: bundle)
        case .insufficientData: return nil
        }
    }

    static func headline(_ judgement: TrendJudgement, language: DisplayLanguage = .app) -> String? {
        let bundle = language.bundle
        switch judgement {
        case .onTrack: return String(localized: "On track", bundle: bundle)
        case .fasterThanNeeded: return String(localized: "Faster than you need", bundle: bundle)
        case .slowerThanNeeded: return String(localized: "Slower than you need", bundle: bundle)
        case .inRange: return String(localized: "You’re there", bundle: bundle)
        case .insufficientData: return nil
        }
    }

    /// Whether the seven-day average is one: it rests on more than a single weigh-in.
    static func isAverage(_ summary: WeightTrendSummary) -> Bool {
        summary.currentAverageKg != nil && summary.current.measurementCount > 1
    }

    /// "Down 0.2 kg a week"; `nil` when the weekly rate is not known.
    static func change(
        _ kilogramsPerWeek: Double?, unit: WeightUnit, decimals: Int = 1, language: DisplayLanguage = .app
    ) -> String? {
        guard let kilogramsPerWeek, kilogramsPerWeek.isFinite else { return nil }
        let bundle = language.bundle
        let value = Units.convert(kilogramsPerWeek, from: .kg, to: unit)
        let number = Formatting.number(abs(value), maxDecimals: decimals)
        if number == Formatting.number(0, maxDecimals: decimals) {
            return String(localized: "Holding steady", bundle: bundle)
        }
        let amount = unit.measure(number, in: language)
        return value < 0
            ? String(localized: "Down \(amount) a week", bundle: bundle)
            : String(localized: "Up \(amount) a week", bundle: bundle)
    }

    /// The line under the headline of the body-weight screen.
    static func sentence(
        for snapshot: BodySnapshot, unit: WeightUnit, now: Date, language: DisplayLanguage = .app
    ) -> String? {
        let bundle = language.bundle
        let summary = snapshot.summary
        let change = change(summary.weeklyRateKg, unit: unit, decimals: 2, language: language)
        switch summary.judgement {
        case .inRange:
            return change.map { "\($0)." }
        case .onTrack, .fasterThanNeeded, .slowerThanNeeded:
            guard let change, let needed = summary.neededWeeklyRateKg else { return change.map { "\($0)." } }
            let number = LTR.isolate(
                Formatting.number(abs(Units.convert(needed, from: .kg, to: unit)), maxDecimals: 2)
            )
            return String(localized: "\(change). Your goal needs \(number).", bundle: bundle)
        case .insufficientData:
            break
        }
        switch summary.insufficiency {
        case .noGoal, .noTargetDate:
            return String(localized: "Set a goal to see if you are on track.", bundle: bundle)
        case .targetDatePassed:
            return String(localized: "The goal date has passed.", bundle: bundle)
        case .noRecentWeighIns:
            guard let day = summary.lastWeighInDay else { return nil }
            let date = DateText.day(day.startDate(in: .current), relativeTo: now, language: language)
            return String(localized: "Last weigh-in on \(date).", bundle: bundle)
        case .tooFewWeighIns, .none:
            let missing = Trend.minimumDaysPerWindow - summary.current.daysWithData
            if missing == 1 {
                return String(localized: "Weigh in on 1 more day to see the trend.", bundle: bundle)
            }
            if missing > 1 {
                return String(localized: "Weigh in on \(missing) more days to see the trend.", bundle: bundle)
            }
            return String(localized: "Weigh in again next week to see the trend.", bundle: bundle)
        }
    }

    /// "1.5 cm less since January"; `nil` with one measurement or none.
    static func waistChange(_ waist: WaistSummary, now: Date, language: DisplayLanguage = .app) -> String? {
        guard let latest = waist.latest, let first = waist.first else { return nil }
        let bundle = language.bundle
        let difference = latest.value - first.value
        let month = ShortDate.month(first.date, now: now, language: language)
        let number = BodyText.centimetreNumber(abs(difference))
        if number == BodyText.centimetreNumber(0) {
            return String(localized: "The same as in \(month)", bundle: bundle)
        }
        let amount = LTR.measure(number, unit: BodyText.centimetreSymbol(in: language), in: language)
        return difference < 0
            ? String(localized: "\(amount) less since \(month)", bundle: bundle)
            : String(localized: "\(amount) more since \(month)", bundle: bundle)
    }
}
