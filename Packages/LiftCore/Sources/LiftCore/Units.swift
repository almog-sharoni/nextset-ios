import Foundation

// MARK: - WeightPurpose

/// What a displayed weight measures. It decides how finely a converted value is rounded for display.
public enum WeightPurpose: String, CaseIterable, Hashable, Sendable {
    /// A weight that is lifted: a set's weight, a plate, a suggestion.
    case load
    /// A body weight (``MeasurementKind/weight``).
    case body
}

// MARK: - Units

/// Weight unit conversion and rounding.
///
/// Weights are **stored in kg** and converted only for display (SPEC, "Data model"). The rules:
///
/// - kg ↔ lb uses the exact legal factor ``kilogramsPerPound`` (0.45359237).
/// - A value in kg is shown as logged, rounded only to 0.01 kg (which removes floating-point noise
///   but keeps 1.25 kg plates and body weights such as 84.35).
/// - A value shown in lb is rounded to the nearest 0.5 lb for loads and to 0.1 lb for body weight.
/// - What the user types in lb is converted to kg **without** rounding, so the same number comes
///   back when it is shown again (``kilograms(fromDisplayValue:in:)`` → ``displayValue(kilograms:in:purpose:)``).
///
/// The app must never write a displayed value back to storage unless the user edited it: 42.5 kg is
/// shown as 93.5 lb, and 93.5 lb is 42.41 kg.
public enum Units {
    /// The exact number of kilograms in one avoirdupois pound (international definition of 1959).
    public static let kilogramsPerPound: Double = 0.45359237

    /// Two weights in kg closer than this are the same weight. Half a gram: far below anything a
    /// gym can load, far above the noise of converting lb entries to kg and back.
    public static let weightToleranceKg: Double = 0.0005

    // MARK: Conversion

    /// Converts kilograms to pounds with the exact factor. No rounding.
    /// - Parameter kilograms: A weight in kg.
    /// - Returns: The same weight in lb.
    public static func pounds(fromKilograms kilograms: Double) -> Double {
        kilograms / kilogramsPerPound
    }

    /// Converts pounds to kilograms with the exact factor. No rounding.
    /// - Parameter pounds: A weight in lb.
    /// - Returns: The same weight in kg.
    public static func kilograms(fromPounds pounds: Double) -> Double {
        pounds * kilogramsPerPound
    }

    /// Converts a weight between two units with the exact factor. No rounding; converting to the
    /// same unit returns the value unchanged.
    /// - Parameters:
    ///   - value: The weight in `source` units.
    ///   - source: The unit `value` is in.
    ///   - target: The unit to convert to.
    public static func convert(_ value: Double, from source: WeightUnit, to target: WeightUnit) -> Double {
        switch (source, target) {
        case (.kg, .kg), (.lb, .lb): return value
        case (.kg, .lb): return pounds(fromKilograms: value)
        case (.lb, .kg): return kilograms(fromPounds: value)
        }
    }

    // MARK: Comparing

    /// `true` when two weights in kg are the same within ``weightToleranceKg``.
    public static func isSameWeight(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) < weightToleranceKg
    }

    /// A stable key for grouping equal weights: the weight in whole grams. Weights that are the
    /// same for the lifter (40 and 40.0000001) get the same key.
    /// - Parameter kilograms: A weight in kg.
    public static func gramKey(_ kilograms: Double) -> Int {
        guard kilograms.isFinite else { return 0 }
        return Int((kilograms * 1000).rounded())
    }

    // MARK: Rounding to a step

    /// The direction used by ``round(_:toStep:direction:)``.
    public enum RoundingDirection: String, CaseIterable, Hashable, Sendable {
        /// To the nearest multiple; a value exactly half-way goes away from zero.
        case nearest
        /// To the multiple at or below the value.
        case down
        /// To the multiple at or above the value.
        case up
    }

    /// Rounds a value to a multiple of `step`.
    ///
    /// A value that already is a multiple of the step (within floating-point noise) is returned as
    /// that multiple in every direction, so `round(0.3, toStep: 0.1, direction: .down)` is `0.3`
    /// and not `0.2`. The result is cleaned of binary noise (`0.1 × 3` gives `0.3`).
    ///
    /// - Parameters:
    ///   - value: The value to round.
    ///   - step: The grid spacing. When it is not a positive finite number, `value` is returned
    ///     unchanged.
    ///   - direction: Nearest (default), down or up.
    /// - Returns: The multiple of `step` chosen by `direction`.
    public static func round(
        _ value: Double,
        toStep step: Double,
        direction: RoundingDirection = .nearest
    ) -> Double {
        guard value.isFinite, step.isFinite, step > 0 else { return value }
        let quotient = value / step
        let nearest = quotient.rounded(.toNearestOrAwayFromZero)
        let steps: Double
        if abs(quotient - nearest) < 1e-9 {
            steps = nearest
        } else {
            switch direction {
            case .nearest: steps = nearest
            case .down: steps = quotient.rounded(.down)
            case .up: steps = quotient.rounded(.up)
            }
        }
        return removingNoise(steps * step)
    }

    /// Removes binary floating-point noise by rounding to a millionth (one milligram for kg).
    /// `40 + 2.5` stays `42.5`; `0.1 + 0.2` becomes `0.3`.
    /// - Parameter value: Any number. A value that is not finite, or too large to be scaled to
    ///   millionths, is returned unchanged: the result of a finite input is always finite.
    public static func removingNoise(_ value: Double) -> Double {
        guard value.isFinite else { return value }
        let scaled = value * 1_000_000
        guard scaled.isFinite else { return value }
        let cleaned = scaled.rounded() / 1_000_000
        return cleaned == 0 ? 0 : cleaned // never "-0"
    }

    // MARK: Display

    /// The grid a weight is rounded to when shown in `unit`.
    ///
    /// | | kg | lb |
    /// |---|---|---|
    /// | ``WeightPurpose/load`` | 0.01 | 0.5 |
    /// | ``WeightPurpose/body`` | 0.01 | 0.1 |
    ///
    /// - Parameters:
    ///   - unit: The display unit.
    ///   - purpose: A load (default) or a body weight.
    public static func displayIncrement(for unit: WeightUnit, purpose: WeightPurpose = .load) -> Double {
        switch (unit, purpose) {
        case (.kg, _): return 0.01
        case (.lb, .load): return 0.5
        case (.lb, .body): return 0.1
        }
    }

    /// The number to show for a stored weight: converted to `unit` and rounded to
    /// ``displayIncrement(for:purpose:)``.
    /// - Parameters:
    ///   - kilograms: The stored weight in kg.
    ///   - unit: The display unit.
    ///   - purpose: A load (default) or a body weight.
    /// - Returns: The value to display, in `unit`.
    public static func displayValue(
        kilograms: Double,
        in unit: WeightUnit,
        purpose: WeightPurpose = .load
    ) -> Double {
        round(
            convert(kilograms, from: .kg, to: unit),
            toStep: displayIncrement(for: unit, purpose: purpose)
        )
    }

    /// The weight to store for a number the user typed in `unit`. The conversion is exact and
    /// nothing is rounded, so the typed number is what ``displayValue(kilograms:in:purpose:)``
    /// shows again.
    /// - Parameters:
    ///   - value: The number as typed, in `unit`.
    ///   - unit: The unit the user works in.
    /// - Returns: The weight in kg.
    public static func kilograms(fromDisplayValue value: Double, in unit: WeightUnit) -> Double {
        convert(value, from: unit, to: .kg)
    }
}
