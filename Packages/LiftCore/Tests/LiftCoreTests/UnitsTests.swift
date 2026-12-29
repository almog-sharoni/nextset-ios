import Foundation
import Testing
@testable import LiftCore

@Suite("Units")
struct UnitsTests {
    // MARK: Conversion

    @Test func theFactorIsTheExactLegalDefinition() {
        #expect(Units.kilogramsPerPound == 0.45359237)
        #expect(Units.kilograms(fromPounds: 1) == 0.45359237)
        #expect(abs(Units.kilograms(fromPounds: 100) - 45.359237) < 1e-12)
        #expect(Units.kilograms(fromPounds: 0) == 0)
    }

    @Test func kilogramsToPounds() {
        #expect(abs(Units.pounds(fromKilograms: 1) - 2.2046226218487757) < 1e-12)
        #expect(abs(Units.pounds(fromKilograms: 45.359237) - 100) < 1e-12)
        #expect(abs(Units.pounds(fromKilograms: 100) - 220.46226218487757) < 1e-10)
        #expect(Units.pounds(fromKilograms: 0) == 0)
    }

    @Test func convertBetweenUnits() {
        #expect(Units.convert(42.5, from: .kg, to: .kg) == 42.5)
        #expect(Units.convert(93.5, from: .lb, to: .lb) == 93.5)
        #expect(abs(Units.convert(10, from: .lb, to: .kg) - 4.5359237) < 1e-12)
        #expect(abs(Units.convert(4.5359237, from: .kg, to: .lb) - 10) < 1e-12)
    }

    @Test func conversionRoundTripIsStableToWellBelowAGram() {
        for step in 0...2000 {
            let kilograms = Double(step) * 0.25
            let back = Units.kilograms(fromPounds: Units.pounds(fromKilograms: kilograms))
            #expect(abs(back - kilograms) < 1e-9)
            let pounds = Double(step) * 0.5
            let backPounds = Units.pounds(fromKilograms: Units.kilograms(fromPounds: pounds))
            #expect(abs(backPounds - pounds) < 1e-9)
        }
    }

    // MARK: Display

    @Test func displayIncrements() {
        #expect(Units.displayIncrement(for: .kg) == 0.01)
        #expect(Units.displayIncrement(for: .lb) == 0.5)
        #expect(Units.displayIncrement(for: .kg, purpose: .load) == 0.01)
        #expect(Units.displayIncrement(for: .lb, purpose: .load) == 0.5)
        #expect(Units.displayIncrement(for: .kg, purpose: .body) == 0.01)
        #expect(Units.displayIncrement(for: .lb, purpose: .body) == 0.1)
    }

    @Test(arguments: [40.0, 42.5, 1.25, 0.5, 84.35, 7.0, 0.0, 127.75, 33.33])
    func kilogramsAreDisplayedAsLogged(value: Double) {
        #expect(Units.displayValue(kilograms: value, in: .kg) == value)
        #expect(Units.displayValue(kilograms: value, in: .kg, purpose: .body) == value)
    }

    @Test func kilogramDisplayRemovesFloatingPointNoiseOnly() {
        #expect(Units.displayValue(kilograms: 0.1 + 0.2, in: .kg) == 0.3)
        #expect(Units.displayValue(kilograms: 42.499999999, in: .kg) == 42.5)
        #expect(Units.displayValue(kilograms: 42.504, in: .kg) == 42.5)
        #expect(Units.displayValue(kilograms: 42.506, in: .kg) == 42.51)
    }

    @Test(arguments: [(42.5, 93.5), (40.0, 88.0), (100.0, 220.5), (20.0, 44.0), (2.5, 5.5), (1.0, 2.0),
                      (0.0, 0.0), (45.359237, 100.0), (60.0, 132.5)])
    func loadsInPoundsAreRoundedToHalfAPound(kilograms: Double, expected: Double) {
        #expect(Units.displayValue(kilograms: kilograms, in: .lb) == expected)
    }

    @Test(arguments: [(84.35, 186.0), (85.0, 187.4), (70.0, 154.3), (90.7, 200.0)])
    func bodyWeightInPoundsIsRoundedToATenth(kilograms: Double, expected: Double) {
        #expect(Units.displayValue(kilograms: kilograms, in: .lb, purpose: .body) == expected)
    }

    @Test func whatIsTypedInPoundsComesBackUnchanged() {
        // Every half pound up to 600 lb: typed -> stored in kg -> shown again.
        for step in 0...1200 {
            let typed = Double(step) * 0.5
            let stored = Units.kilograms(fromDisplayValue: typed, in: .lb)
            #expect(Units.displayValue(kilograms: stored, in: .lb) == typed)
        }
    }

    @Test func aBodyWeightTypedInPoundsComesBackUnchanged() {
        for step in 800...3500 {
            let typed = Double(step) / 10
            let stored = Units.kilograms(fromDisplayValue: typed, in: .lb)
            #expect(Units.displayValue(kilograms: stored, in: .lb, purpose: .body) == typed)
        }
    }

    @Test func whatIsTypedInKilogramsIsStoredExactly() {
        for value in [40.0, 42.5, 1.25, 84.35, 0.1] {
            #expect(Units.kilograms(fromDisplayValue: value, in: .kg) == value)
        }
        #expect(Units.kilograms(fromDisplayValue: 95, in: .lb) == 95 * 0.45359237)
    }

