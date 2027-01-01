import BodyMapKit
import MotionKit
import SwiftUI
import UIKit

/// The colours of the person, the machines and the body map (docs/DESIGN.md 2.3), with the muscles in the colour of a
/// workout. Plain numbers, because pictures are also drawn away from the main thread.
struct VisualColors: Hashable, Sendable {
    var mode = ColorMode()
    /// Whose colour the working muscles have; plain for none.
    var workout = WorkoutColors.plain
    /// Whether the picture stands on the disc of the workout: a machine there has the colours of that disc.
    var onDisc = true

    var dark: Bool { mode.dark }
    var increasedContrast: Bool { mode.increasedContrast }

    init(dark: Bool = false, increasedContrast: Bool = false, workout: WorkoutColors = .plain, onDisc: Bool = true) {
        mode = ColorMode(dark: dark, increasedContrast: increasedContrast)
        self.workout = workout
        self.onDisc = onDisc
    }

    init(_ scheme: ColorScheme, _ contrast: ColorSchemeContrast, workout: WorkoutColors = .plain, onDisc: Bool = true) {
        mode = ColorMode(scheme, contrast)
        self.workout = workout
        self.onDisc = onDisc
    }

    /// The colour of a figure's shape as 0xRRGGBB.
    func rgb(_ role: FillRole) -> UInt32 {
        let pair: ColorPair = switch role {
        case .body: Neutrals.Person.skin
        case .bodyShade: Neutrals.Person.skinShade
        case .workingMusclePrimary: workout.musclePair
        case .workingMuscleSecondary: workout.helperPair
        case .equipment: onDisc ? workout.machinePair : Neutrals.Person.machine
        case .equipmentShade: onDisc ? workout.machineDarkPair : Neutrals.Person.machineDark
        case .floor: Neutrals.soft
        case .gap: Neutrals.page
        case .line: Neutrals.Person.outline
        case .cloth: Neutrals.Person.cloth
        case .handWeight: Neutrals.Person.weight
        case .handWeightShade: Neutrals.Person.weightLight
        }
        return pair.value(mode).value
    }

    /// The soft fill of a picture tile: the plate behind the person.
    var tile: UInt32 { workout.discPair.value(mode).value }
    var badgeTile: UInt32 { tile }

    /// The body of the muscle map: skin, resting muscle, hair.
    var skin: UInt32 { Neutrals.Body.skin.value(mode).value }
    var restingMuscle: UInt32 { Neutrals.Body.steps[0].value(mode).value }
    var hair: UInt32 { Neutrals.Body.hair.value(mode).value }
    /// Neutral anatomy (neck, knees, shins): halfway between the skin and a resting muscle.
    var anatomy: UInt32 { Neutrals.Body.skin.value(mode).mixed(with: Neutrals.Body.steps[0].value(mode), 0.5).value }

    /// The colour of a number of sets in 7 days.
    func rgb(_ step: WeeklySetsStep) -> UInt32 {
        Neutrals.Body.steps[step.rawValue].value(mode).value
    }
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
