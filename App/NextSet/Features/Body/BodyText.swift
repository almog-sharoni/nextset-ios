import Foundation
import LiftCore
import LiftData

/// The texts of the Body tab that are composed from values. Every function takes the display unit and
/// the language, so the unit tests can check both languages without a simulator in that language.
enum BodyText {
    /// The symbol of centimetres. A waist is stored and shown in cm in both weight units
    /// (docs/decisions/body.md).
    static let centimetreSymbol = "cm"

    // MARK: Weights

    /// A seven-day average as a bare number in the display unit, to one decimal: `"82.4"`; `"–"` when
    /// there is none.
    static func averageNumber(_ kilograms: Double?, unit: WeightUnit) -> String {
        guard let kilograms, kilograms.isFinite else { return Formatting.blank }
        return Formatting.number(Units.convert(kilograms, from: .kg, to: unit), maxDecimals: 1)
    }

    /// A seven-day average with its unit, as one left-to-right fragment: `"82.4 kg"`; `"–"` when there
    /// is none.
    static func average(_ kilograms: Double?, unit: WeightUnit) -> String {
        let number = averageNumber(kilograms, unit: unit)
        guard number != Formatting.blank else { return number }
        return LTR.isolate("\(number) \(unit.symbol)")
    }

    /// What VoiceOver says for a seven-day average: "82.4 kilograms"; "Not enough data yet" when there
    /// is none.
    static func spokenAverage(_ kilograms: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let number = averageNumber(kilograms, unit: unit)
        guard number != Formatting.blank else {
            return String(localized: "Not enough data yet", bundle: language.bundle)
        }
        switch unit {
        case .kg: return String(localized: "\(number) kilograms", bundle: language.bundle)
        case .lb: return String(localized: "\(number) pounds", bundle: language.bundle)
        }
    }

    /// One weigh-in as logged: `"82.45 kg"`, `"181.7 lb"`.
    static func weight(_ kilograms: Double?, unit: WeightUnit) -> String {
        WeightDisplay.text(kilograms, unit: unit, purpose: .body)
    }

    /// A goal range: `"79–81 kg"`, a single weight `"80 kg"`; `"–"` when no target weight is set.
    static func goalRange(minKg: Double?, maxKg: Double?, unit: WeightUnit) -> String {
        let low = [minKg, maxKg].compactMap { $0 }.min()
        let high = [minKg, maxKg].compactMap { $0 }.max()
        guard let low, let high else { return Formatting.blank }
        let lowText = Formatting.weight(kilograms: low, in: unit, purpose: .body)
        let highText = Formatting.weight(kilograms: high, in: unit, purpose: .body)
        if lowText == highText {
            return LTR.isolate("\(lowText) \(unit.symbol)")
        }
        return LTR.isolate("\(lowText)\(Formatting.rangeSeparator)\(highText) \(unit.symbol)")
    }

    /// A weekly rate with its sign, to two decimals, as one left-to-right fragment: `"−0.25 kg"`,
    /// `"+0.1 kg"`, `"0 kg"`; `"–"` when not known. Two decimals, because the rate and the rate needed
    /// are often a few hundredths apart (docs/decisions/body.md).
    static func rate(_ kilogramsPerWeek: Double?, unit: WeightUnit) -> String {
        guard let kilogramsPerWeek, kilogramsPerWeek.isFinite else { return Formatting.blank }
        let magnitude = Formatting.number(
            Units.convert(abs(kilogramsPerWeek), from: .kg, to: unit), maxDecimals: 2
        )
        let sign = magnitude == "0" ? "" : (kilogramsPerWeek < 0 ? "\u{2212}" : "+")
        return LTR.isolate("\(sign)\(magnitude) \(unit.symbol)")
    }

    // MARK: Waist

    /// A length in cm as a bare number: `"88.5"`.
    static func centimetreNumber(_ value: Double) -> String {
        Formatting.number(value, maxDecimals: 1)
    }

