import LiftCore
import LiftData
import SwiftUI

/// Text helpers for weights. Weights are stored in kg and converted only for display (LiftCore `Units`).
enum WeightFormat {
    /// The number to show for a stored weight in `unit`, without the unit: `"42.5"`, `"93.5"`;
    /// `"–"` when the weight is not known.
    static func number(kilograms: Double?, in unit: WeightUnit, purpose: WeightPurpose = .load) -> String {
        Formatting.weight(kilograms: kilograms, in: unit, purpose: purpose)
    }

    /// Number and unit as one left-to-right fragment, safe to put into a Hebrew sentence:
    /// `"42.5 kg"`; `"–"` when the weight is not known.
    static func text(kilograms: Double?, in unit: WeightUnit, purpose: WeightPurpose = .load) -> String {
        guard kilograms != nil else { return Formatting.blank }
        return unit.measure(number(kilograms: kilograms, in: unit, purpose: purpose))
    }

    /// What VoiceOver says for a weight: "42.5 kilograms", "93.5 pounds", or "Weight not recorded".
    static func spoken(kilograms: Double?, in unit: WeightUnit, purpose: WeightPurpose = .load) -> String {
        guard kilograms != nil else {
            return String(localized: "Weight not recorded", bundle: .appLanguage, comment: "VoiceOver: a weight that is unknown")
        }
        let value = number(kilograms: kilograms, in: unit, purpose: purpose)
        switch unit {
        case .kg:
            return String(localized: "\(value) kilograms", bundle: .appLanguage, comment: "VoiceOver: a weight in kg; the placeholder is the number")
        case .lb:
            return String(localized: "\(value) pounds", bundle: .appLanguage, comment: "VoiceOver: a weight in lb; the placeholder is the number")
        }
    }
}

extension WeightUnit {
    /// The unit as written next to a number: "kg", in Hebrew "ק״ג".
    func shortName(in language: DisplayLanguage = .app) -> String {
        switch self {
        case .kg: String(localized: "kg", bundle: language.bundle, comment: "Unit after a weight, short: kilograms")
        case .lb: String(localized: "lb", bundle: language.bundle, comment: "Unit after a weight, short: pounds")
        }
    }

    /// A number with this unit as one piece: "42.5 kg", "42.5 ק״ג". See ``LTR/measure(_:unit:in:)``.
    func measure(_ number: String, in language: DisplayLanguage = .app) -> String {
        LTR.measure(number, unit: shortName(in: language), in: language)
    }

    /// The unit's name for settings and pickers: "Kilograms (kg)", "Pounds (lb)".
    var localizedName: LocalizedStringResource {
        switch self {
        case .kg: LocalizedStringResource("Kilograms (kg)", comment: "Weight unit in settings and onboarding")
        case .lb: LocalizedStringResource("Pounds (lb)", comment: "Weight unit in settings and onboarding")
        }
    }
}
