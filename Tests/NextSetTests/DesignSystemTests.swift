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
        #expect(Haptics.Event.setDone.feedback == .impact(weight: .medium))
        #expect(Haptics.Event.workoutFinished.feedback == .success)
        #expect(Haptics.Event.destructiveConfirm.feedback == .warning)
        #expect(Haptics.Event.selection.feedback == .selection)
    }

    // MARK: Tokens

    @Test("Spacing, radius and sizes are the ones of docs/DESIGN.md")
    func tokens() {
        #expect([Theme.Spacing.xxs, Theme.Spacing.xs, Theme.Spacing.s, Theme.Spacing.m, Theme.Spacing.l, Theme.Spacing.xl]
            == [4, 8, 12, 16, 20, 28])
        #expect(Theme.Radius.form == 26)
        #expect(Theme.Size.minHitTarget == 44)
        #expect(Theme.Size.mainButton == 60)
    }

    @Test("The accent is petrol, in the asset catalog too: system controls have the colour of the app")
    func accent() throws {
        let accent = try #require(UIColor(named: "AccentColor"))
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            var parts: [[CGFloat]] = []
            for color in [accent, WorkoutColors.petrol.textPair.uiColor] {
                var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
                color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: nil)
                parts.append([red, green, blue])
            }
            #expect(zip(parts[0], parts[1]).allSatisfy { abs($0 - $1) < 0.005 })
        }
    }

    // MARK: Workout colours

    /// Every combination of light, dark and Increase Contrast.
    private static let modes = [false, true].flatMap { dark in [false, true].map { ColorMode(dark: dark, increasedContrast: $0) } }

    private func checkContrast(_ colors: WorkoutColors, _ name: String) {
        for mode in Self.modes {
            func ratio(_ front: ColorPair, _ back: ColorPair) -> Double { front.value(mode).contrast(with: back.value(mode)) }
            #expect(ratio(colors.onPlatePair, colors.platePair) >= 4.5, "text on the main button, \(name), \(mode)")
            #expect(ratio(colors.textPair, Neutrals.page) >= 4.5, "text on the page, \(name), \(mode)")
            #expect(ratio(colors.textPair, colors.tintPair) >= 4.5, "text on tint, \(name), \(mode)")
            #expect(ratio(colors.edgePair, Neutrals.page) >= 3, "edge on the page, \(name), \(mode)")
            #expect(ratio(Neutrals.ink, colors.tintPair) >= 7, "ink on tint, \(name), \(mode)")
        }
    }

    @Test("The colours of every plate colour, and petrol, reach the limits of docs/DESIGN.md 2.2")
    func workoutContrast() {
        checkContrast(.petrol, "petrol")
        #expect(WorkoutColors.fixed.count == SeedData.defaultPlateColors.count)
        for hex in SeedData.defaultPlateColors {
            #expect(WorkoutColors.fixed[hex.uppercased().replacingOccurrences(of: "#", with: "")] != nil, "\(hex) has its own colours")
            checkContrast(WorkoutColors(hex: hex), hex)
        }
    }

    @Test("A colour the user picked reaches the same limits", arguments: [
        "#FFFFFF", "#000000", "#FFFF00", "#00FF00", "#FF00FF", "#7F7F7F", "#123456", "#FFC0CB", "#ABC", "#00FFFF", "#400000",
    ])
    func ownColour(hex: String) {
        checkContrast(WorkoutColors(hex: hex), hex)
    }

    @Test("Text that is no colour gives petrol", arguments: ["", "red", "#12", "#GGGGGG"])
    func noColour(text: String) {
        #expect(WorkoutColors(hex: text) == .petrol)
    }

    @Test("Text and second lines are readable on every surface; the steps of the body map can be told apart")
    func neutrals() {
        for mode in Self.modes {
            for surface in [Neutrals.page, Neutrals.surface, Neutrals.sheet, Neutrals.soft, Neutrals.sheetSoft] {
                #expect(Neutrals.ink.value(mode).contrast(with: surface.value(mode)) >= 7)
                #expect(Neutrals.sub.value(mode).contrast(with: surface.value(mode)) >= 4.5)
            }
            #expect(Neutrals.destructive.value(mode).contrast(with: Neutrals.soft.value(mode)) >= 4.5)
            for (lower, higher) in zip(Neutrals.Body.steps, Neutrals.Body.steps.dropFirst()) {
                #expect(lower.value(mode).contrast(with: higher.value(mode)) >= 1.3)
            }
        }
    }

    // MARK: Parts

    @Test("Weight and reps have one size, smaller for long numbers")
    func sizeOfTheNumbers() {
        func size(_ weight: String, _ reps: String, large: Bool = false) -> CGFloat {
            SetNumbers.size(
                weight: .init(weight, unit: "kg", name: "", spoken: ""), reps: .init(reps, unit: "", name: "", spoken: ""), isLargeText: large
            )
        }
        #expect(size("45", "11") == 104)
        #expect(size("42.5", "10") == 94)
        #expect(size("102.5", "8") == 74)
        #expect(size("–", "–") == 104)
        #expect(size("20", "100") == 84)
        #expect(size("45", "11", large: true) == 100)
    }

    @Test("The parts of the body count every set once per part, as the largest of its groups or their sum")
    func bodyParts() {
        let sets = BodyPart.sets([.back: 11, .chest: 8, .other: 40])
        #expect(sets[.back] == 11)
        #expect(sets[.chest] == 8)
        #expect((sets[.abs] ?? 0) == 0)
        #expect(BodyPart.allCases.count == 8)
        #expect(Set(BodyPart.allCases.flatMap(\.groups)).count == BodyPart.allCases.flatMap(\.groups).count, "No group is counted twice")
    }

    @Test("A reason line's kind decides its symbol")
    func reasonLineSymbols() {
        #expect(ReasonLine.Kind.increase.systemImage == "arrow.up")
        #expect(ReasonLine.Kind.hold.systemImage == "equal")
        #expect(ReasonLine.Kind.decrease.systemImage == "arrow.down")
        #expect(ReasonLine.Kind.warning.systemImage == Theme.Symbol.warning)
    }
}
