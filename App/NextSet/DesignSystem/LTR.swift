import SwiftUI

/// Keeps numbers readable inside right-to-left text (docs/DESIGN.md section 5).
///
/// A number with a unit ("42.5 kg × 12") must read left to right as one unit, also in a Hebrew sentence.
/// Wrap such a fragment with ``isolate(_:)`` before it is shown or interpolated into a localized string.
enum LTR {
    /// Unicode LEFT-TO-RIGHT ISOLATE.
    static let start = "\u{2066}"
    /// Unicode POP DIRECTIONAL ISOLATE.
    static let end = "\u{2069}"

    /// Unicode RIGHT-TO-LEFT ISOLATE.
    static let rightToLeftStart = "\u{2067}"

    /// `text` wrapped in a left-to-right isolate: it keeps its order whatever surrounds it.
    static func isolate(_ text: String) -> String {
        start + text + end
    }

    /// Number and unit, or weight and reps, as one piece in the order of its language: "45 kg × 11" from the left, and
    /// "45 ק״ג × 11" from the right, as the Hebrew unit is read.
    static func measure(_ text: String, in language: DisplayLanguage = .app) -> String {
        (readsFromTheRight(language) ? rightToLeftStart : start) + text + end
    }

    /// A number and its unit: "−0.4 kg", "77–79 kg", "−0.4 ק״ג". The number keeps its own order, so that a sign or the
    /// dash of a range never jumps to the other side.
    static func measure(_ number: String, unit: String, in language: DisplayLanguage = .app) -> String {
        readsFromTheRight(language)
            ? rightToLeftStart + isolate(number) + "\u{00A0}" + unit + end
            : isolate("\(number) \(unit)")
    }

    private static func readsFromTheRight(_ language: DisplayLanguage) -> Bool {
        language == .hebrew || (language == .app && Bundle.main.preferredLocalizations.first == "he")
    }
}

extension View {
    /// Keeps a row of number views in left-to-right order in every language.
    ///
    /// ``LTR/isolate(_:)`` protects one string. A number that is
    /// built from several views, and a field that numbers are typed in, would turn round in a right-to-left
    /// layout: apply this to the view that holds them.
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
