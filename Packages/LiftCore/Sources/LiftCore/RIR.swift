import Foundation

/// Reps in reserve (RIR): how many more reps the lifter could have done at the end of a set.
///
/// - Allowed values are ``minimum``…``maximum`` (0…4) in steps of ``step`` (0.5).
/// - `4` means "4 or more" and is shown as `"4+"`.
/// - A half value means "between": `2.5` is shown as `"2–3"` and `3.5` as `"3–4"` (with an en
///   dash). The half value is what is stored (SPEC, "Importing the web log").
/// - `nil` means the RIR was **not recorded**. It is shown as an empty string and is never turned
///   into `0`.
public enum RIR {
    /// The lowest RIR: nothing left, the set went to failure.
    public static let minimum: Double = 0
    /// The highest RIR that is stored. It means "4 or more".
    public static let maximum: Double = 4
    /// The distance between two allowed values.
    public static let step: Double = 0.5

    /// Every allowed value in ascending order: 0, 0.5, 1, … 4.
    public static let allowedValues: [Double] = [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4]

    /// The en dash used between the two numbers of a range.
    public static let rangeSeparator = "\u{2013}"

    // MARK: Validation

    /// `true` when `value` is one of ``allowedValues``.
    public static func isAllowed(_ value: Double) -> Bool {
        allowedValues.contains(value)
    }

    /// Brings any number onto the allowed grid: rounded to the nearest half (a quarter goes up) and
    /// clamped to 0…4. `nil` and values that are not finite stay `nil`: a missing RIR is never
    /// turned into a number.
    /// - Parameter value: A raw RIR, for example from an import.
    /// - Returns: The nearest allowed value, or `nil`.
    public static func normalized(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        let snapped = (value / step).rounded(.toNearestOrAwayFromZero) * step
        return snapped <= minimum ? minimum : min(maximum, snapped)
    }

    /// The allowed value one step above `value`, for a stepper. `nil` (not recorded) steps to `0`,
    /// and `4` stays `4`.
    public static func stepped(up value: Double?) -> Double {
        guard let current = normalized(value) else { return minimum }
        return min(maximum, current + step)
    }

    /// The allowed value one step below `value`, for a stepper. Stepping down from `0` or from
    /// `nil` gives `nil`: the RIR is cleared, not turned into `0`.
    public static func stepped(down value: Double?) -> Double? {
        guard let current = normalized(value), current > minimum else { return nil }
        return current - step
    }

    // MARK: Display

    /// The text for an RIR value.
    ///
    /// | value | text |
    /// |---|---|
    /// | `nil` | `""` |
    /// | 0, 1, 2, 3 | `"0"`, `"1"`, `"2"`, `"3"` |
    /// | 0.5, 1.5, 2.5, 3.5 | `"0–1"`, `"1–2"`, `"2–3"`, `"3–4"` |
    /// | 4 and above | `"4+"` |
    ///
    /// A value off the grid is shown as its ``normalized(_:)`` value. The text is locale
    /// independent (Western digits), so it can be used in both Hebrew and English layouts.
    /// - Parameter value: The stored RIR, or `nil` when it was not recorded.
    public static func display(_ value: Double?) -> String {
        guard let value = normalized(value) else { return "" }
        if value >= maximum { return "4+" }
        let lower = Int(value.rounded(.down))
        if value == Double(lower) { return String(lower) }
        return "\(lower)\(rangeSeparator)\(lower + 1)"
    }

    /// The texts of all allowed values in ascending order, for a picker:
    /// `["0", "0–1", "1", "1–2", "2", "2–3", "3", "3–4", "4+"]`.
    public static let displayTokens: [String] = allowedValues.map { display($0) }

    // MARK: Parsing

    /// The result of reading an RIR typed or picked by the user.
    public enum Parsed: Hashable, Sendable {
        /// Nothing was entered: the RIR is not recorded (`nil`), which is valid.
        case blank
        /// An allowed value.
        case value(Double)
        /// The text is not an RIR.
        case invalid

