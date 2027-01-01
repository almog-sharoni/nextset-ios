import SwiftUI
import UIKit

/// An opaque sRGB colour as a number: the form in which colours are stored, mixed and drawn away from the main thread.
struct RGB: Hashable, Sendable {
    /// 0xRRGGBB.
    let value: UInt32

    init(_ value: UInt32) {
        self.value = value & 0xFF_FFFF
    }

    static let white = RGB(0xFFFFFF)
    static let black = RGB(0x000000)

    private func channel(_ shift: UInt32) -> Double { Double(value >> shift & 0xFF) }

    /// This colour with `amount` (0…1) of `other` mixed in.
    func mixed(with other: RGB, _ amount: Double) -> RGB {
        func mix(_ shift: UInt32) -> UInt32 {
            let mixed = channel(shift) + (other.channel(shift) - channel(shift)) * amount
            return UInt32(min(max(mixed.rounded(), 0), 255)) << shift
        }
        return RGB(mix(16) | mix(8) | mix(0))
    }

    /// WCAG 2 relative luminance: 0 (black) … 1 (white).
    var luminance: Double {
        func linear(_ shift: UInt32) -> Double {
            let part = channel(shift) / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }

    /// WCAG 2 contrast ratio (1…21).
    func contrast(with other: RGB) -> Double {
        (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
    }

    var color: Color {
        Color(.sRGB, red: channel(16) / 255, green: channel(8) / 255, blue: channel(0) / 255, opacity: 1)
    }

    var uiColor: UIColor {
        UIColor(red: channel(16) / 255, green: channel(8) / 255, blue: channel(0) / 255, alpha: 1)
    }
}

/// Light or dark, with or without Increase Contrast: what decides which value of a colour is drawn.
struct ColorMode: Hashable, Sendable {
    var dark = false
    var increasedContrast = false

    init(dark: Bool = false, increasedContrast: Bool = false) {
        self.dark = dark
        self.increasedContrast = increasedContrast
    }

    init(_ scheme: ColorScheme, _ contrast: ColorSchemeContrast) {
        self.init(dark: scheme == .dark, increasedContrast: contrast == .increased)
    }

    init(_ traits: UITraitCollection) {
        self.init(dark: traits.userInterfaceStyle == .dark, increasedContrast: traits.accessibilityContrast == .high)
    }
}

/// A colour with its light and dark value, and stronger ones for Increase Contrast.
struct ColorPair: Hashable, Sendable {
    let light: RGB
    let dark: RGB
    /// The value with Increase Contrast; the normal one when left out.
    let strongLight: RGB
    let strongDark: RGB

    init(_ light: RGB, _ dark: RGB, strong: (light: RGB, dark: RGB)? = nil) {
        self.light = light
        self.dark = dark
        strongLight = strong?.light ?? light
        strongDark = strong?.dark ?? dark
    }

    init(_ light: UInt32, _ dark: UInt32, strong: (light: UInt32, dark: UInt32)? = nil) {
        self.init(RGB(light), RGB(dark), strong: strong.map { (RGB($0.light), RGB($0.dark)) })
    }

    func value(_ mode: ColorMode) -> RGB {
        switch (mode.dark, mode.increasedContrast) {
        case (false, false): light
        case (true, false): dark
        case (false, true): strongLight
        case (true, true): strongDark
        }
    }

    /// The colour that follows the appearance of the screen.
    var color: Color { Color(uiColor: uiColor) }

    var uiColor: UIColor {
        UIColor { traits in value(ColorMode(traits)).uiColor }
    }
}

/// A colour that only some appearances have, such as the edge of a pale plate: nothing where there is none.
struct ColorMark: Hashable, Sendable {
    let light: RGB?
    let dark: RGB?

    init(light: UInt32?, dark: UInt32?) {
        self.light = light.map { RGB($0) }
        self.dark = dark.map { RGB($0) }
    }

    func value(_ mode: ColorMode) -> RGB? {
        mode.dark ? dark : light
    }

    var color: Color {
        Color(uiColor: UIColor { traits in value(ColorMode(traits))?.uiColor ?? .clear })
    }
}
