import Foundation

/// Locale-independent text helpers for numbers that must look the same in Hebrew and English.
///
/// Everything here uses Western digits, `.` as the decimal separator and no grouping separator. Unit
/// names ("kg", "lb") and any surrounding words are **not** added: they are localized by the app.
public enum Formatting {
    /// The placeholder for a value that is not known: an en dash (ARCHITECTURE: unknown values are
    /// shown blank, "–", never as 0).
    public static let blank = "\u{2013}"

    /// The en dash between the two ends of a range, as in `"10–12"`.
    public static let rangeSeparator = "\u{2013}"

    /// The multiplication sign between weight and reps, as in `"40 × 12"`.
    public static let timesSign = "\u{00D7}"

    // MARK: Numbers and weights

    /// A number without trailing zeros and with at most `maxDecimals` decimals: `40` → `"40"`,
    /// `42.5` → `"42.5"`, `1.25` → `"1.25"`, `93.696` → `"93.7"` (rounded half away from zero).
    /// - Parameters:
    ///   - value: The number. A value that is not finite gives ``blank``.
    ///   - maxDecimals: The most decimals to show, 0…6; 2 by default.
    public static func number(_ value: Double, maxDecimals: Int = 2) -> String {
        guard value.isFinite else { return blank }
        let decimals = min(max(maxDecimals, 0), 6)
        var scale = 1.0
        for _ in 0..<decimals { scale *= 10 }
        let scaled = (abs(value) * scale).rounded(.toNearestOrAwayFromZero)
        // Far beyond any weight; fall back to Swift's own (also locale-independent) description.
        guard scaled < 9_000_000_000_000_000 else { return String(value) }
        let units = Int64(scaled)
        let divisor = Int64(scale)
        var text = String(units / divisor)
        let fraction = units % divisor
        if fraction != 0 {
            var digits = String(fraction)
            digits = String(repeating: "0", count: decimals - digits.count) + digits
            while digits.last == "0" { digits.removeLast() }
            text += "." + digits
        }
        return value < 0 && units != 0 ? "-" + text : text
    }

    /// A weight that is already in its display unit, without trailing zeros and with at most two
    /// decimals: `"42.5"`, `"40"`, `"1.25"`.
    /// - Parameter value: The weight in the unit it is shown in.
    public static func weight(_ value: Double) -> String {
        number(value, maxDecimals: 2)
    }

    /// A stored weight as text in the display unit: converted and rounded by
    /// ``Units/displayValue(kilograms:in:purpose:)``, then written without trailing zeros.
    /// `weight(kilograms: 42.5, in: .lb)` is `"93.5"`.
    /// - Parameters:
    ///   - kilograms: The stored weight in kg; `nil` (not recorded) gives ``blank``.
    ///   - unit: The display unit.
    ///   - purpose: A load (default) or a body weight.
    public static func weight(
        kilograms: Double?,
        in unit: WeightUnit,
        purpose: WeightPurpose = .load
    ) -> String {
        guard let kilograms else { return blank }
        return weight(Units.displayValue(kilograms: kilograms, in: unit, purpose: purpose))
    }

    // MARK: Duration

    /// A duration as `m:ss` below one hour and `h:mm:ss` from one hour: `"0:09"`, `"5:07"`,
    /// `"59:59"`, `"1:05:30"`. Fractions of a second are dropped; a negative or non-finite duration
    /// is shown as `"0:00"`.
    /// - Parameter seconds: The duration in seconds.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = seconds.isFinite && seconds > 0 ? Int64(min(seconds, 9e15)) : 0
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return "\(hours):\(twoDigits(minutes)):\(twoDigits(secs))"
        }
        return "\(minutes):\(twoDigits(secs))"
    }

    private static func twoDigits(_ value: Int64) -> String {
        value < 10 ? "0\(value)" : String(value)
    }

    // MARK: Reps

    /// A rep range with an en dash: `"10–12"`. Equal ends give one number (`"12"`), and ends given
    /// the wrong way round are swapped.
    /// - Parameters:
    ///   - low: One end of the range.
    ///   - high: The other end.
    public static func repRange(_ low: Int, _ high: Int) -> String {
        let lower = min(low, high)
        let upper = max(low, high)
        return lower == upper ? String(lower) : "\(lower)\(rangeSeparator)\(upper)"
    }

    /// A rep range of which either end may be unknown (as in ``Suggestion/repsLow`` and
    /// ``Suggestion/repsHigh``): both known → `"10–12"`, one known → that number, none → ``blank``.
    /// - Parameters:
    ///   - low: The lower end, if known.
    ///   - high: The upper end, if known.
    public static func repRange(low: Int?, high: Int?) -> String {
        switch (low, high) {
        case let (low?, high?): return repRange(low, high)
        case let (value?, nil), let (nil, value?): return String(value)
        case (nil, nil): return blank
        }
    }

    // MARK: Last result

    /// The working sets of a last result in one short line, grouped by weight in the order they
    /// were done: `"40 × 12, 12, 11"`, or with two weights `"40 × 12, 12 · 37.5 × 10"`. A value
    /// that was not recorded is shown as ``blank``.
    /// - Parameters:
    ///   - result: The last result.
    ///   - unit: The display unit for the weights.
    ///   - unitSymbol: Written after every recorded weight (`"kg"` gives `"40 kg × 12, 12, 11"`);
    ///     `nil` (default) adds no unit. A weight that was not recorded never gets one.
    public static func lastResult(_ result: LastResult, in unit: WeightUnit, unitSymbol: String? = nil) -> String {
        var groups: [(weight: Double?, reps: [Int?])] = []
        for set in result.sets {
            if let last = groups.last, isSame(last.weight, set.weightKg) {
                groups[groups.count - 1].reps.append(set.reps)
            } else {
                groups.append((set.weightKg, [set.reps]))
            }
        }
        guard !groups.isEmpty else { return blank }
        return groups
            .map { group in
                let reps = group.reps.map { $0.map(String.init) ?? blank }.joined(separator: ", ")
                var load = weight(kilograms: group.weight, in: unit)
                if let unitSymbol, group.weight != nil {
                    load += " \(unitSymbol)"
                }
                return "\(load) \(timesSign) \(reps)"
            }
            .joined(separator: " \u{00B7} ")
    }

    private static func isSame(_ lhs: Double?, _ rhs: Double?) -> Bool {
        switch (lhs, rhs) {
        case let (lhs?, rhs?): return Units.isSameWeight(lhs, rhs)
        case (nil, nil): return true
        default: return false
        }
    }
}