    /// A length in cm with its unit, left to right: `"88.5 cm"`; `"–"` when not recorded.
    static func centimetres(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Formatting.blank }
        return LTR.isolate("\(centimetreNumber(value)) \(centimetreSymbol)")
    }

    /// A change in cm with its sign: `"−1.5 cm"`, `"+0.5 cm"`, `"0 cm"`; `"–"` when not known.
    static func signedCentimetres(_ value: Double?) -> String {
        guard let value, value.isFinite else { return Formatting.blank }
        let magnitude = centimetreNumber(abs(value))
        let sign = magnitude == "0" ? "" : (value < 0 ? "\u{2212}" : "+")
        return LTR.isolate("\(sign)\(magnitude) \(centimetreSymbol)")
    }

    /// What VoiceOver says for a length: "88.5 centimeters".
    static func spokenCentimetres(_ value: Double, language: DisplayLanguage = .app) -> String {
        let number = centimetreNumber(value)
        return String(localized: "\(number) centimeters", bundle: language.bundle)
    }

    // MARK: Measurements

    /// A stored measurement with its unit: a weight in the display unit, a waist in cm.
    static func value(of measurement: BodyMeasurementRecord, unit: WeightUnit) -> String {
        switch measurement.kind {
        case .weight: weight(measurement.value, unit: unit)
        case .waist: centimetres(measurement.value)
        // A kind this version does not know has no known unit: the bare number.
        case .other: LTR.isolate(Formatting.number(measurement.value, maxDecimals: 2))
        }
    }

    /// What VoiceOver says for a stored measurement: "82.4 kilograms", "88.5 centimeters".
    static func spokenValue(
        of measurement: BodyMeasurementRecord,
        unit: WeightUnit,
        language: DisplayLanguage = .app
    ) -> String {
        switch measurement.kind {
        case .weight: WeightDisplay.spoken(measurement.value, unit: unit, purpose: .body, language: language)
        case .waist: spokenCentimetres(measurement.value, language: language)
        case .other: Formatting.number(measurement.value, maxDecimals: 2)
        }
    }

    /// What VoiceOver says for a row of the entries list: value, "Approximate", day, note.
    static func spokenEntry(
        _ measurement: BodyMeasurementRecord,
        unit: WeightUnit,
        now: Date,
        calendar: Calendar = .current,
        language: DisplayLanguage = .app
    ) -> String {
        var parts = [spokenValue(of: measurement, unit: unit, language: language)]
        if measurement.isApproximate {
            parts.append(String(localized: "Approximate", bundle: language.bundle))
        }
        parts.append(DateText.relativeDay(measurement.date, now: now, calendar: calendar, language: language))
        let note = measurement.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            parts.append(note)
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Trend

    /// The SF Symbol of a judgement. The line always has a symbol and words; colour is never the only
    /// carrier.
    static func symbol(for judgement: TrendJudgement) -> String {
        switch judgement {
        case .onTrack: Theme.Symbol.positive
        case .inRange: "target"
        case .fasterThanNeeded: "hare.fill"
        case .slowerThanNeeded: "tortoise.fill"
        case .insufficientData: "info.circle"
        }
    }

    /// What the seven-day average was made of: "From 4 weigh-ins"; with an approximate weigh-in among
    /// them "From 4 weigh-ins · Includes approximate weigh-ins". `nil` when the last seven days have no
    /// weigh-in.
    static func basis(of summary: WeightTrendSummary, language: DisplayLanguage = .app) -> String? {
        let count = summary.current.measurementCount
        guard count > 0 else { return nil }
        let bundle = language.bundle
        var text = count == 1
            ? String(localized: "From 1 weigh-in", bundle: bundle)
            : String(localized: "From \(count) weigh-ins", bundle: bundle, locale: language.locale)
        if summary.current.approximateCount > 0 {
            text += " · " + String(localized: "Includes approximate weigh-ins", bundle: bundle)
        }
        return text
    }

    /// What is missing, in full sentences, when the trend cannot be judged or a number is blank. Empty
    /// when everything is there.
    static func missing(
        in summary: WeightTrendSummary,
        calendar: Calendar = .current,
        now: Date,
        language: DisplayLanguage = .app
    ) -> [String] {
        let bundle = language.bundle
        let locale = language.locale
        let needed = Trend.minimumDaysPerWindow
        var lines: [String] = []

        let currentIsUsable = summary.current.daysWithData >= needed
        if summary.current.daysWithData == 0 {
            if let lastDay = summary.lastWeighInDay {
                let day = DateText.relativeDay(
                    lastDay.startDate(in: calendar), now: now, calendar: calendar, language: language
                )
                lines.append(String(
                    localized: "Log a weight to see your 7-day average again. Last weigh-in: \(day).",
                    bundle: bundle
                ))
            } else {
                lines.append(String(localized: "Log a weight to see your 7-day average.", bundle: bundle))
            }
        } else if !currentIsUsable {
            let have = summary.current.daysWithData
            lines.append(String(
                localized: "A trend needs weigh-ins on at least \(needed) different days of the last 7. So far: \(have).",
                bundle: bundle,
                locale: locale
            ))
        } else if summary.weeklyRateKg == nil {
            let have = summary.previous.daysWithData
            lines.append(String(
                localized: "The weekly rate compares the last 7 days with the 7 days before. Those need weigh-ins on at least \(needed) days and have \(have).",
                bundle: bundle,
                locale: locale
            ))
        }

        switch summary.insufficiency {
        case .noGoal?:
            lines.append(String(localized: "Set a goal weight to see the rate you need.", bundle: bundle))
        case .noTargetDate?:
            lines.append(String(localized: "Add a target date to your goal to see the rate you need.", bundle: bundle))
        case .targetDatePassed?:
            lines.append(String(localized: "Choose a new target date to see the rate you need.", bundle: bundle))
        case .noRecentWeighIns?, .tooFewWeighIns?, nil:
            break
        }
        return lines
    }

    /// The days left until the goal date: "70 days left", "1 day left", "The target date has passed";
    /// `nil` without a goal date.
    static func daysLeft(_ days: Int?, language: DisplayLanguage = .app) -> String? {
        guard let days else { return nil }
        let bundle = language.bundle
        if days <= 0 {
            return String(localized: "The target date has passed", bundle: bundle)
        }
        if days == 1 {
            return String(localized: "1 day left", bundle: bundle)
        }
        return String(localized: "\(days) days left", bundle: bundle, locale: language.locale)
    }
}
