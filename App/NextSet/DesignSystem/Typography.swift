import SwiftUI

/// The type scale (docs/DESIGN.md section 2). Only Dynamic Type text styles are used, so every text grows
/// with the user's setting. Numbers use the rounded design with monospaced digits.
extension Font {
    /// Weight and reps in the set editor, the 7-day average on the Body tab: large title, rounded, bold.
    static var numberXL: Font {
        .system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()
    }

    /// Weight and reps in a set row, values of stat tiles: title 2, rounded, semibold.
    static var numberL: Font {
        .system(.title2, design: .rounded, weight: .semibold).monospacedDigit()
    }

    /// A number inside running text or a compact badge: body size, rounded, medium.
    static var numberBody: Font {
        .system(.body, design: .rounded, weight: .medium).monospacedDigit()
    }
}

/// Keeps numbers readable inside right-to-left text (docs/DESIGN.md section 5).
///
/// A number with a unit ("42.5 kg × 12") must read left to right as one unit, also in a Hebrew sentence.
/// Wrap such a fragment with ``isolate(_:)`` before it is shown or interpolated into a localized string.
enum LTR {
    /// Unicode LEFT-TO-RIGHT ISOLATE.
    static let start = "\u{2066}"
    /// Unicode POP DIRECTIONAL ISOLATE.
    static let end = "\u{2069}"

    /// `text` wrapped in a left-to-right isolate: it keeps its order whatever surrounds it.
    static func isolate(_ text: String) -> String {
        start + text + end
    }

    /// Number and unit, or weight and reps, as one piece in the order of its language: "45 kg × 11" from the left, and
    /// "45 ק״ג × 11" from the right, as the Hebrew unit is read.
    static func measure(_ text: String, in language: DisplayLanguage = .app) -> String {
        let isHebrew = language == .hebrew || (language == .app && Bundle.main.preferredLocalizations.first == "he")
        return (isHebrew ? "\u{2067}" : start) + text + end
    }
}

extension View {
    /// Keeps a row of number views in left-to-right order in every language.
    ///
    /// ``LTR/isolate(_:)`` protects one string. When "42.5 kg × 12" is built from several views (a
    /// ``WeightText`` next to a `Text` with the reps), a right-to-left layout would put the views in
    /// reverse order. Apply this to the row that holds them:
    ///
    /// ```swift
    /// HStack {
    ///     WeightText(kilograms: set.weightKg)
    ///     Text(verbatim: LTR.isolate("× \(set.reps)"))
    /// }
    /// .numbersLeftToRight()
    /// ```
    func numbersLeftToRight() -> some View {
        environment(\.layoutDirection, .leftToRight)
    }

    /// Aligns what the user typed in a text field with the side the screen starts on.
    ///
    /// By default a field follows the direction of its text: in Hebrew, an English exercise name would
    /// jump to the left edge while everything around it starts on the right. For fields that hold names
    /// and notes; number fields next to a unit use ``numbersLeftToRight()``.
    func typedTextFollowsLayout() -> some View {
        multilineTextAlignment(strategy: .layoutBased)
    }

    /// Keeps the symbol of a round button inside its circle, which has a fixed size: the symbol stops
    /// growing at the largest standard text size.
    func roundButtonSymbol() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
