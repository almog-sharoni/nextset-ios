import Foundation
import LiftCore

/// Personal records as text. The names of the kinds are `PersonalRecordKind.displayName(loadType:in:)`.
enum RecordPresenter {
    /// The value of a record as one left-to-right fragment: the set for a weight or rep record
    /// (`"100 kg × 5"`), the estimate for a 1RM record (`"112.5 kg"`).
    static func valueText(for record: PersonalRecord, unit: WeightUnit) -> String {
        valueText(kind: record.kind, value: record.value, weightKg: record.weightKg, reps: record.reps, unit: unit)
    }

    /// The new value of a record that was just set, in the same form.
    static func valueText(for event: PersonalRecordEvent, unit: WeightUnit) -> String {
        valueText(kind: event.kind, value: event.newValue, weightKg: event.weightKg, reps: event.reps, unit: unit)
    }

    /// The line shown when a set breaks a record: "New record · Heaviest weight".
    static func newRecordLine(
        for event: PersonalRecordEvent,
        loadType: LoadType = .total,
        language: DisplayLanguage = .app
    ) -> String {
        let name = event.kind.displayName(loadType: loadType, in: language)
        return String(localized: "New record · \(name)", bundle: language.bundle)
    }

    private static func valueText(
        kind: PersonalRecordKind,
        value: Double,
        weightKg: Double,
        reps: Int,
        unit: WeightUnit
    ) -> String {
        switch kind {
        case .heaviestWeight, .bestRepsAtWeight:
            SetPresenter.summary(weightKg: weightKg, reps: reps, unit: unit)
        case .bestE1RM:
            WeightFormat.text(kilograms: value, in: unit)
        }
    }
}

/// The body-weight trend as text (LiftCore `WeightTrendSummary`). Always about seven-day averages.
enum TrendPresenter {
    /// The one line that judges the trend: "On track", "Slower than needed", or what is missing
    /// ("Not enough weigh-ins to judge the trend").
    static func line(for summary: WeightTrendSummary, language: DisplayLanguage = .app) -> String {
        line(for: summary.judgement, insufficiency: summary.insufficiency, language: language)
    }

    /// The line of a judgement.
    /// - Parameter insufficiency: What is missing when the judgement is `insufficientData`.
    static func line(
        for judgement: TrendJudgement,
        insufficiency: TrendInsufficiency? = nil,
        language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        switch judgement {
        case .onTrack: return String(localized: "On track", bundle: bundle)
        case .fasterThanNeeded: return String(localized: "Faster than needed", bundle: bundle)
        case .slowerThanNeeded: return String(localized: "Slower than needed", bundle: bundle)
        case .inRange: return String(localized: "In the goal range", bundle: bundle)
        case .insufficientData:
            switch insufficiency {
            case .noRecentWeighIns?:
                let days = Trend.windowDays
                return String(localized: "No weigh-in in the last \(days) days", bundle: bundle, locale: language.locale)
            case .tooFewWeighIns?: return String(localized: "Not enough weigh-ins to judge the trend", bundle: bundle)
            case .noGoal?: return String(localized: "No goal weight set", bundle: bundle)
            case .noTargetDate?: return String(localized: "No target date set", bundle: bundle)
            case .targetDatePassed?: return String(localized: "The target date has passed", bundle: bundle)
            case nil: return String(localized: "Not enough data yet", bundle: bundle)
            }
        }
    }

    /// The kind of `ReasonLine` for a judgement: positive when on track or in range, a warning when
    /// slower than needed, information otherwise.
    static func reasonKind(for judgement: TrendJudgement) -> ReasonLine.Kind {
        switch judgement {
        case .onTrack, .inRange: .positive
        case .slowerThanNeeded: .warning
        case .fasterThanNeeded, .insufficientData: .info
        }
    }

    /// The weekly rate of change: "−0.4 kg per week", "+0.2 kg per week"; `"–"` when it is not known.
    static func weeklyRate(_ kilogramsPerWeek: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        guard kilogramsPerWeek != nil else { return Formatting.blank }
        let change = WeightDisplay.signedChange(kilogramsPerWeek, unit: unit)
        return String(localized: "\(change) per week", bundle: language.bundle)
    }
}
