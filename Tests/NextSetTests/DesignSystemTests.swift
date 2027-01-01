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

    @Test("Relative luminance follows WCAG")
    func luminance() {
        #expect(abs(PlateColor(red: 255, green: 255, blue: 255).relativeLuminance - 1) < 0.0001)
        #expect(abs(PlateColor(red: 0, green: 0, blue: 0).relativeLuminance) < 0.0001)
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

    @Test("Number and unit form one fragment, in the direction of the language")
    func weightText() {
        #expect(WeightFormat.text(kilograms: 42.5, in: .kg) == "\u{2066}42.5 kg\u{2069}")
        #expect(WeightFormat.text(kilograms: nil, in: .kg) == "–")
        #expect(WeightFormat.text(kilograms: 100, in: .lb).hasSuffix(" lb\u{2069}"))
        #expect(LTR.isolate("12 × 40") == "\u{2066}12 × 40\u{2069}")
        #expect(WeightUnit.kg.shortName(in: .english) == "kg")
        #expect(WeightUnit.lb.shortName(in: .english) == "lb")
        #expect(WeightUnit.kg.shortName(in: .hebrew) == "ק״ג")
        #expect(LTR.measure("12.5", unit: "ק״ג", in: .hebrew) == "\u{2067}\u{2066}12.5\u{2069}\u{00A0}ק״ג\u{2069}")
        #expect(LTR.measure("12.5", unit: "kg", in: .english) == "\u{2066}12.5 kg\u{2069}")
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

    @Test("The accent is ink, in the asset catalog too: system controls have the colour of the app")
    func accent() throws {
        let accent = try #require(UIColor(named: "AccentColor"))
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            var parts: [[CGFloat]] = []
            for color in [accent, WorkoutColors.plain.textPair.uiColor] {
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

    /// Text reaches 4.5 : 1, lines and large digits 3 : 1, a machine on its disc 2 : 1.
    private func checkContrast(_ colors: WorkoutColors, _ name: String) {
        for mode in Self.modes {
            func ratio(_ front: ColorPair, _ back: ColorPair) -> Double { front.value(mode).contrast(with: back.value(mode)) }
            #expect(ratio(colors.onPlatePair, colors.platePair) >= 4.5, "tick on the plate, \(name), \(mode)")
            #expect(ratio(colors.onButtonPair, colors.buttonPair) >= 4.5, "text on the main button, \(name), \(mode)")
            #expect(ratio(colors.onLiftPair, colors.liftPair) >= 4.5, "text on the block while lifting, \(name), \(mode)")
            #expect(ratio(colors.onBrightPair, colors.brightPair) >= 4.5, "text on the bright block, \(name), \(mode)")
            #expect(ratio(colors.onDeepPair, colors.deepPair) >= 4.5, "text on the deep block, \(name), \(mode)")
            #expect(ratio(colors.textPair, Neutrals.page) >= 4.5, "text on the page, \(name), \(mode)")
            #expect(ratio(colors.textPair, Neutrals.sheet) >= 4.5, "text on a sheet, \(name), \(mode)")
            #expect(ratio(colors.textPair, colors.tintPair) >= 4.5, "text on tint, \(name), \(mode)")
            #expect(ratio(colors.edgePair, Neutrals.page) >= 3, "edge on the page, \(name), \(mode)")
            #expect(ratio(Neutrals.ink, colors.tintPair) >= 7, "ink on tint, \(name), \(mode)")
            #expect(ratio(colors.machinePair, colors.discPair) >= 2, "machine on the disc, \(name), \(mode)")
            // The large number stands on the page, or, where the highlighter is drawn, reaches into it.
            let printed = colors.printedPair.value(mode)
            #expect(printed.contrast(with: Neutrals.page.value(mode)) >= 3, "large number on the page, \(name), \(mode)")
            if let mark = colors.markMark.value(mode) {
                #expect(printed.contrast(with: mark) >= 3, "large number on the highlighter, \(name), \(mode)")
            }
        }
    }

    @Test("The colours of every plate colour, and the plain ones, reach the limits of docs/DESIGN.md 2.2")
    func workoutContrast() {
        checkContrast(.plain, "plain")
        #expect(WorkoutColors.fixed.count == SeedData.defaultPlateColors.count)
        for hex in SeedData.defaultPlateColors {
            #expect(WorkoutColors.fixed[hex.uppercased().replacingOccurrences(of: "#", with: "")] != nil, "\(hex) has its own colours")
            checkContrast(WorkoutColors(hex: hex), hex)
        }
    }

    /// Stored hex, name, then plate, text and disc, each light and dark.
    @Test("A stored plate colour of old data gives its new set; the stored value does not change", arguments: [
        ("#C8202F", "red", [0xFF2E4C, 0xFF3D58, 0xD02340, 0xFE5767, 0xFFEAE9, 0x26161A]),
        ("#1550C0", "blue", [0x2456FF, 0x3D68FF, 0x2456FF, 0x628BFE, 0xE2EBFF, 0x11182B]),
        ("#F4B400", "yellow", [0xFFD91F, 0xFFDC33, 0x0D1117, 0xFFDC33, 0xFFFAE0, 0x1E1B0D]),
        ("#0B7A3E", "green", [0x14C27C, 0x1FC985, 0x0B7C4F, 0x1FC985, 0xE8F8EE, 0x13211E]),
        ("#6F42C1", "purple", [0x8B3DFF, 0x9D5CFF, 0x853BF5, 0xA569FF, 0xF1E8FF, 0x1B162B]),
        ("#E8590C", "orange", [0xFF7A00, 0xFF8A1F, 0xAD5300, 0xFF8A1F, 0xFFEFE0, 0x261B13]),
        ("#0E8C8C", "teal", [0x00B8D9, 0x22C7E6, 0x00768B, 0x22C7E6, 0xE0F6FA, 0x0E2128]),
        ("#D6336C", "pink", [0xF032BE, 0xFF52C8, 0xC02898, 0xFF52C8, 0xFDE6F7, 0x261525]),
        ("#495057", "slate", [0x5F7291, 0x8496B8, 0x5B6D8B, 0x8496B8, 0xECEEF2, 0x181C23]),
        ("#8B5E34", "brown", [0xA8652F, 0xC07A42, 0x9B5D2B, 0xC37F4A, 0xF5EDE6, 0x1F1916]),
    ] as [(String, String, [UInt32])])
    func storedColour(stored: String, name: String, expected: [UInt32]) {
        let colors = WorkoutColors(hex: stored)
        let drawn = [colors.platePair, colors.textPair, colors.discPair].flatMap { [$0.light.value, $0.dark.value] }
        #expect(drawn == expected, "\(name)")
        #expect(WorkoutColors(hex: stored.lowercased()) == colors)
        #expect(PlateColor(hex: stored).hex == stored, "the identity is the stored value")
    }

    @Test("The ten colours and the plain one can be told apart")
    func distinct() {
        let all = [WorkoutColors.plain] + SeedData.defaultPlateColors.map { WorkoutColors(hex: $0) }
        #expect(Set(all.map(\.platePair.light)).count == all.count)
        #expect(Set(all.map(\.platePair.dark)).count == all.count)
    }

    @Test("A colour the user picked reaches the same limits", arguments: [
        "#FFFFFF", "#000000", "#FFFF00", "#00FF00", "#FF00FF", "#7F7F7F", "#123456", "#FFC0CB", "#ABC", "#00FFFF", "#400000",
    ])
    func ownColour(hex: String) {
        checkContrast(WorkoutColors(hex: hex), hex)
    }

    @Test("Text that is no colour gives the plain colours", arguments: ["", "red", "#12", "#GGGGGG"])
    func noColour(text: String) {
        #expect(WorkoutColors(hex: text) == .plain)
    }

    @Test("Text and second lines are readable on every surface; the steps of the body map can be told apart")
    func neutrals() {
        for mode in Self.modes {
            for surface in [Neutrals.page, Neutrals.surface, Neutrals.sheet, Neutrals.soft] {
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
        #expect(Set(BodyPart.filterOrder) == Set(BodyPart.allCases) && BodyPart.filterOrder.count == 8)
        #expect(Set(BodyPart.allCases.flatMap(\.groups)).count == BodyPart.allCases.flatMap(\.groups).count, "No group is counted twice")
    }
}
