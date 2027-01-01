import SwiftUI

/// The colours of the ``PrintBlock``, made from the colours of a workout: a bright one, a deep one in which the bright one
/// rises during the rest, and the one a number is printed in.
struct PrintColors: Hashable, Sendable {
    let brightPair: ColorPair
    let onBrightPair: ColorPair
    let deepPair: ColorPair
    let onDeepPair: ColorPair
    let printedPair: ColorPair
    let wordPair: ColorPair

    /// The block while lifting, and the part of the rest that has passed.
    var bright: Color { brightPair.color }
    var onBright: Color { onBrightPair.color }
    /// The part of the rest that is still to come.
    var deep: Color { deepPair.color }
    var onDeep: Color { onDeepPair.color }
    /// A number on the page.
    var printed: Color { printedPair.color }
    /// A word on the page: "New best".
    var word: Color { wordPair.color }

    init(_ workout: WorkoutColors) {
        let plate = workout.platePair, label = workout.onPlatePair
        brightPair = plate
        onBrightPair = label
        // A plate with dark letters (yellow): the deep colour takes light ones, and on a white page the number is darker.
        let isLight = label.light.luminance < 0.2
        if let drawn = Self.drawn[workout] {
            deepPair = drawn
        } else if isLight {
            deepPair = ColorPair(plate.light.mixed(with: .black, 0.76), plate.dark.mixed(with: .black, 0.76))
        } else {
            deepPair = ColorPair(Self.deep(plate.light, 0.42), Self.deep(plate.dark, 0.58))
        }
        onDeepPair = isLight ? ColorPair(0xFFF6DC, 0xFFF6DC) : label
        wordPair = workout.textPair
        printedPair = isLight ? ColorPair(workout.edgePair.light, plate.dark) : plate
    }

    /// Darker, until the bright colour can be seen rising in it. Beside a plate that is nearly black only a lighter one can.
    private static func deep(_ plate: RGB, _ part: Double) -> RGB {
        for part in stride(from: part, through: 1, by: 0.02) {
            let deep = plate.mixed(with: .black, part)
            if deep.contrast(with: plate) >= 1.5 { return deep }
        }
        for part in stride(from: 0.1, through: 0.4, by: 0.02) {
            let deep = plate.mixed(with: .white, part)
            if deep.contrast(with: plate) >= 1.5 { return deep }
        }
        return plate
    }

    /// The deep colours of the drawings.
    private static let drawn: [WorkoutColors: ColorPair] = [
        .red: ColorPair(0x7A1822, 0x5A151D), .blue: ColorPair(0x0C2E70, 0x122C5E),
        .yellow: ColorPair(0x3D2E00, 0x3D2E00), .green: ColorPair(0x064726, 0x0B4326),
    ]
}
