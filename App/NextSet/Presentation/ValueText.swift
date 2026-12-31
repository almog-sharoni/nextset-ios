import Foundation
import LiftCore

/// Reps as text.
enum RepsText {
    /// The bare number; `"–"` when the reps were not recorded.
    static func value(_ reps: Int?) -> String {
        reps.map(String.init) ?? Formatting.blank
    }

    /// A number of reps with its word: "12 reps", "1 rep".
    static func count(_ reps: Int, language: DisplayLanguage = .app) -> String {
        if reps == 1 {
            return String(localized: "1 rep", bundle: language.bundle)
        }
        return String(localized: "\(reps) reps", bundle: language.bundle, locale: language.locale)
    }

    /// What VoiceOver says for logged reps: "12 reps"; "Reps not recorded" when blank.
    static func spoken(_ reps: Int?, language: DisplayLanguage = .app) -> String {
        guard let reps else {
            return String(localized: "Reps not recorded", bundle: language.bundle)
        }
        return count(reps, language: language)
    }
}

/// Weights as text. The display unit is always passed in: read it from `SharedSettings.weightUnit`
/// (`@Environment(SharedSettings.self)`), so that a change of the setting redraws the screen.
enum WeightDisplay {
    /// Number and unit as one left-to-right fragment: `"42.5 kg"`; `"–"` when not recorded.
    /// The design system's `WeightFormat.text`.
    static func text(_ kilograms: Double?, unit: WeightUnit, purpose: WeightPurpose = .load) -> String {
        WeightFormat.text(kilograms: kilograms, in: unit, purpose: purpose)
    }

    /// What VoiceOver says: "42.5 kilograms", "93.5 pounds", "Weight not recorded".
    /// In the app's language this is the design system's `WeightFormat.spoken`.
    static func spoken(
        _ kilograms: Double?,
        unit: WeightUnit,
        purpose: WeightPurpose = .load,
        language: DisplayLanguage = .app
    ) -> String {
        if language == .app {
            return WeightFormat.spoken(kilograms: kilograms, in: unit, purpose: purpose)
        }
        let bundle = language.bundle
        guard kilograms != nil else {
            return String(localized: "Weight not recorded", bundle: bundle)
        }
        let value = WeightFormat.number(kilograms: kilograms, in: unit, purpose: purpose)
        switch unit {
        case .kg: return String(localized: "\(value) kilograms", bundle: bundle)
        case .lb: return String(localized: "\(value) pounds", bundle: bundle)
        }
    }
}

/// Numbers the user types.
enum NumberInput {
    /// Reads a number typed on the decimal pad: `"82.4"`, `"82,4"` (the decimal comma of many regions),
    /// with spaces around it. Digits of other scripts (Arabic-Indic, as some keyboards type them) are
    /// read as well.
    /// - Returns: The number, or `nil` when the text is empty or not a finite number.
    static func decimal(_ text: String) -> Double? {
        var ascii = ""
        for character in text.trimmingCharacters(in: .whitespacesAndNewlines) {
            if let digit = character.wholeNumberValue, character.isNumber, digit < 10 {
                ascii.append(String(digit))
            } else if character == "," || character == "\u{066B}" {
                ascii.append(".")
            } else {
                ascii.append(character)
            }
        }
        guard !ascii.isEmpty, ascii.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }),
              let value = Double(ascii), value.isFinite
        else { return nil }
        return value
    }

    /// The weight in kg for a number typed in the unit the user works in; `nil` when the text is not a
    /// number. Nothing is rounded (LiftCore `Units.kilograms(fromDisplayValue:in:)`).
    static func kilograms(_ text: String, unit: WeightUnit) -> Double? {
        decimal(text).map { Units.kilograms(fromDisplayValue: $0, in: unit) }
    }
}

/// Lengths of time as text.
enum DurationText {
    /// A running clock, left to right: `"1:30"`, `"1:05:00"` (LiftCore `Formatting.duration`).
    /// For the rest timer and the workout clock.
    static func clock(_ seconds: TimeInterval) -> String {
        LTR.isolate(Formatting.duration(seconds))
    }

    /// A finished length in words, short: "1 hr, 5 min", "45 min"; in Hebrew "שעה ו-5 דק׳".
    /// Whole minutes; less than a minute reads as seconds ("40 sec"). `"–"` when not known.
    static func short(_ seconds: TimeInterval?, language: DisplayLanguage = .app) -> String {
        words(seconds, width: .abbreviated, language: language) ?? Formatting.blank
    }

    /// A finished length in full words, for VoiceOver: "1 hour, 5 minutes". Empty when not known.
    static func spoken(_ seconds: TimeInterval?, language: DisplayLanguage = .app) -> String {
        words(seconds, width: .wide, language: language) ?? ""
    }

    /// A countdown in full words, for VoiceOver: "1 minute, 30 seconds", "45 seconds". Minutes and
    /// seconds, nothing rounded away; for the rest timer. A negative or non-finite value reads as zero.
    static func spokenCountdown(_ seconds: TimeInterval, language: DisplayLanguage = .app) -> String {
        let whole = seconds.isFinite && seconds > 0 ? Int64(min(seconds, 9e15)) : 0
        return Duration.seconds(whole)
            .formatted(.units(allowed: [.minutes, .seconds], width: .wide).locale(language.locale))
    }

    /// Whole minutes with the word: "45 min"; `"–"` when not known. For cardio and plan estimates.
    static func minutes(_ minutes: Double?, language: DisplayLanguage = .app) -> String {
        guard let minutes, minutes.isFinite, minutes >= 0 else { return Formatting.blank }
        return Duration.seconds(Int64(minutes.rounded()) * 60)
            .formatted(.units(allowed: [.minutes], width: .abbreviated).locale(language.locale))
    }

    private static func words(
        _ seconds: TimeInterval?,
        width: Duration.UnitsFormatStyle.UnitWidth,
        language: DisplayLanguage
    ) -> String? {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return nil }
        let whole = Int64(min(seconds, 9e15))
        if whole < 60 {
            return Duration.seconds(whole).formatted(.units(allowed: [.seconds], width: width).locale(language.locale))
        }
        // Whole minutes, rounded down like the clock: 1 h 5 min 50 s reads "1 hr, 5 min".
        return Duration.seconds(whole - whole % 60)
            .formatted(.units(allowed: [.hours, .minutes], width: width).locale(language.locale))
    }
}
