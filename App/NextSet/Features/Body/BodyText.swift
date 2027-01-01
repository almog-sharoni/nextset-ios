import Foundation
import LiftCore
import LiftData

/// The texts of the Body tab that are composed from values. Every function takes the display unit and
/// the language, so the unit tests can check both languages without a simulator in that language.
enum BodyText {
    /// The symbol of centimetres. A waist is stored and shown in cm in both weight units
    /// (D-411).
    static func centimetreSymbol(in language: DisplayLanguage = .app) -> String {
        String(localized: "cm", bundle: language.bundle, comment: "Unit after a length, short: centimetres")
    }

    // MARK: Weights

    /// A seven-day average as a bare number in the display unit, to one decimal: `"82.4"`; `"–"` when
    /// there is none.
    static func averageNumber(_ kilograms: Double?, unit: WeightUnit) -> String {
        guard let kilograms, kilograms.isFinite else { return Formatting.blank }
        return Formatting.number(Units.convert(kilograms, from: .kg, to: unit), maxDecimals: 1)
    }

    /// A seven-day average with its unit, as one left-to-right fragment: `"82.4 kg"`; `"–"` when there
    /// is none.
    static func average(_ kilograms: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let number = averageNumber(kilograms, unit: unit)
        guard number != Formatting.blank else { return number }
        return unit.measure(number, in: language)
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
    static func goalRange(minKg: Double?, maxKg: Double?, unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        let low = [minKg, maxKg].compactMap { $0 }.min()
        let high = [minKg, maxKg].compactMap { $0 }.max()
        guard let low, let high else { return Formatting.blank }
        let lowText = Formatting.weight(kilograms: low, in: unit, purpose: .body)
        let highText = Formatting.weight(kilograms: high, in: unit, purpose: .body)
        if lowText == highText {
            return unit.measure(lowText, in: language)
        }
        return unit.measure("\(lowText)\(Formatting.rangeSeparator)\(highText)", in: language)
    }

    // MARK: Waist

    /// A length in cm as a bare number: `"88.5"`.
    static func centimetreNumber(_ value: Double) -> String {
        Formatting.number(value, maxDecimals: 1)
    }

    /// A length in cm with its unit, left to right: `"88.5 cm"`; `"–"` when not recorded.
    static func centimetres(_ value: Double?, language: DisplayLanguage = .app) -> String {
        guard let value, value.isFinite else { return Formatting.blank }
        return LTR.measure(centimetreNumber(value), unit: centimetreSymbol(in: language), in: language)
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
}
