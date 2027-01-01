import SwiftUI
import Testing
@testable import NextSet

/// The digits of the dial and the clock: real outlines of the real font, on every width of an iPhone.
@MainActor
@Suite("Dial and print block: digits and colours")
struct NumberFaceTests {
    private nonisolated static let widths: [Double] = [375, 390, 393, 402, 420, 430, 440]
    private static let looks: [(size: Double, side: Double, inset: Double)] = [(190, 54, 46), (146, 46, 46), (172, 50, 46), (108, 42, 46), (160, 50, 46), (90, 42, 46)]

    @Test("No number from 0 to 100 is cut or touches its neighbour, wherever the row stands", arguments: widths)
    func digitsNeverCut(width: Double) {
        for look in Self.looks {
            let row = DialRow(width: width, size: look.size, sideSize: look.side, inset: look.inset)
            let units = (0...100).map { NumberFace.width(of: String($0)) }
            for step in 0...2_000 {
                let position = Double(step) / 20, nearest = Int(position.rounded())
                var last = -Double.infinity
                for number in max(0, nearest - 2)...min(100, nearest + 2) {
                    let distance = Double(number) - position
                    guard row.opacity(distance: distance) >= 0.5 else { continue }
                    let half: Double = units[number] * row.size(distance: distance, unitWidth: units[number]) / 2
                    let x: Double = row.x(distance: distance)
                    #expect(x - half >= 4 || abs(distance) > 1, "\(number) at \(position): left")
                    #expect(x + half <= width - 4 || abs(distance) > 1, "\(number) at \(position): right")
                    #expect(x - half >= -1 && x + half <= width + 1, "\(number) at \(position)")
                    #expect(x - half > last + (abs(position - position.rounded()) < 0.01 ? 12 : 3), "\(number) at \(position) touches its neighbour")
                    last = x + half
                }
            }
        }
    }

    @Test("The outline is as large as its size says, and its middle is the middle")
    func outline() {
        for text in ["0", "1", "7", "10", "11", "99", "100"] {
            let box = NumberFace.path(text, size: 190).boundingRect
            #expect(abs(box.midX) < 0.5)
            #expect(abs(box.width - NumberFace.width(of: text) * 190) < 0.5)
            // Round digits are a little taller than flat ones, as in every font.
            #expect(abs(box.midY) < 3 && abs(box.height - 190 * NumberFace.digitHeight) < 6, "\(text): \(box)")
        }
        #expect(NumberFace.width(of: "10") > NumberFace.width(of: "1"))
        #expect(NumberFace.width(of: "11") < NumberFace.width(of: "88"), "a 1 is narrow")
    }

    @Test("The clock does not move while it runs, and always fits", arguments: widths)
    func clock(width: Double) {
        #expect(NumberFace.width(of: "1:11", spacing: .even) == NumberFace.width(of: "0:58", spacing: .even))
        for text in ["0:00", "2:30", "15:00", "88:88"] {
            let size = min(176, (width - 34) / NumberFace.width(of: text, spacing: .even))
            let box = NumberFace.path(text, size: size, spacing: .even).boundingRect
            #expect(box.width <= width - 30)
            #expect(size > 90)
        }
    }

    @Test("The number at the hit fits between the edges", arguments: widths)
    func hit(width: Double) {
        let phone = PrintGeometry(width: width, height: 812, top: 50, bottom: 34)
        for number in 0...100 {
            let unit = NumberFace.width(of: String(number))
            #expect(phone.hitSize(unitWidth: unit) * unit * 1.045 <= width)
        }
    }

    @Test("Digits can be read on both colours of the block and on the page", arguments: [false, true])
    func contrast(dark: Bool) {
        let mode = ColorMode(dark: dark)
        for workout in Array(WorkoutColors.fixed.values) + [.plain, WorkoutColors(hex: "#123456"), WorkoutColors(hex: "#F8E71C")] {
            let colors = PrintColors(workout)
            func ratio(_ front: ColorPair, _ back: ColorPair) -> Double { front.value(mode).contrast(with: back.value(mode)) }
            #expect(ratio(colors.onLiftPair, colors.liftPair) >= 4.5)
            #expect(ratio(colors.onBrightPair, colors.brightPair) >= 4.5)
            #expect(ratio(colors.onDeepPair, colors.deepPair) >= 7)
            // Very large digits: 3 is enough.
            #expect(ratio(colors.printedPair, Neutrals.page) >= 3)
            #expect(ratio(colors.wordPair, Neutrals.page) >= 4.5)
            // A workout without a colour is black on black in light mode (palette Fresh Plates): there the digits alone tell the time.
            // The rule for a user's own colour darkens it by a fixed part, which leaves 1.46 for the very dark #123456.
            let least = WorkoutColors.fixed.values.contains(workout) ? 1.5 : 1.4
            if workout != .plain || dark { #expect(ratio(colors.brightPair, colors.deepPair) >= least, "the rising colour is seen") }
        }
    }

    @Test("Only a yellow number on a white page has a band behind it")
    func highlighter() {
        let light = ColorMode(dark: false), night = ColorMode(dark: true)
        #expect(PrintColors(.yellow).markMark.value(light) == PrintColors(.yellow).brightPair.light)
        #expect(PrintColors(.yellow).markMark.value(night) == nil)
        for workout in [WorkoutColors.red, .blue, .green, .plain] { #expect(PrintColors(workout).markMark.value(light) == nil) }
    }

    @Test("The band is wider than the digits and stays between the neighbours", arguments: widths)
    func highlighterPlace(width: Double) {
        let phone = PrintGeometry(width: width, height: 812, top: 50, bottom: 34)
        for number in 0...100 {
            let unit = NumberFace.width(of: String(number)), band = phone.highlighter(unitWidth: unit)
            let size = DialRow(width: width, size: phone.printedSize, sideSize: phone.printedSideSize, inset: PrintGeometry.printedInset).middleSize(unitWidth: unit)
            #expect(band.width > unit * size && band.width <= width - 2 * PrintGeometry.printedInset)
            #expect(band.minY > phone.printedRow && band.maxY < phone.questionTop)
        }
    }

    @Test("The app may draw 120 pictures a second")
    func fullSpeed() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "CADisableMinimumFrameDurationOnPhone") as? Bool == true)
    }
}