        /// The value to store: the number for ``value(_:)``, `nil` for ``blank`` and ``invalid``.
        public var value: Double? {
            if case let .value(number) = self { return number }
            return nil
        }
    }

    /// Reads an RIR from a user input token.
    ///
    /// Accepted (surrounding white space and invisible direction marks are ignored):
    /// - an empty text → ``Parsed/blank``;
    /// - a whole or half number from 0 to 4 with `.` or `,` as decimal separator: `"2"`, `"2.5"`,
    ///   `"2,5"`, `"3.0"`;
    /// - a whole or half number above 4, which means "4 or more": `"5"` → 4;
    /// - a number followed by a plus sign, if the number is 4 or more: `"4+"`, `"5 +"` → 4;
    /// - a range of two consecutive whole numbers from 0 to 4, written with a hyphen, an en dash,
    ///   an em dash or a minus sign: `"2-3"`, `"2–3"`, `"2 — 3"` → 2.5.
    ///
    /// Everything else is ``Parsed/invalid``: negative numbers, values off the half grid (`"2.3"`),
    /// ranges that are not one apart (`"1-3"`), a plus after a number below 4 (`"2+"`), words.
    /// - Parameter text: The token to read.
    public static func parse(_ text: String) -> Parsed {
        let visible = String(text.filter { !invisibleMarks.contains($0) })
        let words = visible.split(whereSeparator: \.isWhitespace)
        if words.isEmpty { return .blank }
        // White space may surround the numbers and the signs, but never splits a number ("2 3").
        for (word, next) in zip(words, words.dropFirst()) {
            if let last = word.last, let first = next.first, isDigit(last), isDigit(first) { return .invalid }
        }
        let token = words.joined()

        if token.hasSuffix("+") {
            guard let number = number(String(token.dropLast())), number >= maximum else { return .invalid }
            return .value(maximum)
        }

        if let dashIndex = token.firstIndex(where: { dashes.contains($0) }) {
            guard
                let lower = wholeNumber(String(token[..<dashIndex])),
                let upper = wholeNumber(String(token[token.index(after: dashIndex)...])),
                upper == lower + 1,
                Double(upper) <= maximum
            else { return .invalid }
            return .value(Double(lower) + step)
        }

        guard let number = number(token) else { return .invalid }
        return .value(min(maximum, number))
    }

    /// Reads an RIR like ``parse(_:)`` and returns the value to store: `nil` for a blank **and** for
    /// an invalid text. Use ``parse(_:)`` when the two must be told apart.
    public static func value(from text: String) -> Double? {
        parse(text).value
    }

    /// Direction marks and other invisible characters that a right-to-left text field may add.
    private static let invisibleMarks: Set<Character> = [
        "\u{200E}", "\u{200F}", "\u{202A}", "\u{202B}", "\u{202C}",
        "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}", "\u{FEFF}",
    ]

    /// Hyphen-minus, en dash, em dash, minus sign, hyphen and non-breaking hyphen.
    private static let dashes: Set<Character> = ["-", "\u{2013}", "\u{2014}", "\u{2212}", "\u{2010}", "\u{2011}"]

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isWholeNumber
    }

    /// A non-negative whole number written with ASCII digits only (at most three of them).
    private static func wholeNumber(_ text: String) -> Int? {
        guard !text.isEmpty, text.count <= 3, text.allSatisfy(isDigit) else { return nil }
        return Int(text)
    }

    /// A non-negative number on the half grid, written with ASCII digits and `.` or `,`.
    private static func number(_ text: String) -> Double? {
        let parts = text.split(omittingEmptySubsequences: false) { $0 == "." || $0 == "," }
        guard parts.count == 1 || parts.count == 2, let whole = wholeNumber(String(parts[0])) else { return nil }
        guard parts.count == 2 else { return Double(whole) }
        var fraction = parts[1]
        guard !fraction.isEmpty, fraction.count <= 3, fraction.allSatisfy(isDigit) else { return nil }
        while fraction.last == "0" { fraction.removeLast() }
        switch fraction {
        case "": return Double(whole)
        case "5": return Double(whole) + step
        default: return nil
        }
    }
}
