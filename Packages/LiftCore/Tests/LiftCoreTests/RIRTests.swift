import Foundation
import Testing
@testable import LiftCore

@Suite("RIR")
struct RIRTests {
    // MARK: Allowed values

    @Test func allowedValuesAreZeroToFourInHalfSteps() {
        #expect(RIR.allowedValues == [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4])
        #expect(RIR.minimum == 0)
        #expect(RIR.maximum == 4)
        #expect(RIR.step == 0.5)
        #expect(RIR.allowedValues == Array(stride(from: RIR.minimum, through: RIR.maximum, by: RIR.step)))
    }

    @Test func isAllowed() {
        for value in RIR.allowedValues { #expect(RIR.isAllowed(value)) }
        for value in [-0.5, 0.25, 2.3, 4.5, 5, 10, Double.nan, .infinity] { #expect(!RIR.isAllowed(value)) }
    }

    @Test(arguments: [(2.0, 2.0), (2.5, 2.5), (2.2, 2.0), (2.25, 2.5), (2.3, 2.5), (2.74, 2.5), (2.75, 3.0),
                      (0.0, 0.0), (-1.0, 0.0), (-0.2, 0.0), (4.0, 4.0), (4.2, 4.0), (5.0, 4.0), (12.0, 4.0),
                      (0.24, 0.0), (0.26, 0.5)])
    func normalizedSnapsToTheGridAndClamps(value: Double, expected: Double) {
        #expect(RIR.normalized(value) == expected)
    }

    @Test func normalizedNeverTurnsAMissingValueIntoANumber() {
        #expect(RIR.normalized(nil) == nil)
        #expect(RIR.normalized(.nan) == nil)
        #expect(RIR.normalized(.infinity) == nil)
    }

    @Test func steppingUp() {
        #expect(RIR.stepped(up: nil) == 0)
        #expect(RIR.stepped(up: 0) == 0.5)
        #expect(RIR.stepped(up: 2) == 2.5)
        #expect(RIR.stepped(up: 3.5) == 4)
        #expect(RIR.stepped(up: 4) == 4)
        #expect(RIR.stepped(up: 7) == 4)
    }

    @Test func steppingDownClearsBelowZero() {
        #expect(RIR.stepped(down: 4) == 3.5)
        #expect(RIR.stepped(down: 2.5) == 2)
        #expect(RIR.stepped(down: 0.5) == 0)
        #expect(RIR.stepped(down: 0) == nil)
        #expect(RIR.stepped(down: nil) == nil)
    }

    // MARK: Display

    @Test func halfValuesAreShownAsARangeWithAnEnDash() {
        #expect(RIR.display(2.5) == "2–3")
        #expect(RIR.display(3.5) == "3–4")
        #expect(RIR.display(0.5) == "0–1")
        #expect(RIR.display(1.5) == "1–2")
        #expect(RIR.display(2.5) == "2\u{2013}3")
        #expect(RIR.display(1.5) == "1\(Formatting.rangeSeparator)2")
    }

    @Test func wholeValuesAreShownAsOneNumber() {
        #expect(RIR.display(0) == "0")
        #expect(RIR.display(1) == "1")
        #expect(RIR.display(2) == "2")
        #expect(RIR.display(3) == "3")
    }

    @Test func fourMeansFourOrMore() {
        #expect(RIR.display(4) == "4+")
        #expect(RIR.display(5) == "4+")
        #expect(RIR.display(4.5) == "4+")
    }

    @Test func aMissingRIRIsShownEmptyNotAsZero() {
        #expect(RIR.display(nil) == "")
        #expect(RIR.display(nil) != RIR.display(0))
        #expect(RIR.display(.nan) == "")
    }

    @Test func valuesOffTheGridAreShownAsTheNearestAllowedValue() {
        #expect(RIR.display(2.4) == "2–3")
        #expect(RIR.display(1.9) == "2")
        #expect(RIR.display(-1) == "0")
    }

    @Test func displayTokensForAPicker() {
        #expect(RIR.displayTokens == ["0", "0–1", "1", "1–2", "2", "2–3", "3", "3–4", "4+"])
        #expect(RIR.displayTokens.count == RIR.allowedValues.count)
        #expect(Set(RIR.displayTokens).count == RIR.displayTokens.count)
    }

    // MARK: Parsing

    @Test func everyDisplayTokenParsesBackToItsValue() {
        for value in RIR.allowedValues {
            #expect(RIR.parse(RIR.display(value)) == .value(value))
            #expect(RIR.value(from: RIR.display(value)) == value)
        }
    }

    @Test(arguments: ["", " ", "   ", "\t", "\n", "\u{200F}", " \u{200E} "])
    func blankInputIsNotRecorded(text: String) {
        #expect(RIR.parse(text) == .blank)
        #expect(RIR.value(from: text) == nil)
        #expect(RIR.parse(text).value == nil)
    }

    @Test(arguments: [("0", 0.0), ("1", 1.0), ("2", 2.0), ("3", 3.0), ("4", 4.0), ("2.5", 2.5), ("2,5", 2.5),
                      ("0.5", 0.5), ("3.50", 3.5), ("3.0", 3.0), ("2.", nil), (" 2 ", 2.0), ("02", 2.0),
                      ("\u{200F}2.5\u{200F}", 2.5)] as [(String, Double?)])
    func numbers(text: String, expected: Double?) {
        #expect(RIR.value(from: text) == expected)
    }

    @Test(arguments: [("5", 4.0), ("6", 4.0), ("4.5", 4.0), ("10", 4.0), ("4+", 4.0), ("4 +", 4.0), ("5+", 4.0),
                      (" 4+ ", 4.0)])
    func fourOrMore(text: String, expected: Double) {
        #expect(RIR.parse(text) == .value(expected))
    }

    @Test(arguments: [("2-3", 2.5), ("2–3", 2.5), ("2—3", 2.5), ("2−3", 2.5), ("2 - 3", 2.5), (" 3 – 4 ", 3.5),
                      ("0-1", 0.5), ("1-2", 1.5), ("3-4", 3.5)])
    func ranges(text: String, expected: Double) {
        #expect(RIR.parse(text) == .value(expected))
    }

    @Test(arguments: ["abc", "2+", "3.5+", "+", "-", "-1", "2.3", "2.25", "1-3", "3-2", "2-2", "4-5", "2-3-4",
                      "2..5", "2.5.1", ".5", "2 3", "two", "2–", "–3", "2.5-3.5", "1e1", "٢", "2/3", "++", "4++"])
    func invalidInput(text: String) {
        #expect(RIR.parse(text) == .invalid)
        #expect(RIR.value(from: text) == nil)
    }

    @Test func parsedValueAccessor() {
        #expect(RIR.Parsed.value(2.5).value == 2.5)
        #expect(RIR.Parsed.blank.value == nil)
        #expect(RIR.Parsed.invalid.value == nil)
        #expect(RIR.Parsed.blank != RIR.Parsed.invalid)
        requireSendable(RIR.Parsed.self)
    }

    @Test func parsedValuesAreAlwaysAllowed() {
        let inputs = ["0", "0.5", "1", "2-3", "3–4", "4+", "9", "2,5", "3.0", "7.5"]
        for input in inputs {
            let value = RIR.value(from: input)
            #expect(value != nil)
            if let value { #expect(RIR.isAllowed(value)) }
        }
    }
}
