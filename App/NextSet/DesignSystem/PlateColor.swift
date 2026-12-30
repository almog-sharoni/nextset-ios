import LiftCore
import SwiftUI

/// The colour of a weight plate: the identity of a workout day (docs/SPEC.md "Design").
///
/// A plate colour is stored as a hex string (`PlanDayRecord.colorHex`, `WorkoutRecord.colorHex`).
/// `PlateColor(hex:)` turns it into the fill colour and a text colour that is readable on it (``onFill``):
/// black on the yellow plate, white on red, blue and green.
///
/// A plate colour never carries a meaning alone: show it together with the workout's name (``PlateBadge``).
struct PlateColor: Hashable, Sendable {
    /// The colour as `#RRGGBB` in upper case.
    let hex: String
    /// Red component, 0…1 (sRGB).
    let redComponent: Double
    /// Green component, 0…1 (sRGB).
    let greenComponent: Double
    /// Blue component, 0…1 (sRGB).
    let blueComponent: Double

    /// Creates a plate colour from 8-bit sRGB components.
    init(red: UInt8, green: UInt8, blue: UInt8) {
        redComponent = Double(red) / 255
        greenComponent = Double(green) / 255
        blueComponent = Double(blue) / 255
        hex = "#" + [red, green, blue]
            .map { component in
                let text = String(component, radix: 16, uppercase: true)
                return component < 16 ? "0" + text : text
            }
            .joined()
    }

    /// Creates a plate colour from a hex string, or returns `nil` when the text is not a colour.
    ///
    /// Accepted: `#RRGGBB`, `RRGGBB`, `#RGB`, `RGB` and `#RRGGBBAA` / `RRGGBBAA` (the alpha is ignored),
    /// in any letter case, with surrounding white space.
    init?(validating hex: String) {
        guard let components = PlateColor.components(ofHex: hex) else { return nil }
        self.init(red: components.red, green: components.green, blue: components.blue)
    }

    /// Creates a plate colour from a stored hex string. Text that is not a colour (an empty string from a
    /// workout without a plan day, a damaged value) gives ``neutral``, so a screen never fails on it.
    init(hex: String) {
        self = PlateColor(validating: hex) ?? .neutral
    }

    // MARK: Colours

    /// The colour of the plate itself: backgrounds of headers and badges, dots and bars.
    var fill: Color {
        Color(.sRGB, red: redComponent, green: greenComponent, blue: blueComponent, opacity: 1)
    }

    /// The colour of text and symbols drawn on ``fill``: black or white, whichever contrasts more
    /// (WCAG contrast ratio). Black on yellow `#F4B400`, white on red, blue and green.
    var onFill: Color {
        prefersDarkForeground ? .black : .white
    }

    /// `true` when black text is more readable on the plate than white text.
    var prefersDarkForeground: Bool {
        contrastRatio(withLuminance: 0) >= contrastRatio(withLuminance: 1)
    }

    /// The WCAG 2 relative luminance of the colour: 0 (black) … 1 (white).
    var relativeLuminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(redComponent) + 0.7152 * linear(greenComponent) + 0.0722 * linear(blueComponent)
    }

    /// The WCAG 2 contrast ratio (1…21) between this colour and a colour of the given relative luminance.
    func contrastRatio(withLuminance other: Double) -> Double {
        let lighter = max(relativeLuminance, other)
        let darker = min(relativeLuminance, other)
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// The contrast ratio between ``fill`` and ``onFill``. At least 4.5 for every colour of ``palette``.
    var onFillContrastRatio: Double {
        max(contrastRatio(withLuminance: 0), contrastRatio(withLuminance: 1))
    }

    // MARK: The spec's colours

    /// Upper A: red `#C8202F`.
    static let red = PlateColor(hex: SeedData.PlateColorHex.red)
    /// Lower A: blue `#1550C0`.
    static let blue = PlateColor(hex: SeedData.PlateColorHex.blue)
    /// Upper B: yellow `#F4B400`.
    static let yellow = PlateColor(hex: SeedData.PlateColorHex.yellow)
    /// Lower B: green `#0B7A3E`.
    static let green = PlateColor(hex: SeedData.PlateColorHex.green)

    /// The colour used when a stored value is not a colour: slate `#495057`.
    static let neutral = PlateColor(red: 0x49, green: 0x50, blue: 0x57)

    /// The four colours of the example plan, in the order of its days.
    static let specColors: [PlateColor] = [.red, .blue, .yellow, .green]

    /// The colours offered for a workout day, in LiftCore's order (`SeedData.defaultPlateColors`):
    /// the four spec colours first, then six more.
    static let palette: [PlateColor] = SeedData.defaultPlateColors.map { PlateColor(hex: $0) }

    // MARK: Parsing

    /// The 8-bit components of a hex colour, or `nil` when `text` is not one. See ``init(validating:)``
    /// for the accepted forms.
    static func components(ofHex text: String) -> (red: UInt8, green: UInt8, blue: UInt8)? {
        var digits = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if digits.hasPrefix("#") {
            digits = digits.dropFirst()
        }
        var values: [UInt8] = []
        for character in digits {
            guard character.isASCII, let value = character.hexDigitValue else { return nil }
            values.append(UInt8(value))
        }
        switch values.count {
        case 3:
            return (values[0] * 17, values[1] * 17, values[2] * 17)
        case 6, 8:
            return (values[0] * 16 + values[1], values[2] * 16 + values[3], values[4] * 16 + values[5])
        default:
            return nil
        }
    }
}