    @Test func displayIsStableAfterTheFirstRoundTrip() {
        // kg -> lb display -> kg -> lb display gives the same lb value again (no drift).
        for step in 0...800 {
            let kilograms = Double(step) * 0.25
            for purpose in WeightPurpose.allCases {
                let shown = Units.displayValue(kilograms: kilograms, in: .lb, purpose: purpose)
                let stored = Units.kilograms(fromDisplayValue: shown, in: .lb)
                #expect(Units.displayValue(kilograms: stored, in: .lb, purpose: purpose) == shown)
            }
        }
    }

    // MARK: Rounding to a step

    @Test(arguments: [(41.0, 2.5, 40.0), (41.3, 2.5, 42.5), (43.75, 2.5, 45.0), (42.5, 2.5, 42.5),
                      (7.0, 5.0, 5.0), (7.5, 5.0, 10.0), (0.0, 2.5, 0.0), (1.1, 1.0, 1.0),
                      (93.696, 0.5, 93.5), (93.75, 0.5, 94.0), (-1.3, 0.5, -1.5), (-1.25, 0.5, -1.5)])
    func roundToNearestStep(value: Double, step: Double, expected: Double) {
        #expect(Units.round(value, toStep: step) == expected)
        #expect(Units.round(value, toStep: step, direction: .nearest) == expected)
    }

    @Test(arguments: [(41.0, 2.5, 40.0), (42.49, 2.5, 40.0), (42.5, 2.5, 42.5), (36.0, 5.0, 35.0),
                      (0.3, 0.1, 0.3), (0.35, 0.1, 0.3), (4.9, 5.0, 0.0), (-0.1, 1.0, -1.0)])
    func roundDownToStep(value: Double, step: Double, expected: Double) {
        #expect(Units.round(value, toStep: step, direction: .down) == expected)
    }

    @Test(arguments: [(41.0, 2.5, 42.5), (40.01, 2.5, 42.5), (42.5, 2.5, 42.5), (36.0, 5.0, 40.0),
                      (0.3, 0.1, 0.3), (0.31, 0.1, 0.4), (0.1, 5.0, 5.0), (-0.1, 1.0, 0.0)])
    func roundUpToStep(value: Double, step: Double, expected: Double) {
        #expect(Units.round(value, toStep: step, direction: .up) == expected)
    }

    @Test func aValueOnTheGridStaysInEveryDirection() {
        for direction in Units.RoundingDirection.allCases {
            for multiple in 0...400 {
                let value = Double(multiple) * 0.1 // carries binary noise, e.g. 0.30000000000000004
                let rounded = Units.round(value, toStep: 0.1, direction: direction)
                #expect(abs(rounded - value) < 1e-9)
                #expect(Formatting.number(rounded, maxDecimals: 6) == Formatting.number(value, maxDecimals: 1))
            }
        }
    }

    @Test(arguments: [0.0, -2.5, Double.nan, Double.infinity])
    func anUnusableStepLeavesTheValueUnchanged(step: Double) {
        #expect(Units.round(41.3, toStep: step) == 41.3)
        #expect(Units.round(41.3, toStep: step, direction: .down) == 41.3)
        #expect(Units.round(41.3, toStep: step, direction: .up) == 41.3)
    }

    @Test func aValueThatIsNotFiniteIsReturnedAsItIs() {
        #expect(Units.round(.infinity, toStep: 2.5) == .infinity)
        #expect(Units.round(.nan, toStep: 2.5).isNaN)
        #expect(Units.removingNoise(.nan).isNaN)
    }

    @Test func removingNoise() {
        #expect(Units.removingNoise(0.1 + 0.2) == 0.3)
        #expect(Units.removingNoise(40 + 2.5) == 42.5)
        #expect(Units.removingNoise(43.09127515) == 43.091275)
        #expect(Units.removingNoise(-0.0000001) == 0)
        #expect(Units.removingNoise(-0.0000001).sign == .plus)
    }

    // MARK: Comparing

    @Test func sameWeightWithinHalfAGram() {
        #expect(Units.weightToleranceKg == 0.0005)
        #expect(Units.isSameWeight(40, 40))
        #expect(Units.isSameWeight(40, 40.0004))
        #expect(Units.isSameWeight(40.0004, 40))
        #expect(!Units.isSameWeight(40, 40.001))
        #expect(!Units.isSameWeight(40, 41.25))
        #expect(!Units.isSameWeight(40, .nan))
        // A weight typed in lb and the "same" weight computed another way.
        #expect(Units.isSameWeight(Units.kilograms(fromPounds: 90), 90 * 0.45359237))
    }

    @Test func gramKeyGroupsEqualWeights() {
        #expect(Units.gramKey(40) == 40_000)
        #expect(Units.gramKey(40.0000001) == 40_000)
        #expect(Units.gramKey(39.9999999) == 40_000)
        #expect(Units.gramKey(42.5) == 42_500)
        #expect(Units.gramKey(1.25) == 1_250)
        #expect(Units.gramKey(0) == 0)
        #expect(Units.gramKey(.nan) == 0)
        #expect(Units.gramKey(40) != Units.gramKey(40.001))
    }

    @Test func typesAreSendable() {
        requireSendable(WeightPurpose.self)
        requireSendable(Units.RoundingDirection.self)
        #expect(WeightPurpose.allCases == [.load, .body])
        #expect(Units.RoundingDirection.allCases == [.nearest, .down, .up])
    }
}
