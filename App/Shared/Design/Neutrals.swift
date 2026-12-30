import SwiftUI
import UIKit

/// The colours that belong to no workout, as numbers (docs/DESIGN.md 2.1 and 2.3). Views use the names in `Theme`; the
/// numbers are for pictures that are drawn away from the main thread, for the widget and for tests.
enum Neutrals {
    static let page = ColorPair(0xFDFBF9, 0x0F0E0E)
    static let surface = ColorPair(0xFFFFFF, 0x1C1A1A)
    static let sheet = ColorPair(0xFDFBF9, 0x191717)
    static let soft = ColorPair(0xF3EFEC, 0x262323)
    static let sheetSoft = ColorPair(0xF3EFEC, 0x2B2828)
    static let soft2 = ColorPair(0xE9E3DF, 0x343030, strong: (0xB9AFAA, 0x6E6562))
    static let line = ColorPair(0xEAE4E0, 0x2E2A2A, strong: (0xB9AFAA, 0x6E6562))
    static let sheetLine = ColorPair(0xEAE4E0, 0x353030, strong: (0xB9AFAA, 0x6E6562))
    static let chosenSegment = ColorPair(0xFFFFFF, 0x4A4444)
    static let ink = ColorPair(0x211B1A, 0xF7F3F1, strong: (0x000000, 0xFFFFFF))
    static let sub = ColorPair(0x6A605D, 0xB6ADA9, strong: (0x4A4240, 0xD8D0CC))
    static let faint = ColorPair(0xB9AFAA, 0x6E6562, strong: (0x6A605D, 0xB6ADA9))
    static let destructive = ColorPair(0xC1121F, 0xFF7A74, strong: (0x8E0A14, 0xFFB3AE))

    /// The person and the machines.
    enum Person {
        static let skin = ColorPair(0xFFFDFB, 0xDAD5D3)
        static let skinShade = ColorPair(0xEDE3DE, 0xB5AEAC)
        static let outline = ColorPair(0x352826, 0x0F0C0C, strong: (0x000000, 0x000000))
        static let cloth = ColorPair(0x5B4844, 0x5F5654)
        static let machineDark = ColorPair(0xA9A3A5, 0x6B6567, strong: (0x7C7678, 0x9A9496))
        static let machineLight = ColorPair(0xCBC6C7, 0x8B8587)
        static let weight = ColorPair(0x5A5254, 0xB7B1B2)
        static let weightLight = ColorPair(0x8B8385, 0x8E888A)
    }

    /// The body map.
    enum Body {
        static let skin = ColorPair(0xEFE8E3, 0x3F3938)
        static let hair = ColorPair(0x8D7C77, 0x857B78)
        /// Untrained, then 1–4, 5–7, 8–10, 11 and more sets in 7 days.
        static let steps = [
            ColorPair(0xDED5CF, 0x5C5452), ColorPair(0x7CC1C8, 0x3E8F99), ColorPair(0x3C9BA5, 0x66BAC4),
            ColorPair(0x0E6E79, 0x9BDDE4), ColorPair(0x053E46, 0xDDF8FA),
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
