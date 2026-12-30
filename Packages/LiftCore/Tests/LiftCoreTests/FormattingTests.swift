import Foundation
import Testing
@testable import LiftCore

@Suite("Formatting")
struct FormattingTests {
    // MARK: Numbers and weights

    @Test(arguments: [(40.0, "40"), (42.5, "42.5"), (1.25, "1.25"), (0.0, "0"), (100.0, "100"), (7.1, "7.1"),
                      (93.696, "93.7"), (0.05, "0.05"), (0.5, "0.5"), (1000.0, "1000"), (12345.67, "12345.67"),
                      (2.0000001, "2"), (41.999, "42"), (0.004, "0"), (0.006, "0.01"), (42.125, "42.13"),
                      (42.10, "42.1"), (10.01, "10.01")])
    func weightHasNoTrailingZerosAndAtMostTwoDecimals(value: Double, expected: String) {
        #expect(Formatting.weight(value) == expected)
    }

    @Test(arguments: [(-0.5, "-0.5"), (-42.25, "-42.25"), (-0.001, "0"), (-1.0, "-1"), (-0.0, "0")])
    func negativeNumbers(value: Double, expected: String) {
        #expect(Formatting.weight(value) == expected)
    }

    @Test func numberWithOtherPrecisions() {
        #expect(Formatting.number(93.696, maxDecimals: 0) == "94")
        #expect(Formatting.number(93.696, maxDecimals: 1) == "93.7")
        #expect(Formatting.number(93.696, maxDecimals: 3) == "93.696")
        #expect(Formatting.number(1.5, maxDecimals: 0) == "2")
        #expect(Formatting.number(2.5, maxDecimals: 0) == "3")
        #expect(Formatting.number(133.33333333333334, maxDecimals: 1) == "133.3")
        #expect(Formatting.number(0.000001, maxDecimals: 6) == "0.000001")
        #expect(Formatting.number(1.23456789, maxDecimals: 12) == "1.234568")
        #expect(Formatting.number(7.25, maxDecimals: -3) == "7")
        #expect(Formatting.number(7.25) == "7.25")
    }

    @Test func valuesThatAreNotFiniteAreBlank() {
        #expect(Formatting.weight(.nan) == "–")
        #expect(Formatting.weight(.infinity) == "–")
        #expect(Formatting.number(-.infinity) == "–")
        #expect(Formatting.blank == "\u{2013}")
    }

    @Test func aHugeNumberStillFormats() {
        #expect(Formatting.number(1e18) == String(1e18))
        #expect(Formatting.number(123_456_789_012.5) == "123456789012.5")
    }

    @Test func outputNeverDependsOnTheLocale() {
        // Always "." as decimal separator and no grouping, also for values a German or Hebrew
        // locale would write differently.
        #expect(Formatting.weight(1234.5) == "1234.5")
        #expect(!Formatting.weight(1234.5).contains(","))
        #expect(Formatting.weight(0.25) == "0.25")
        #expect(Formatting.weight(1234.5).allSatisfy { $0.isASCII })
    }

    @Test func storedWeightInTheDisplayUnit() {
        #expect(Formatting.weight(kilograms: 42.5, in: .kg) == "42.5")
        #expect(Formatting.weight(kilograms: 40, in: .kg) == "40")
        #expect(Formatting.weight(kilograms: 1.25, in: .kg) == "1.25")
        #expect(Formatting.weight(kilograms: 42.5, in: .lb) == "93.5")
        #expect(Formatting.weight(kilograms: 40, in: .lb) == "88")
        #expect(Formatting.weight(kilograms: 85, in: .lb, purpose: .body) == "187.4")
        #expect(Formatting.weight(kilograms: 84.35, in: .kg, purpose: .body) == "84.35")
        #expect(Formatting.weight(kilograms: Units.kilograms(fromPounds: 95), in: .lb) == "95")
        #expect(Formatting.weight(kilograms: 0.1 + 0.2, in: .kg) == "0.3")
    }

    @Test func aMissingWeightIsBlankNotZero() {
        #expect(Formatting.weight(kilograms: nil, in: .kg) == "–")
        #expect(Formatting.weight(kilograms: nil, in: .lb) == "–")
        #expect(Formatting.weight(kilograms: 0, in: .kg) == "0")
    }

    // MARK: Duration

    @Test(arguments: [(0.0, "0:00"), (9.0, "0:09"), (59.0, "0:59"), (60.0, "1:00"), (307.0, "5:07"),
                      (3599.0, "59:59"), (3600.0, "1:00:00"), (3930.0, "1:05:30"), (7265.0, "2:01:05"),
                      (36_000.0, "10:00:00"), (359_999.0, "99:59:59"), (360_000.0, "100:00:00")])
    func duration(seconds: Double, expected: String) {
        #expect(Formatting.duration(seconds) == expected)
    }

    @Test func durationDropsFractionsOfASecond() {
        #expect(Formatting.duration(59.999) == "0:59")
        #expect(Formatting.duration(0.4) == "0:00")
        #expect(Formatting.duration(3599.5) == "59:59")
    }

