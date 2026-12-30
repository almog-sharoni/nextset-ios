import Foundation
import LiftCore
import LiftData
import SwiftUI
import UIKit
import Testing
@testable import NextSet

/// The parts of the design system that are logic: plate colours, weight text, haptics setting.
@MainActor
@Suite("Design system")
struct DesignSystemTests {
    // MARK: Plate colours

    @Test("Hex colours are parsed in every accepted form", arguments: [
        ("#C8202F", "#C8202F"),
        ("c8202f", "#C8202F"),
        (" #f4b400 ", "#F4B400"),
        ("#F4B", "#FF44BB"),
        ("0b7a3eff", "#0B7A3E"),
    ])
    func hexParsing(input: String, expected: String) throws {
        let colour = try #require(PlateColor(validating: input))
        #expect(colour.hex == expected)
        #expect(PlateColor(hex: input) == colour)
    }

    @Test("Text that is not a colour is rejected, and falls back to the neutral plate", arguments: [
        "", "#", "#12", "#12345", "#GGGGGG", "red", "#C8202F0", "١٢٣٤٥٦",
    ])
    func invalidHex(input: String) {
        #expect(PlateColor(validating: input) == nil)
        #expect(PlateColor(hex: input) == PlateColor.neutral)
    }

    @Test("The four spec colours are the seed's colours")
    func specColours() {
        #expect(PlateColor.red.hex == "#C8202F")
        #expect(PlateColor.blue.hex == "#1550C0")
        #expect(PlateColor.yellow.hex == "#F4B400")
        #expect(PlateColor.green.hex == "#0B7A3E")
        #expect(PlateColor.specColors == [.red, .blue, .yellow, .green])
        #expect(PlateColor.palette.map(\.hex) == SeedData.defaultPlateColors.map { $0.uppercased() })
    }

    @Test("Text on a plate is black on yellow and white on red, blue and green")
    func onFill() {
        #expect(PlateColor.yellow.prefersDarkForeground)
        #expect(!PlateColor.red.prefersDarkForeground)
        #expect(!PlateColor.blue.prefersDarkForeground)
        #expect(!PlateColor.green.prefersDarkForeground)
        #expect(PlateColor(red: 255, green: 255, blue: 255).prefersDarkForeground)
        #expect(!PlateColor(red: 0, green: 0, blue: 0).prefersDarkForeground)
    }

    @Test("Text on every palette colour reaches a contrast of 4.5")
    func paletteContrast() {
        for colour in PlateColor.palette + [PlateColor.neutral] {
            #expect(colour.onFillContrastRatio >= 4.5, "\(colour.hex): \(colour.onFillContrastRatio)")
        }
    }

    @Test("Relative luminance follows WCAG")
    func luminance() {
        #expect(abs(PlateColor(red: 255, green: 255, blue: 255).relativeLuminance - 1) < 0.0001)
        #expect(abs(PlateColor(red: 0, green: 0, blue: 0).relativeLuminance) < 0.0001)
        #expect(abs(PlateColor(red: 255, green: 255, blue: 255).onFillContrastRatio - 21) < 0.01)
    }

    // MARK: Weights

    @Test("Weights are shown in the chosen unit, blank when unknown")
    func weightNumbers() {
        #expect(WeightFormat.number(kilograms: 42.5, in: .kg) == "42.5")
        #expect(WeightFormat.number(kilograms: 100, in: .kg) == "100")
        #expect(WeightFormat.number(kilograms: nil, in: .kg) == "–")
        #expect(WeightFormat.number(kilograms: nil, in: .lb) == "–")
        #expect(WeightFormat.number(kilograms: 42.5, in: .lb) == Formatting.weight(kilograms: 42.5, in: .lb, purpose: .load))
    }

    @Test("Number and unit form one left-to-right fragment")
    func weightText() {
        #expect(WeightFormat.text(kilograms: 42.5, in: .kg) == "\u{2066}42.5 kg\u{2069}")
        #expect(WeightFormat.text(kilograms: nil, in: .kg) == "–")
        #expect(WeightFormat.text(kilograms: 100, in: .lb).hasSuffix(" lb\u{2069}"))
        #expect(LTR.isolate("12 × 40") == "\u{2066}12 × 40\u{2069}")
        #expect(WeightUnit.kg.symbol == "kg")
        #expect(WeightUnit.lb.symbol == "lb")
    }

    @Test("VoiceOver hears the number and a unit name, never a bare dash")
    func weightSpoken() {
        #expect(WeightFormat.spoken(kilograms: 42.5, in: .kg).contains("42.5"))
        #expect(!WeightFormat.spoken(kilograms: 42.5, in: .kg).contains("kg"))
        #expect(!WeightFormat.spoken(kilograms: nil, in: .kg).contains("–"))
        #expect(!WeightFormat.spoken(kilograms: nil, in: .kg).isEmpty)
    }

    // MARK: Haptics setting

    @Test("Haptics are on by default, and the choice is stored and observable")
    func hapticsSetting() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        #expect(settings.hapticsOn)
        #expect(scratch.defaults.object(forKey: SharedSettings.Key.hapticsOn.rawValue) == nil)

        let revision = settings.revision
        settings.hapticsOn = false
        #expect(!settings.hapticsOn)
        #expect(settings.revision > revision, "A change must reach observers")
        #expect(scratch.defaults.object(forKey: "hapticsOn") as? Bool == false)
        #expect(!SharedSettings(defaults: scratch.defaults).hapticsOn)

        settings.hapticsOn = true
        #expect(settings.hapticsOn)
    }

    @Test("Every haptic event has its feedback")
    func hapticEvents() {
        #expect(Haptics.Event.setDone.feedback == .impact(weight: .light))
        #expect(Haptics.Event.workoutFinished.feedback == .success)
        #expect(Haptics.Event.destructiveConfirm.feedback == .warning)
        #expect(Haptics.Event.selection.feedback == .selection)
    }

    // MARK: Tokens

    @Test("Spacing, radius and sizes are the ones of docs/DESIGN.md")
    func tokens() {
        #expect([Theme.Spacing.xxs, Theme.Spacing.xs, Theme.Spacing.s, Theme.Spacing.m, Theme.Spacing.l, Theme.Spacing.xl]
            == [4, 8, 12, 16, 24, 32])
        #expect(Theme.Radius.card == 16)
        #expect(Theme.Size.minHitTarget == 44)
        #expect(Theme.Size.primaryControl == 52)
    }

    @Test("The semantic colours and the accent exist in the asset catalog", arguments: [
        "AccentColor", "ThemePositive", "ThemeWarning", "ThemeNegative",
    ])
    func namedColours(name: String) {
        #expect(UIColor(named: name) != nil)
    }

    @Test("A reason line's kind decides its symbol")
    func reasonLineSymbols() {
        #expect(ReasonLine.Kind.increase.systemImage == "arrow.up")
        #expect(ReasonLine.Kind.hold.systemImage == "equal")
        #expect(ReasonLine.Kind.decrease.systemImage == "arrow.down")
        #expect(ReasonLine.Kind.warning.systemImage == Theme.Symbol.warning)
    }
}
