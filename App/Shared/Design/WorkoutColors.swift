import SwiftUI
import UIKit

/// The colours of one workout (docs/DESIGN.md 2.2): the roles of the chosen palette, made from the plate colour of its
/// plan day, or ``plain`` where no workout is meant.
///
/// A screen of a workout sets them once; every own part below takes them from the environment:
///
/// ```swift
/// WorkoutScreen()
///     .workoutColors(WorkoutColors(hex: workout.colorHex))
/// ```
///
/// Without that a part is plain: black (white in dark). To draw something yourself:
/// `@Environment(\.workoutColors) private var colors`, then `colors.tint`, `colors.edge`, …
///
/// The stored hex of a plan day or a workout (`#C8202F`, …) is only its identity: what is drawn comes from here, so
/// that old data, old backups and the widgets have the new colours without any change to the data.
struct WorkoutColors: Hashable, Sendable {
    /// Plate behind the person.
    let discPair: ColorPair
    /// Ring of that plate.
    let rimPair: ColorPair
    /// Plates of the bar that are still to do, and the empty part of a progress ring.
    let waitingPair: ColorPair
    /// Fill of the current set and row.
    let tintPair: ColorPair
    /// The part of the block that fills up in the rest.
    let brightPair: ColorPair
    /// Text on `bright`.
    let onBrightPair: ColorPair
    /// The colour block when the rest starts.
    let deepPair: ColorPair
    /// Text on `deep`.
    let onDeepPair: ColorPair
    /// Small full marks: plate of a done workout, switch on, dot.
    let platePair: ColorPair
    /// Tick on `plate`.
    let onPlatePair: ColorPair
    /// The colour block while lifting.
    let liftPair: ColorPair
    /// Text on `lift`.
    let onLiftPair: ColorPair
    /// Main button and chosen answer.
    let buttonPair: ColorPair
    /// Text on `button`.
    let onButtonPair: ColorPair
    /// Links, ticks, small words in colour.
    let textPair: ColorPair
    /// Chart line, rings, cursor, outline. Never draw a thin line in `plate`.
    let edgePair: ColorPair
    /// The very large number on the page; large digits only.
    let printedPair: ColorPair
    /// Band behind the lower half of that number, like a highlighter; none for most colours.
    let markMark: ColorMark
    /// 1.5 pt line around a small plate that is close to the page colour; none for most colours.
    let plateEdgeMark: ColorMark
    /// Working muscle of the person.
    let musclePair: ColorPair
    /// Helping muscle.
    let helperPair: ColorPair
    /// Machine on the disc.
    let machinePair: ColorPair
    /// Dark parts of it.
    let machineDarkPair: ColorPair

    var disc: Color { discPair.color }
    var rim: Color { rimPair.color }
    var waiting: Color { waitingPair.color }
    var tint: Color { tintPair.color }
    var bright: Color { brightPair.color }
    var onBright: Color { onBrightPair.color }
    var deep: Color { deepPair.color }
    var onDeep: Color { onDeepPair.color }
    var plate: Color { platePair.color }
    var onPlate: Color { onPlatePair.color }
    var lift: Color { liftPair.color }
    var onLift: Color { onLiftPair.color }
    var button: Color { buttonPair.color }
    var onButton: Color { onButtonPair.color }
    var text: Color { textPair.color }
    var edge: Color { edgePair.color }
    var printed: Color { printedPair.color }
    var mark: Color { markMark.color }
    var plateEdge: Color { plateEdgeMark.color }
    var muscle: Color { musclePair.color }
    var helper: Color { helperPair.color }
    var machine: Color { machinePair.color }
    var machineDark: Color { machineDarkPair.color }

    /// The fill and the words of a chosen chip or day. Without a workout `tint` is the fill of everything that can be
    /// tapped, so the chosen one is full.
    var chosenFill: Color { self == .plain ? button : tint }
    var chosenText: Color { self == .plain ? onButton : text }
    /// The disc of a picture on a row filled with `tint`: a step stronger than the row.
    var currentDisc: Color { self == .plain ? rim : waiting }

