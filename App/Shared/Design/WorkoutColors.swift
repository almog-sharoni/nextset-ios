import SwiftUI

/// The colours of one workout (docs/DESIGN.md 2.2): nine roles made from the plate colour of its plan day, or petrol
/// where no workout is meant.
///
/// A screen of a workout sets them once; every own part below takes them from the environment:
///
/// ```swift
/// WorkoutScreen()
///     .workoutColors(WorkoutColors(hex: workout.colorHex))
/// ```
///
/// Without that a part is petrol. To draw something yourself: `@Environment(\.workoutColors) private var colors`, then
/// `colors.tint`, `colors.edge`, …
struct WorkoutColors: Hashable, Sendable {
    /// Plate behind the person.
    let discPair: ColorPair
    /// Ring of that plate, waiting plates on the bar.
    let rimPair: ColorPair
    /// Main button, chosen answer, switch.
    let platePair: ColorPair
    /// Text on `plate`.
    let onPlatePair: ColorPair
    /// Links, Undo, ticks.
    let textPair: ColorPair
    /// Fill of the current set and row.
    let tintPair: ColorPair
    /// Rest ring, outline of the current set, chart line, cursor. Never draw a thin line in `plate`.
    let edgePair: ColorPair
    /// Working muscle of the person.
    let musclePair: ColorPair
    /// Helping muscle.
    let helperPair: ColorPair

    var disc: Color { discPair.color }
    var rim: Color { rimPair.color }
    var plate: Color { platePair.color }
    var onPlate: Color { onPlatePair.color }
    var text: Color { textPair.color }
    var tint: Color { tintPair.color }
    var edge: Color { edgePair.color }
    var muscle: Color { musclePair.color }
    var helper: Color { helperPair.color }