    @Test(arguments: [-1.0, -3600.0, Double.nan, -Double.infinity])
    func aDurationThatIsNegativeOrNotANumberIsZero(seconds: Double) {
        #expect(Formatting.duration(seconds) == "0:00")
    }

    @Test func durationOfAWorkoutRecord() {
        let workout = ProgressionKit.simple(day: -1, weight: 40, reps: [12])
        #expect(Formatting.duration(workout.duration ?? 0) == "1:00:00")
    }

    // MARK: Rep range

    @Test func repRangeUsesAnEnDash() {
        #expect(Formatting.repRange(10, 12) == "10–12")
        #expect(Formatting.repRange(15, 18) == "15–18")
        #expect(Formatting.repRange(10, 12) == "10\u{2013}12")
        #expect(Formatting.rangeSeparator == "\u{2013}")
    }

    @Test func equalEndsGiveOneNumber() {
        #expect(Formatting.repRange(12, 12) == "12")
        #expect(Formatting.repRange(1, 1) == "1")
    }

    @Test func endsGivenTheWrongWayRoundAreSwapped() {
        #expect(Formatting.repRange(12, 10) == "10–12")
    }

    @Test func repRangeWithUnknownEnds() {
        #expect(Formatting.repRange(low: 10, high: 12) == "10–12")
        #expect(Formatting.repRange(low: 10, high: 10) == "10")
        #expect(Formatting.repRange(low: 10, high: nil) == "10")
        #expect(Formatting.repRange(low: nil, high: 12) == "12")
        #expect(Formatting.repRange(low: nil, high: nil) == "–")
    }

    @Test func repRangeOfASuggestion() {
        let increase = Suggestion(kind: .increase, weightKg: 42.5, repsLow: 10, repsHigh: 10, reason: .unspecified)
        let hold = Suggestion(kind: .hold, weightKg: 40, repsLow: 10, repsHigh: 12, reason: .unspecified)
        #expect(Formatting.repRange(low: increase.repsLow, high: increase.repsHigh) == "10")
        #expect(Formatting.repRange(low: hold.repsLow, high: hold.repsHigh) == "10–12")
    }

    // MARK: Last result

    private func result(_ sets: [(Double?, Int?)]) -> LastResult {
        LastResult(
            workoutID: Fixed.uuid(1), date: Fixed.now, isSamePlanDay: true,
            sets: sets.map { LastResult.WorkingSet(weightKg: $0.0, reps: $0.1, rir: nil) },
            topWeightKg: sets.compactMap { $0.0 }.max(), repsAtTopWeight: []
        )
    }

    @Test func lastResultWithOneWeight() {
        #expect(Formatting.lastResult(result([(40, 12), (40, 12), (40, 11)]), in: .kg) == "40 × 12, 12, 11")
        #expect(Formatting.lastResult(result([(42.5, 10)]), in: .kg) == "42.5 × 10")
        #expect(Formatting.timesSign == "\u{00D7}")
    }

    @Test func lastResultWithSeveralWeightsKeepsTheOrder() {
        #expect(Formatting.lastResult(result([(40, 12), (40, 12), (37.5, 10)]), in: .kg) == "40 × 12, 12 · 37.5 × 10")
        #expect(Formatting.lastResult(result([(35, 12), (40, 10), (35, 12)]), in: .kg) == "35 × 12 · 40 × 10 · 35 × 12")
    }

    @Test func lastResultInPounds() {
        #expect(Formatting.lastResult(result([(42.5, 12), (42.5, 11)]), in: .lb) == "93.5 × 12, 11")
    }

    @Test func lastResultShowsMissingValuesAsBlank() {
        #expect(Formatting.lastResult(result([(40, 12), (40, nil)]), in: .kg) == "40 × 12, –")
        #expect(Formatting.lastResult(result([(nil, 12), (nil, 12)]), in: .kg) == "– × 12, 12")
        #expect(Formatting.lastResult(result([(nil, 12), (40, 12)]), in: .kg) == "– × 12 · 40 × 12")
        #expect(Formatting.lastResult(result([]), in: .kg) == "–")
    }

    @Test func lastResultWithAUnitSymbol() {
        #expect(Formatting.lastResult(result([(40, 12), (40, 12), (40, 11)]), in: .kg, unitSymbol: "kg") == "40 kg × 12, 12, 11")
        #expect(Formatting.lastResult(result([(40, 12), (37.5, 10)]), in: .kg, unitSymbol: "kg") == "40 kg × 12 · 37.5 kg × 10")
        #expect(Formatting.lastResult(result([(42.5, 12)]), in: .lb, unitSymbol: "lb") == "93.5 lb × 12")
        // A weight that was not recorded stays blank and gets no unit.
        #expect(Formatting.lastResult(result([(nil, 12), (40, 12)]), in: .kg, unitSymbol: "kg") == "– × 12 · 40 kg × 12")
        #expect(Formatting.lastResult(result([]), in: .kg, unitSymbol: "kg") == "–")
    }

    @Test func lastResultGroupsWeightsThatDifferOnlyByNoise() {
        #expect(Formatting.lastResult(result([(40, 12), (40.0000001, 11)]), in: .kg) == "40 × 12, 11")
    }
}