    /// The colours of a stored plate colour (`PlanDayRecord.colorHex`, `WorkoutRecord.colorHex`): one of the ten fixed
    /// sets, or a set derived from the user's own colour. Text that is no colour, such as the empty one of a workout
    /// without a plan day, gives ``plain``.
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "#" }.uppercased()
        if let fixed = Self.fixed[digits] {
            self = fixed
        } else if digits == Self.withoutPlanHex {
            self = .plain
        } else if digits.count == 6 || digits.count == 8, let value = UInt32(digits.prefix(6), radix: 16) {
            self.init(derivedFrom: RGB(value))
        } else if digits.count == 3, UInt32(digits, radix: 16) != nil, let value = UInt32(digits.map { "\($0)\($0)" }.joined(), radix: 16) {
            self.init(derivedFrom: RGB(value))
        } else {
            self = .plain
        }
    }

    /// The roles of one appearance, by the names of the palette (there `bright` and `deep` are `blockBright` and
    /// `blockDeep`).
    private struct Face {
        var disc, rim, waiting, tint: UInt32
        var bright, onBright, deep, onDeep: UInt32
        var plate, onPlate, lift, onLift, button, onButton: UInt32
        var text, edge, printed: UInt32
        var mark, plateEdge: UInt32?
        var muscle, helper, machine, machineDark: UInt32
    }

    private init(light: Face, dark: Face) {
        func pair(_ role: KeyPath<Face, UInt32>) -> ColorPair {
            ColorPair(light[keyPath: role], dark[keyPath: role])
        }
        /// With Increase Contrast letters and lines go a third of the way to black or white.
        func strong(_ role: KeyPath<Face, UInt32>) -> ColorPair {
            let normal = pair(role)
            return ColorPair(normal.light, normal.dark, strong: (normal.light.mixed(with: .black, 0.35), normal.dark.mixed(with: .white, 0.35)))
        }
        discPair = pair(\.disc)
        let edge = strong(\.edge)
        rimPair = ColorPair(pair(\.rim).light, pair(\.rim).dark, strong: (edge.strongLight, edge.strongDark))
        waitingPair = pair(\.waiting)
        tintPair = pair(\.tint)
        brightPair = pair(\.bright)
        onBrightPair = pair(\.onBright)
        deepPair = pair(\.deep)
        onDeepPair = pair(\.onDeep)
        platePair = pair(\.plate)
        onPlatePair = pair(\.onPlate)
        liftPair = pair(\.lift)
        onLiftPair = pair(\.onLift)
        buttonPair = pair(\.button)
        onButtonPair = pair(\.onButton)
        textPair = strong(\.text)
        edgePair = edge
        printedPair = strong(\.printed)
        markMark = ColorMark(light: light.mark, dark: dark.mark)
        plateEdgeMark = ColorMark(light: light.plateEdge, dark: dark.plateEdge)
        // The person has light skin in both appearances: the muscle stands out by getting darker.
        let muscle = pair(\.muscle)
        let darkMuscle = muscle.light.mixed(with: .black, 0.35)
        musclePair = ColorPair(muscle.light, muscle.dark, strong: (darkMuscle, darkMuscle))
        helperPair = pair(\.helper)
        machinePair = pair(\.machine)
        machineDarkPair = pair(\.machineDark)
    }

    // MARK: The fixed sets

    /// No workout: Progress, library, settings, first start, rest day. The controls are black (white in dark); the muscles
    /// of a person are green.
    static let plain = WorkoutColors(
        light: Face(
            disc: 0xEEF1F4, rim: 0xCBD2DA, waiting: 0x939599, tint: 0xEEF1F4,
            bright: 0x0D1117, onBright: 0xFFFFFF, deep: 0x000000, onDeep: 0xFFFFFF,
            plate: 0x0D1117, onPlate: 0xFFFFFF, lift: 0x0D1117, onLift: 0xFFFFFF, button: 0x0D1117, onButton: 0xFFFFFF,
            text: 0x0D1117, edge: 0x0D1117, printed: 0x0D1117, mark: nil, plateEdge: nil,
            muscle: 0x00945A, helper: 0xA1CFB2, machine: 0xA1AAB4, machineDark: 0x707780
        ),
        dark: Face(
            disc: 0x1A1F26, rim: 0x3E4753, waiting: 0x616468, tint: 0x21262E,
            bright: 0xF4F7FA, onBright: 0x0D1117, deep: 0x2A313B, onDeep: 0xF4F7FA,
            plate: 0xF4F7FA, onPlate: 0x0D1117, lift: 0xF4F7FA, onLift: 0x0D1117, button: 0xF4F7FA, onButton: 0x0D1117,
            text: 0xF4F7FA, edge: 0xF4F7FA, printed: 0xF4F7FA, mark: nil, plateEdge: nil,
            muscle: 0x00A366, helper: 0x92C7AD, machine: 0x7E8997, machineDark: 0x5E6773
        )
    )
    /// Upper A of the example plan.
    static let red = WorkoutColors(
        light: Face(
            disc: 0xFFEAE9, rim: 0xFF2E4C, waiting: 0xFFBEBC, tint: 0xFFEFEE,
            bright: 0xFF2E4C, onBright: 0x1E0006, deep: 0x5C0822, onDeep: 0xFFE9EC,
            plate: 0xFF2E4C, onPlate: 0x1E0006, lift: 0xFF2E4C, onLift: 0x1E0006, button: 0xFF2E4C, onButton: 0x1E0006,
            text: 0xD02340, edge: 0xFF2E4C, printed: 0xFF2E4C, mark: nil, plateEdge: nil,
            muscle: 0xFF2E4C, helper: 0xFEB5B4, machine: 0x9DA5B0, machineDark: 0x6D747E
        ),
        dark: Face(
            disc: 0x26161A, rim: 0xFF3D58, waiting: 0x68272E, tint: 0x34242A,
            bright: 0xFF3D58, onBright: 0x1E0006, deep: 0x4A0719, onDeep: 0xFFE9EC,
            plate: 0xFF3D58, onPlate: 0x1E0006, lift: 0xFF3D58, onLift: 0x1E0006, button: 0xFF3D58, onButton: 0x1E0006,
            text: 0xFE5767, edge: 0xFF3D58, printed: 0xFF3D58, mark: nil, plateEdge: nil,
            muscle: 0xFF3D58, helper: 0xF6A4A7, machine: 0x7E8997, machineDark: 0x63646E
        )
    )
    /// Lower A.
    static let blue = WorkoutColors(
        light: Face(
            disc: 0xE2EBFF, rim: 0x2456FF, waiting: 0xA6C2FF, tint: 0xE9F0FF,
            bright: 0x2456FF, onBright: 0xFFFFFF, deep: 0x0B2272, onDeep: 0xEAF0FF,
            plate: 0x2456FF, onPlate: 0xFFFFFF, lift: 0x2456FF, onLift: 0xFFFFFF, button: 0x2456FF, onButton: 0xFFFFFF,
            text: 0x2456FF, edge: 0x2456FF, printed: 0x2456FF, mark: nil, plateEdge: nil,
            muscle: 0x2456FF, helper: 0x9BBBFE, machine: 0x9DA5B0, machineDark: 0x6D747E
        ),
        dark: Face(
            disc: 0x11182B, rim: 0x3D68FF, waiting: 0x1F326A, tint: 0x1C263B,
            bright: 0x3D68FF, onBright: 0xFFFFFF, deep: 0x12235F, onDeep: 0xEAF0FF,
            plate: 0x3D68FF, onPlate: 0xFFFFFF, lift: 0x3D68FF, onLift: 0xFFFFFF, button: 0x3D68FF, onButton: 0xFFFFFF,
            text: 0x628BFE, edge: 0x3D68FF, printed: 0x3D68FF, mark: nil, plateEdge: nil,
            muscle: 0x4D78FF, helper: 0x99B6F7, machine: 0x7E8997, machineDark: 0x5A6475
        )
    )
    /// Upper B.
    static let yellow = WorkoutColors(
        light: Face(
            disc: 0xFFFAE0, rim: 0xFFD91F, waiting: 0xFFF1BB, tint: 0xFFFCEE,
            bright: 0xFFD91F, onBright: 0x1F1800, deep: 0x16140C, onDeep: 0xFFD91F,
            plate: 0xFFD91F, onPlate: 0x1F1800, lift: 0xFFD91F, onLift: 0x1F1800, button: 0xFFD91F, onButton: 0x1F1800,
            text: 0x0D1117, edge: 0xB58900, printed: 0x0D1117, mark: 0xFFD91F, plateEdge: 0xD9A900,
            muscle: 0xDD6B00, helper: 0xFFC46B, machine: 0xA6AEB9, machineDark: 0x737A83
        ),
        dark: Face(
            disc: 0x1E1B0D, rim: 0xFFDC33, waiting: 0x655B2B, tint: 0x31322B,
            bright: 0xFFDC33, onBright: 0x1F1800, deep: 0x1D1A0C, onDeep: 0xFFDC33,
            plate: 0xFFDC33, onPlate: 0x1F1800, lift: 0xFFDC33, onLift: 0x1F1800, button: 0xFFDC33, onButton: 0x1F1800,
            text: 0xFFDC33, edge: 0xFFDC33, printed: 0xFFDC33, mark: nil, plateEdge: nil,
            muscle: 0xE98A00, helper: 0xEFC079, machine: 0x7E8997, machineDark: 0x5F656A
        )
    )
    /// Lower B.
    static let green = WorkoutColors(
        light: Face(
            disc: 0xE8F8EE, rim: 0x14C27C, waiting: 0xB6E8CA, tint: 0xEDF9F2,
            bright: 0x14C27C, onBright: 0x00170D, deep: 0x05482D, onDeep: 0xE2FBEF,
            plate: 0x14C27C, onPlate: 0x00170D, lift: 0x14C27C, onLift: 0x00170D, button: 0x14C27C, onButton: 0x00170D,
            text: 0x0B7C4F, edge: 0x109E65, printed: 0x11A56A, mark: nil, plateEdge: nil,
            muscle: 0x00945A, helper: 0xA1CFB2, machine: 0xA1AAB4, machineDark: 0x707780
        ),
        dark: Face(
            disc: 0x13211E, rim: 0x1FC985, waiting: 0x1F543E, tint: 0x1F302E,
            bright: 0x1FC985, onBright: 0x00170D, deep: 0x083F2A, onDeep: 0xE2FBEF,
            plate: 0x1FC985, onPlate: 0x00170D, lift: 0x1FC985, onLift: 0x00170D, button: 0x1FC985, onButton: 0x00170D,
            text: 0x1FC985, edge: 0x1FC985, printed: 0x1FC985, mark: nil, plateEdge: nil,
            muscle: 0x00A366, helper: 0x92C7AD, machine: 0x7E8997, machineDark: 0x5B6870
        )
    )

    /// The six other colours a user can choose: fresh versions of the stored ones, made by the rule for a colour of the
    /// user's own from a light and a dark base.
    static let purple = WorkoutColors(derivedFrom: RGB(0x7A1FA8), dark: RGB(0xB57BFF))
    static let orange = WorkoutColors(derivedFrom: RGB(0xFF7A00), dark: RGB(0xFF8A1F))
    static let teal = WorkoutColors(derivedFrom: RGB(0x00B8D9), dark: RGB(0x22C7E6))
    static let pink = WorkoutColors(derivedFrom: RGB(0xF032BE), dark: RGB(0xFF52C8))
    static let slate = WorkoutColors(derivedFrom: RGB(0x5F7291), dark: RGB(0x8496B8))
    static let brown = WorkoutColors(derivedFrom: RGB(0xA8652F), dark: RGB(0x96602F))

    /// What a workout without a plan stores: the petrol the app had before. It is no plate colour, so it is drawn plain
    /// and not derived as a colour of the user's own; old workouts and backups hold it too.
    private static let withoutPlanHex = "0D6F79"

    /// The ten plate colours the app offers, by the stored hex.
    static let fixed: [String: WorkoutColors] = [
        "C8202F": .red, "1550C0": .blue, "F4B400": .yellow, "0B7A3E": .green,
        "6F42C1": .purple, "E8590C": .orange, "0E8C8C": .teal, "D6336C": .pink, "495057": .slate, "8B5E34": .brown,
    ]

    // MARK: A colour the user picked

    /// The rule of docs/DESIGN.md 2.2 for any other colour. The colour itself fills the button, the plate and the ring,
    /// with white words if they reach 4.5 : 1 and nearly black ones otherwise; words, lines and large digits are the
    /// colour darkened (light) or lightened (dark) in steps of 4 % until they reach their limit. A very light colour,
    /// like yellow, writes in `ink`, gets a highlighter behind the large number and an edge around small plates.
    init(derivedFrom base: RGB, dark darkBase: RGB? = nil) {
        func until(_ start: RGB, towards end: RGB, _ holds: (RGB) -> Bool) -> RGB {
            for step in 0...25 {
                let mixed = start.mixed(with: end, Double(step) * 0.04)
                if holds(mixed) { return mixed }
            }
            return end
        }
        func words(on fill: RGB) -> RGB {
            if fill.contrast(with: .white) >= 4.5 { return .white }
            let dyed = fill.mixed(with: .black, 0.88)
            return fill.contrast(with: dyed) >= 4.5 ? dyed : .black
        }
        let page = Neutrals.page.light, darkPage = Neutrals.page.dark
        let isVeryLight = base.luminance > 0.55

        // A fill as pale as the page, or as dark as the dark page, would not be seen.
        let fill = until(base, towards: .black) { $0.contrast(with: page) >= 1.3 }
        let darkFill = until(darkBase ?? base, towards: .white) { $0.contrast(with: darkPage) >= 3 }

        let tint = base.mixed(with: .white, 0.91)
        let text = isVeryLight ? Neutrals.ink.light : until(fill, towards: .black) { $0.contrast(with: page) >= 5.2 && $0.contrast(with: tint) >= 4.6 }
        let edge = until(fill, towards: .black) { $0.contrast(with: page) >= (isVeryLight ? 4.3 : 3.2) }
        let disc = base.mixed(with: .white, 0.88)
        let machine = until(RGB(0x9DA5B0), towards: .black) { $0.contrast(with: disc) >= 2.05 }
        let onFill = words(on: fill).value
        let pageEdge = fill.contrast(with: page) < 2 ? until(fill, towards: .black) { $0.contrast(with: page) >= 2.2 }.value : nil
        let muscle = until(fill, towards: .black) { $0.contrast(with: .white) >= 3 }.value
        let printed = isVeryLight ? Neutrals.ink.light : edge
        let onDeep = isVeryLight ? fill : fill.mixed(with: .white, 0.9)
        let deep = fill.mixed(with: .black, isVeryLight ? 0.9 : 0.62)
        let light = Face(
            disc: disc.value, rim: fill.value, waiting: fill.mixed(with: .white, 0.66).value, tint: tint.value,
            bright: fill.value, onBright: onFill, deep: deep.value, onDeep: onDeep.value,
            plate: fill.value, onPlate: onFill, lift: fill.value, onLift: onFill, button: fill.value, onButton: onFill,
            text: text.value, edge: edge.value, printed: printed.value,
            mark: isVeryLight ? fill.value : nil, plateEdge: pageEdge,
            muscle: muscle, helper: fill.mixed(with: .white, 0.58).value,
            machine: machine.value, machineDark: machine.mixed(with: .black, 0.3).value
        )

        let darkTint = darkFill.mixed(with: darkPage, 0.82)
        let darkText = until(darkFill, towards: .white) { $0.contrast(with: darkTint) >= 4.6 }
        let darkOnFill = words(on: darkFill).value
        let darkDeep = darkFill.mixed(with: .black, isVeryLight ? 0.88 : 0.7)
        let darkOnDeep = isVeryLight ? darkFill : darkFill.mixed(with: .white, 0.9)
        let darkHelper = darkFill.mixed(with: .white, 0.5).mixed(with: darkPage, 0.1)
        let night = Face(
            disc: darkFill.mixed(with: darkPage, 0.89).value, rim: darkFill.value,
            waiting: darkFill.mixed(with: darkPage, 0.62).value, tint: darkTint.value,
            bright: darkFill.value, onBright: darkOnFill, deep: darkDeep.value, onDeep: darkOnDeep.value,
            plate: darkFill.value, onPlate: darkOnFill, lift: darkFill.value, onLift: darkOnFill,
            button: darkFill.value, onButton: darkOnFill,
            text: darkText.value, edge: darkFill.value, printed: darkFill.value,
            mark: nil, plateEdge: nil,
            muscle: darkFill.value, helper: darkHelper.value,
            machine: 0x7E8997, machineDark: 0x5E6773
        )
        self.init(light: light, dark: night)
    }
}

extension EnvironmentValues {
    /// The colours of the workout this part of the screen belongs to; plain for none.
    @Entry var workoutColors: WorkoutColors = .plain
}

extension View {
    /// Gives everything below the colours of a workout, and tints the system parts (switches, links, cursors) with them.
    func workoutColors(_ colors: WorkoutColors) -> some View {
        environment(\.workoutColors, colors)
            .tint(colors.text)
    }
}
