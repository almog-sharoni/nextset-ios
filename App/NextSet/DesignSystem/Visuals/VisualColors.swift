import BodyMapKit
import MotionKit
import SwiftUI
import UIKit

/// The colours of the exercise figures, the muscle badges and the muscle map.
///
/// The red here is the **muscle colour**: "this muscle works". It is not the red plate of a workout and never stands for
/// a workout (docs/decisions/visuals-base.md). The rules that keep the two apart:
/// - muscle red fills only areas inside a drawn body; it is never a dot, bar, header or button. Those are `PlateColor`;
/// - a figure stands on a neutral card or tile, never on a plate colour;
/// - the names of the muscles are next to it or in its VoiceOver label.
///
/// Plain numbers and not asset colours, because pictures are also drawn away from the main thread.
struct VisualColors: Hashable, Sendable {
    /// Dark appearance.
    var dark = false
    /// Increase Contrast is on.
    var increasedContrast = false

    init(dark: Bool = false, increasedContrast: Bool = false) {
        self.dark = dark
        self.increasedContrast = increasedContrast
    }

    init(_ scheme: ColorScheme, _ contrast: ColorSchemeContrast) {
        self.init(dark: scheme == .dark, increasedContrast: contrast == .increased)
    }

    /// The colour of a figure's shape as 0xRRGGBB.
    func rgb(_ role: FillRole) -> UInt32 {
        switch (dark, increasedContrast) {
        case (false, false):
            switch role {
            case .body: 0xF1F1F4
            case .bodyShade: 0xDCDDE4
            case .workingMusclePrimary: 0xD12A39
            case .workingMuscleSecondary: 0xF0A0A7
            case .equipment: 0x777C89
            case .equipmentShade: 0xA6ABB7
            case .floor: 0xF2F2F5
            case .gap: 0xFFFFFF
            case .line: 0x282A33
            case .cloth: 0xB4B9C5
            case .handWeight: 0x4B4F5B
            case .handWeightShade: 0x7F8492
            }
        case (false, true):
            switch role {
            case .body: 0xFFFFFF
            case .bodyShade: 0xDCDDE4
            case .workingMusclePrimary: 0xB3001B
            case .workingMuscleSecondary: 0xE57F89
            case .equipment: 0x565B68
            case .equipmentShade: 0x858B99
            case .floor: 0xE6E6EB
            case .gap: 0xFFFFFF
            case .line: 0x000000
            case .cloth: 0x8F95A3
            case .handWeight: 0x2C2F38
            case .handWeightShade: 0x646978
            }
        case (true, false):
            switch role {
            case .body: 0x7C7F8B
            case .bodyShade: 0x686B77
            case .workingMusclePrimary: 0xF2404F
            case .workingMuscleSecondary: 0xC0717B
            case .equipment: 0x5A5D67
            case .equipmentShade: 0x43454D
            case .floor: 0x27272A
            case .gap: 0x1C1C1E
            case .line: 0xC9CBD4
            case .cloth: 0x4D505B
            case .handWeight: 0xA0A3AF
            case .handWeightShade: 0x70737F
            }
        case (true, true):
            switch role {
            case .body: 0x40434C
            case .bodyShade: 0x383A43
            case .workingMusclePrimary: 0xFF5563
            case .workingMuscleSecondary: 0xDD8E97
            case .equipment: 0x82868F
            case .equipmentShade: 0x5E626C
            case .floor: 0x303034
            case .gap: 0x000000
            case .line: 0xFFFFFF
            case .cloth: 0x25272D
            case .handWeight: 0xC4C7D0
            case .handWeightShade: 0x8C909B
            }
        }
    }

    /// The soft fill of a thumbnail or badge tile. It lies between the card behind it and the figure on it.
    var tile: UInt32 { dark ? 0x2C2C30 : 0xE8E9EE }

    /// The tile of a muscle badge: far enough from ``skin`` that the edge of the body shows.
    var badgeTile: UInt32 { dark ? 0x202024 : 0xFBFBFD }

    /// The body of the muscle map: skin, resting muscle, hair.
    var skin: UInt32 { dark ? 0x3D3D44 : 0xE9E9EE }
    var restingMuscle: UInt32 { WeeklySetsStep.none.rgb(dark: dark) }
    var hair: UInt32 { dark ? 0x6C6C75 : 0xB9B9C2 }
    /// Neutral anatomy (neck, knees, shins), quieter than a resting muscle.
    var anatomy: UInt32 { dark ? 0x4A4A52 : 0xDEDEE4 }
}

extension Color {
    /// An opaque sRGB colour from 0xRRGGBB.
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, opacity: 1)
    }
}

extension CGColor {
    /// An opaque sRGB colour from 0xRRGGBB.
    static func rgb(_ rgb: UInt32, opacity: Double = 1) -> CGColor {
        CGColor(srgbRed: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, alpha: opacity)
    }
}
