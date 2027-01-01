import SwiftUI
import UIKit

/// The colours that belong to no workout, as numbers (docs/DESIGN.md 2.1 and 2.3). Views use the names in `Theme`; the
/// numbers are for pictures that are drawn away from the main thread, for the widget and for tests.
enum Neutrals {
    static let page = ColorPair(0xFFFFFF, 0x0B0D11)
    static let surface = ColorPair(0xF4F6F8, 0x181C22)
    static let sheet = ColorPair(0xFFFFFF, 0x14171C)
    static let soft = ColorPair(0xEEF1F4, 0x21262E)
    static let soft2 = ColorPair(0xDEE3E9, 0x323944, strong: (0xA7B0BC, 0x66707E))
    static let line = ColorPair(0xE5E9EE, 0x272D36, strong: (0xA7B0BC, 0x66707E))
    static let chosenSegment = ColorPair(0xFFFFFF, 0x454E5B)
    static let ink = ColorPair(0x0D1117, 0xF4F7FA, strong: (0x000000, 0xFFFFFF))
    static let sub = ColorPair(0x57606C, 0xA8B1BE, strong: (0x3A424E, 0xD3DAE3))
    static let faint = ColorPair(0xA7B0BC, 0x66707E, strong: (0x57606C, 0xA8B1BE))
    static let destructive = ColorPair(0xC4003A, 0xFF8AA0, strong: (0x8E002A, 0xFFB9C6))
    /// Home Screen widgets: the page in light; in dark a step above it, so that they have an edge on a black wallpaper.
    static let widget = ColorPair(0xFFFFFF, 0x181C22)
    /// What floats over the page: the message with Undo.
    static let floating = ColorPair(0xFFFFFF, 0x21262E)

    /// The person and the machines.
    enum Person {
        static let skin = ColorPair(0xFFFFFF, 0xDDE3E9)
        static let skinShade = ColorPair(0xDFE5EB, 0xAEB8C3)
        static let outline = ColorPair(0x0D1117, 0x0B0D11, strong: (0x000000, 0x000000))
        static let cloth = ColorPair(0x2A323D, 0x525D6B)
        /// A machine on the page; on a disc it has the colours of `WorkoutColors`.
        static let machine = ColorPair(0xAFB8C3, 0x7E8997, strong: (0x8A95A3, 0x9AA5B3))
        static let machineDark = ColorPair(0x8A95A3, 0x5B6573, strong: (0x646E7B, 0x7E8997))
        static let weight = ColorPair(0x3A434F, 0xB4BECA)
        static let weightLight = ColorPair(0x7B8695, 0x8792A0)
    }

    /// The body map.
    enum Body {
        static let skin = ColorPair(0xEBEFF3, 0x262C35)
        static let hair = ColorPair(0x4A5563, 0x6B7685)
        /// Untrained, then 1–4, 5–7, 8–10, 11 and more sets in 7 days.
        static let steps = [
            ColorPair(0xD3DAE2, 0x3A434F), ColorPair(0x40C989, 0x0E6F49), ColorPair(0x0DA569, 0x159663), ColorPair(0x058553, 0x1EC381), ColorPair(0x00663E, 0x5CF2B5),
        ]
    }
}

extension ColorPair {
    /// This colour on a page and `raised` on a sheet. In dark appearance a sheet is a little lighter than the page, and
    /// what lies on it follows; the system tells a view that it is on a sheet.
    func color(onSheet raised: ColorPair) -> Color {
        Color(uiColor: UIColor { traits in
            (traits.userInterfaceLevel == .elevated ? raised : self).value(ColorMode(traits)).uiColor
        })
    }
}