    /// The colours of a stored plate colour (`PlanDayRecord.colorHex`, `WorkoutRecord.colorHex`): one of the ten fixed
    /// sets, or a set derived from the user's own colour. Text that is no colour, such as the empty one of a workout
    /// without a plan day, gives ``petrol``.
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "#" }.uppercased()
        if let fixed = Self.fixed[digits] {
            self = fixed
        } else if digits.count == 6 || digits.count == 8, let value = UInt32(digits.prefix(6), radix: 16) {
            self.init(derivedFrom: RGB(value))
        } else if digits.count == 3, UInt32(digits, radix: 16) != nil, let value = UInt32(digits.map { "\($0)\($0)" }.joined(), radix: 16) {
            self.init(derivedFrom: RGB(value))
        } else {
            self = .petrol
        }
    }

    private init(
        disc: ColorPair, rim: ColorPair, plate: ColorPair, onPlate: ColorPair = ColorPair(0xFFFFFF, 0xFFFFFF),
        text: ColorPair, tint: ColorPair, edge: ColorPair, muscle: ColorPair, helper: ColorPair
    ) {
        /// With Increase Contrast letters and lines go a third of the way to black or white.
        func strong(_ pair: ColorPair) -> ColorPair {
            ColorPair(pair.light, pair.dark, strong: (pair.light.mixed(with: .black, 0.35), pair.dark.mixed(with: .white, 0.35)))
        }
        discPair = disc
        rimPair = ColorPair(rim.light, rim.dark, strong: (edge.light, edge.dark))
        platePair = plate
        onPlatePair = onPlate
        textPair = strong(text)
        tintPair = tint
        edgePair = strong(edge)
        // The person has light skin in both appearances: the muscle stands out by getting darker.
        let darkMuscle = muscle.light.mixed(with: .black, 0.35)
        musclePair = ColorPair(muscle.light, muscle.dark, strong: (darkMuscle, darkMuscle))
        helperPair = helper
    }

    // MARK: The fixed sets

    /// No workout: Progress, library, settings, first start, rest day.
    static let petrol = WorkoutColors(
        disc: .init(0xDFEFF0, 0x122C2F), rim: .init(0xC4DFE1, 0x1D474C), plate: .init(0x0D6F79, 0x157A85),
        text: .init(0x0C656F, 0x86D3DB), tint: .init(0xE6F1F2, 0x192A2C), edge: .init(0x0D6F79, 0x86D3DB),
        muscle: .init(0x12818C, 0x40B6C2), helper: .init(0x93CBD0, 0x82AFB4)
    )
    /// Upper A of the example plan.
    static let red = WorkoutColors(
        disc: .init(0xFBE3DE, 0x34191B), rim: .init(0xF5D0C9, 0x522529), plate: .init(0xC8202F, 0xD6303E),
        text: .init(0xAD1A28, 0xFF9C98), tint: .init(0xFBECE9, 0x35201F), edge: .init(0xC8202F, 0xFF9C98),
        muscle: .init(0xC8202F, 0xEE4A55), helper: .init(0xEC9F9E, 0xDB8A89)
    )
    /// Lower A.
    static let blue = WorkoutColors(
        disc: .init(0xDFE9FB, 0x162544), rim: .init(0xC8D9F6, 0x22396A), plate: .init(0x1550C0, 0x2F69DB),
        text: .init(0x1549AB, 0xA3C1FF), tint: .init(0xE9F0FC, 0x1D2739), edge: .init(0x1550C0, 0xA3C1FF),
        muscle: .init(0x1550C0, 0x5C93FF), helper: .init(0x94B4EC, 0x8AA6DD)
    )
    /// Upper B.
    static let yellow = WorkoutColors(
        disc: .init(0xFCEFC8, 0x352A0D), rim: .init(0xF5DF9C, 0x564413), plate: .init(0xF4B400, 0xF4B400),
        onPlate: .init(0x2A1F00, 0x2A1F00),
        text: .init(0x795600, 0xFFD25E), tint: .init(0xFBF1D6, 0x322A17), edge: .init(0xB88400, 0xFFD25E),
        muscle: .init(0xEDA800, 0xFFC52E), helper: .init(0xF9D980, 0xD6B768)
    )
    /// Lower B.
    static let green = WorkoutColors(
        disc: .init(0xDDF0E3, 0x132D1D), rim: .init(0xC0E0CB, 0x1F4B30), plate: .init(0x0B7A3E, 0x178449),
        text: .init(0x0A6937, 0x86DBA6), tint: .init(0xE6F3EA, 0x1A2B20), edge: .init(0x0B7A3E, 0x86DBA6),
        muscle: .init(0x0B7A3E, 0x35BD73), helper: .init(0x90CBA7, 0x83B897)
    )

    /// The ten plate colours the app offers, by the stored hex.
    static let fixed: [String: WorkoutColors] = [
        "C8202F": .red, "1550C0": .blue, "F4B400": .yellow, "0B7A3E": .green,
        "6F42C1": WorkoutColors(
            disc: .init(0xEBE5F6, 0x271B3B), rim: .init(0xDBD0F0, 0x352356), plate: .init(0x6F42C1, 0x8059C8),
            text: .init(0x6F42C1, 0xBAA4E1), tint: .init(0xF1ECF9, 0x292035), edge: .init(0x6F42C1, 0xBAA4E1),
            muscle: .init(0x6F42C1, 0xA386D7), helper: .init(0xBEAAE3, 0x9882BE)
        ),
        "E8590C": WorkoutColors(
            disc: .init(0xFCE8DD, 0x45210E), rim: .init(0xF9D6C2, 0x662C0D), plate: .init(0xC34B0A, 0xC34B0A),
            text: .init(0xB04409, 0xF3A981), tint: .init(0xFDEEE7, 0x3D2418), edge: .init(0xC34B0A, 0xF3A981),
            muscle: .init(0xC34B0A, 0xEB6D29), helper: .init(0xF5B492, 0xD08E69)
        ),
        "0E8C8C": WorkoutColors(
            disc: .init(0xDDEFEF, 0x0F2E2E), rim: .init(0xC3E2E2, 0x0F4040), plate: .init(0x0D8181, 0x0D8181),
            text: .init(0x0B7070, 0x82C3C3), tint: .init(0xE7F4F4, 0x1A2C2C), edge: .init(0x0D8181, 0x82C3C3),
            muscle: .init(0x0D8181, 0x3EA3A3), helper: .init(0x93CBCB, 0x6AA5A5)
        ),
        "D6336C": WorkoutColors(
            disc: .init(0xF9E2EA, 0x411726), rim: .init(0xF5CCDA, 0x5F1D34), plate: .init(0xD6336C, 0xD6336C),
            text: .init(0xBC2D5F, 0xEB9DB8), tint: .init(0xFBEBF0, 0x3A1E27), edge: .init(0xCD3168, 0xEB9DB8),
            muscle: .init(0xD6336C, 0xE16C95), helper: .init(0xEDA3BD, 0xC77C96)
        ),
        "495057": WorkoutColors(
            disc: .init(0xE6E7E7, 0x1E1F20), rim: .init(0xD2D3D5, 0x26282B), plate: .init(0x495057, 0x666C72),
            text: .init(0x495057, 0xAFB2B5), tint: .init(0xEDEEEE, 0x232324), edge: .init(0x495057, 0xAFB2B5),
            muscle: .init(0x495057, 0x92969A), helper: .init(0xADB0B3, 0x86898D)
        ),
        "8B5E34": WorkoutColors(
            disc: .init(0xEFE8E3, 0x2E2218), rim: .init(0xE2D7CC, 0x412E1D), plate: .init(0x8B5E34, 0x90643C),
            text: .init(0x855A32, 0xC7B29E), tint: .init(0xF3EFEB, 0x2E251E), edge: .init(0x8B5E34, 0xC7B29E),
            muscle: .init(0x8B5E34, 0xAB8B6D), helper: .init(0xCBB7A4, 0xA58F7C)
        ),
    ]

    // MARK: A colour the user picked

    /// The rule of docs/DESIGN.md 2.2 for any other colour: mixed with white or the dark page, then darkened (light) or
    /// lightened (dark) in steps of 4 % until the contrast limits hold. A colour too light for a white label keeps its
    /// light and gets the dark label, like the yellow plate.
    init(derivedFrom base: RGB) {
        func until(_ start: RGB, towards end: RGB, _ holds: (RGB) -> Bool) -> RGB {
            for step in 0...25 {
                let mixed = start.mixed(with: end, Double(step) * 0.04)
                if holds(mixed) { return mixed }
            }
            return end
        }
        let white = RGB.white, page = RGB(0xFDFBF9), darkPage = RGB(0x0F0E0E), darkLabel = RGB(0x2A1F00)
        let isLight = base.contrast(with: darkLabel) >= 4.5 && base.luminance > 0.4
        let plate = isLight ? base : until(base, towards: .black) { $0.contrast(with: white) >= 4.6 }
        let darkPlate = isLight ? base : until(plate, towards: .white) { $0.contrast(with: darkPage) >= 3.6 || $0.contrast(with: white) < 4.65 }
        let label = isLight ? darkLabel : white
        let tint = base.mixed(with: white, 0.90), darkTint = base.mixed(with: RGB(0x1C1A1A), 0.84)
        let darkText = until(base, towards: .white) { $0.contrast(with: darkTint) >= 7 }
        self.init(
            disc: ColorPair(base.mixed(with: white, 0.86), base.mixed(with: darkPage, 0.75)),
            rim: ColorPair(base.mixed(with: white, 0.75), base.mixed(with: darkPage, 0.60)),
            plate: ColorPair(plate, darkPlate),
            onPlate: ColorPair(label, label),
            text: ColorPair(until(base, towards: .black) { $0.contrast(with: page) >= 5.5 && $0.contrast(with: tint) >= 4.6 }, darkText),
            tint: ColorPair(tint, darkTint),
            edge: ColorPair(until(base, towards: .black) { $0.contrast(with: page) >= 3.2 }, darkText),
            muscle: ColorPair(plate, until(base, towards: .white) { $0.contrast(with: darkPage) >= 6 }),
            helper: ColorPair(base.mixed(with: white, 0.55), base.mixed(with: white, 0.45).mixed(with: darkPage, 0.15))
        )
    }
}

extension EnvironmentValues {
    /// The colours of the workout this part of the screen belongs to; petrol for none.
    @Entry var workoutColors: WorkoutColors = .petrol
}

extension View {
    /// Gives everything below the colours of a workout, and tints the system parts (switches, links, cursors) with them.
    func workoutColors(_ colors: WorkoutColors) -> some View {
        environment(\.workoutColors, colors)
            .tint(colors.text)
    }
}
