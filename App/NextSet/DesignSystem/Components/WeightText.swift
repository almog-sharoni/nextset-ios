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
        return LTR.isolate("\(number(kilograms: kilograms, in: unit, purpose: purpose)) \(unit.symbol)")
    }

    /// What VoiceOver says for a weight: "42.5 kilograms", "93.5 pounds", or "Weight not recorded".
    static func spoken(kilograms: Double?, in unit: WeightUnit, purpose: WeightPurpose = .load) -> String {
        guard kilograms != nil else {
            return String(localized: "Weight not recorded", comment: "VoiceOver: a weight that is unknown")
        }
        let value = number(kilograms: kilograms, in: unit, purpose: purpose)
        switch unit {
        case .kg:
            return String(localized: "\(value) kilograms", comment: "VoiceOver: a weight in kg; the placeholder is the number")
        case .lb:
            return String(localized: "\(value) pounds", comment: "VoiceOver: a weight in lb; the placeholder is the number")
        }
    }
}

extension WeightUnit {
    /// The unit as written next to a number: `kg` or `lb`. The same in every language (docs/DESIGN.md
    /// section 5: numbers with units read left to right, also in Hebrew).
    var symbol: String {
        switch self {
        case .kg: "kg"
        case .lb: "lb"
        }
    }

    /// The unit's name for settings and pickers: "Kilograms (kg)", "Pounds (lb)".
    /// The unit as it is read on the new screens: "kg", in Hebrew "ק״ג". ``symbol`` stays for files and old screens.
    func shortName(in language: DisplayLanguage = .app) -> String {
        switch self {
        case .kg: String(localized: "kg", bundle: language.bundle, comment: "Unit after a weight, short: kilograms")
        case .lb: String(localized: "lb", bundle: language.bundle, comment: "Unit after a weight, short: pounds")
        }
    }

    var localizedName: LocalizedStringResource {
        switch self {
        case .kg: LocalizedStringResource("Kilograms (kg)", comment: "Weight unit in settings and onboarding")
        case .lb: LocalizedStringResource("Pounds (lb)", comment: "Weight unit in settings and onboarding")
        }
    }
}

/// A weight with its unit, always laid out left to right ("42.5 kg"), in the unit chosen in the settings
/// (docs/DESIGN.md section 2).
///
/// The value is given in kg, as stored. The view converts it for display with LiftCore's rounding
/// (`Units.displayValue`) and reads the unit from the `SharedSettings` in the environment; pass `unit`
/// to override it. A weight that is not known is shown as "–" without a unit, never as 0.
///
/// ```swift
/// WeightText(kilograms: set.weightKg, style: .large)
/// ```
struct WeightText: View {
    /// The size of the number.
    enum Style: Sendable {
        /// `Font.numberXL`: the set editor, the Body tab's average.
        case extraLarge
        /// `Font.numberL`: set rows.
        case large
        /// Body size: inside lists and cards.
        case body
    }

    private let kilograms: Double?
    private let purpose: WeightPurpose
    private let style: Style
    private let unitOverride: WeightUnit?

    @Environment(SharedSettings.self) private var settings: SharedSettings?

    /// Creates a weight text.
    /// - Parameters:
    ///   - kilograms: The stored weight in kg; `nil` when it was not recorded.
    ///   - purpose: A load (default) or a body weight; decides the rounding in lb.
    ///   - style: The size of the number; `.body` by default.
    ///   - unit: The display unit; `nil` (default) takes the unit from the settings.
    init(kilograms: Double?, purpose: WeightPurpose = .load, style: Style = .body, unit: WeightUnit? = nil) {
        self.kilograms = kilograms
        self.purpose = purpose
        self.style = style
        unitOverride = unit
    }

    /// The unit the weight is shown in: the override, else the setting, else kg.
    private var unit: WeightUnit {
        unitOverride ?? settings?.weightUnit ?? .kg
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
            Text(verbatim: WeightFormat.number(kilograms: kilograms, in: unit, purpose: purpose))
                .font(numberFont)
                .foregroundStyle(.primary)
            if kilograms != nil {
                Text(verbatim: unit.symbol)
                    .font(unitFont)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: WeightFormat.spoken(kilograms: kilograms, in: unit, purpose: purpose)))
    }

    private var numberFont: Font {
        switch style {
        case .extraLarge: .numberXL
        case .large: .numberL
        case .body: .numberBody
        }
    }

    private var unitFont: Font {
        switch style {
        case .extraLarge: .title3
        case .large: .subheadline
        case .body: .footnote
        }
    }
}

#Preview("Weight text") {
    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
        WeightText(kilograms: 42.5, style: .extraLarge)
        WeightText(kilograms: 42.5, style: .large, unit: .lb)
        WeightText(kilograms: 84.35, purpose: .body)
        WeightText(kilograms: nil, style: .large)
    }
    .padding()
}

#Preview("Weight text, Hebrew") {
    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
        WeightText(kilograms: 42.5, style: .extraLarge)
        WeightText(kilograms: nil, style: .large)
    }
    .padding()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
