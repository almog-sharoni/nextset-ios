import Foundation

/// The one rule for "one weight step" in the unit the lifter sees: the − and + buttons, the suggested
/// increases and every "weight step" label read it.
public enum WeightSteps {
    /// The step used when an exercise has none (0 or less): 2.5 kg.
    public static let fallbackStepKg = 2.5

    /// One step as a number in the display unit.
    ///
    /// In kg it is the exercise's own step. In lb a step that was typed in pounds (a multiple of
    /// 0.5 lb) stays as typed; a step defined in kg becomes the plate pair that stands for it in a
    /// gym with pound plates: twice the number, rounded to half a pound (2.5 kg → 5 lb,
    /// 1.25 kg → 2.5 lb, 5 kg → 10 lb, 1 kg → 2 lb), never less than 0.5 lb.
    public static func displayStep(stepKg: Double, unit: WeightUnit) -> Double {
        let base = stepKg.isFinite && stepKg > 0 ? stepKg : fallbackStepKg
        switch unit {
        case .kg:
            return Units.removingNoise(base)
        case .lb:
            let pounds = Units.pounds(fromKilograms: base)
            let clean = Units.round(pounds, toStep: 0.5)
            if clean > 0, abs(pounds - clean) < 0.001 { return clean }
            return max(0.5, Units.round(base * 2, toStep: 0.5))
        }
    }

    /// The same step in kg, for arithmetic on stored weights. In kg, and for a step that is not a
    /// positive number (no step can be taken), the value is returned as it is.
    public static func stepKg(_ stepKg: Double, unit: WeightUnit) -> Double {
        guard unit == .lb, stepKg.isFinite, stepKg > 0 else { return stepKg }
        return Units.kilograms(fromPounds: displayStep(stepKg: stepKg, unit: unit))
    }
}
