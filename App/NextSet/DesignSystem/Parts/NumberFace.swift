import CoreText
import SwiftUI
import UIKit

/// Very large digits as outlines of the rounded system font.
///
/// A `Text` that gets less room than it asks for is shrunk or cut, and an iPhone once cut the last digit that way. An
/// outline has no frame it must fit into: its width is known beforehand (``width(of:spacing:)``), the size is worked out
/// from it, and moving or scaling it needs no layout.
@MainActor
enum NumberFace {
    enum Spacing: Hashable, Sendable {
        /// Digits as they are: a "1" is narrow. For reps.
        case natural
        /// Every digit gets the same room, and nothing moves while the number runs. For the clock.
        case even
    }

    /// Height of the digits at size 1. The drawings were made with a font whose digits are a little taller than the
    /// system's: with this, "190" is as tall as the 190 of the drawings.
    static let digitHeight: CGFloat = 0.727
    private static let tracking: CGFloat = -0.03

    private struct Key: Hashable {
        let text: String
        let spacing: Spacing
    }

    private struct Outline {
        let path: CGPath
        let width: CGFloat
    }

    private static var outlines: [Key: Outline] = [:]

    private static let font: CTFont = {
        let plain = UIFont.systemFont(ofSize: 100, weight: .regular)
        let rounded = plain.fontDescriptor.withDesign(.rounded) ?? plain.fontDescriptor
        return UIFont(descriptor: rounded, size: 100) as CTFont
    }()

    /// Width of the ink of `text` at size 1; with even spacing the width of all its cells.
    static func width(of text: String, spacing: Spacing = .natural) -> Double { Double(outline(text, spacing).width) }

    /// The outline at `size`. The middle of the digits is at 0, 0.
    static func path(_ text: String, size: Double, spacing: Spacing = .natural) -> Path {
        Path(outline(text, spacing).path).applying(CGAffineTransform(scaleX: size, y: size))
    }

    private static func outline(_ text: String, _ spacing: Spacing) -> Outline {
        let key = Key(text: text, spacing: spacing)
        if let known = outlines[key] { return known }
        let made = make(text, spacing)
        // 101 numbers, and the seconds of some rests.
        if outlines.count > 2_000 { outlines.removeAll() }
        outlines[key] = made
        return made
    }

    private static func glyph(_ character: Character) -> (path: CGPath, advance: CGFloat) {
        let units = Array(String(character).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count)
        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advance, 1)
        return (CTFontCreatePathForGlyph(font, glyphs[0], nil) ?? CGPath(rect: .zero, transform: nil), advance.width)
    }

    private static func make(_ text: String, _ spacing: Spacing) -> Outline {
        let digits = text.filter(\.isNumber)
        let cell = spacing == .even ? "0123456789".map { glyph($0).advance }.max() ?? 0 : 0
        // The digits' own height, measured on a flat one.
        let height = glyph("1").path.boundingBoxOfPath.height
        let joined = CGMutablePath()
        var x: CGFloat = 0
        for character in text {
            let (path, advance) = glyph(character)
            let isDigit = character.isNumber
            let room = spacing == .even && isDigit ? cell : advance
            var place = CGAffineTransform(translationX: x + (room - advance) / 2, y: 0)
            if character == ":" {
                // The colon stands on the line of the text; between tall digits it belongs in their middle.
                place = place.translatedBy(x: 0, y: height / 2 - path.boundingBoxOfPath.midY)
            }
            joined.addPath(path, transform: place)
            x += room + tracking * 100
        }
        x -= tracking * 100
        guard !digits.isEmpty, !joined.isEmpty else { return Outline(path: joined, width: 0.001) }
        let ink = joined.boundingBoxOfPath
        let middle = spacing == .even ? x / 2 : ink.midX
        // Up is down on the screen. 100 is the size it was made at.
        let scale = digitHeight / height
        var onScreen = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: -middle * scale, ty: height / 2 * scale)
        let path = joined.copy(using: &onScreen) ?? joined
        return Outline(path: path, width: (spacing == .even ? x : ink.width) * scale)
    }
}

/// Draws an outline of ``NumberFace`` around the middle of its frame, whatever the size of the frame.
struct NumberShape: Shape {
    let outline: Path

    /// Digits are never turned round, also where the page reads from the right.
    nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    nonisolated func path(in rect: CGRect) -> Path {
        outline.applying(CGAffineTransform(translationX: rect.midX, y: rect.midY))
    }
}
