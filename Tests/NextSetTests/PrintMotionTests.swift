import Foundation
import Testing
@testable import NextSet

/// The motion of the colour block, and its places on every iPhone.
@Suite("Print block: motion and places")
struct PrintMotionTests {
    private static let phones = [
        PrintGeometry(width: 375, height: 667, top: 20, bottom: 0), PrintGeometry(width: 375, height: 812, top: 50, bottom: 34),
        PrintGeometry(width: 390, height: 844, top: 47, bottom: 34), PrintGeometry(width: 402, height: 874, top: 62, bottom: 34),
        PrintGeometry(width: 440, height: 956, top: 62, bottom: 34),
        PrintGeometry(width: 375, height: 667, top: 20, bottom: 0, isLargeText: true), PrintGeometry(width: 402, height: 874, top: 62, bottom: 34, isLargeText: true),
    ]
    private let phone = PrintGeometry(width: 402, height: 874, top: 59, bottom: 34)
    private let start = Date(timeIntervalSince1970: 1_000)
    private let origin = NumberPlace(x: 201, y: 644, size: 190)

    private func print(hold: Double = 0.07, to scene: PrintMotion.Scene = .resting) -> PrintMotion {
        PrintMotion(.print(from: origin, hold: hold, to: scene), start: start, geometry: phone, unitWidth: 1.1)
    }

    // MARK: Places

    /// The places of the contract, in whole points: printed size, its row and foot, caption, question, keys, "Start now", the
    /// name of the next exercise.
    struct Places: Sendable {
        let width: Double, height: Double, top: Double, bottom: Double
        let isLargeText: Bool
        let values: [Double]
    }

    private static let contract: [Places] = [
        // 3.2
        Places(width: 375, height: 667, top: 20, bottom: 0, isLargeText: false, values: [108, 102, 141, 160, 149, 177, 44, 243, 44, 306]),
        Places(width: 393, height: 852, top: 59, bottom: 34, isLargeText: false, values: [161, 174, 233, 256, 246, 278, 46, 349, 44, 412]),
        Places(width: 402, height: 874, top: 59, bottom: 34, isLargeText: false, values: [172, 181, 244, 267, 258, 290, 46, 362, 44, 426]),
        Places(width: 440, height: 956, top: 59, bottom: 34, isLargeText: false, values: [172, 202, 264, 287, 281, 317, 46, 397, 44, 508]),
        // 12, from xLarge on
        Places(width: 375, height: 667, top: 20, bottom: 0, isLargeText: true, values: [90, 97, 130, 149, 135, 171, 52, 245, 52, 301]),
        Places(width: 393, height: 852, top: 59, bottom: 34, isLargeText: true, values: [149, 171, 225, 248, 238, 275, 52, 353, 52, 407]),
        Places(width: 402, height: 874, top: 59, bottom: 34, isLargeText: true, values: [160, 178, 236, 259, 250, 288, 52, 366, 52, 421]),
        Places(width: 440, height: 956, top: 59, bottom: 34, isLargeText: true, values: [160, 198, 257, 280, 274, 315, 52, 402, 52, 503]),
    ]

    @Test("The places of the rest are those of the contract, with the usual text and with large text", arguments: contract)
    func drawings(_ places: Places) {
        let phone = PrintGeometry(
            width: places.width, height: places.height, top: places.top, bottom: places.bottom, isLargeText: places.isLargeText
        )
        let found = [
            phone.printedSize, phone.printedRow, phone.printedFoot, phone.captionRow, phone.questionTop, phone.answerTop, phone.answerHeight,
            phone.startTop, phone.startHeight, phone.nextTop,
        ]
        for (one, other) in zip(found, places.values) { #expect(abs(one - other) <= 0.56, "\(found) is not \(places.values)") }
    }

    @Test("The places on the block and of what stands on it")
    func block() {
        let small = PrintGeometry(width: 375, height: 667, top: 20, bottom: 0)
        #expect(phone.edge == 532 && small.edge == 392)
        #expect([phone.dialSize, phone.dialRow - 532, phone.unitRow - 532, phone.actionRow - 532] == [190, 112, 212, 261])
        #expect([small.dialSize, small.dialRow - 392, small.unitRow - 392, small.actionRow - 392] == [146, 86, 163, 220])
        #expect([phone.clockSize, phone.clockRow - 532, phone.chevronRow - 532, phone.lineRow - 532, phone.hintRow - 532] == [176, 140, 219, 267, 292])
        #expect([small.clockSize, small.clockRow - 392, small.chevronRow - 392, small.lineRow - 392, small.hintRow - 392] == [150, 112, 177, 229, 252])
        #expect([phone.smallClockRow - 532, phone.windowTimesTop - 532, phone.windowTimeHeight, phone.windowChoiceTop - 532] == [64, 118, 46, 231])
        #expect([small.smallClockRow - 392, small.windowTimesTop - 392, small.windowTimeHeight, small.windowChoiceTop - 392] == [48, 86, 44, 192])
        #expect(phone.weightBase == 508 && small.weightBase == 375)
        #expect(phone.weightTop.rounded() == 460 && small.weightTop.rounded() == 336)
    }

    @Test("Nothing covers anything, on any phone", arguments: phones)
    func places(phone: PrintGeometry) {
        #expect(phone.printedDialTop >= phone.nameTop + 40, "the dial leaves Undo alone")
        #expect(phone.printedRow - phone.printedSize * 0.364 > phone.nameTop + 28)
        // (The question itself is not touched.)
        #expect(phone.printedDialBottom <= phone.answerTop - 4, "the dial leaves the keys of the question alone")
        #expect(phone.isLargeText || phone.printedDialBottom <= phone.questionTop)
        #expect(phone.questionTop >= phone.printedFoot + 5 && phone.questionTop + phone.questionHeight <= phone.answerTop - 3.99)
        #expect(phone.startTop - phone.answerTop - phone.answerHeight >= 21.99, "a low tap is still an answer")
        #expect(phone.startTop + phone.startTargetHeight <= phone.nextTargetTop + 0.01 && phone.startTargetHeight >= 44)
        #expect(phone.nextTop >= phone.startTop + phone.startHeight - 1 && phone.nextTop + 20 < phone.weightTop)
        #expect(phone.chevronRow + 22 <= phone.lineRow - 22 && phone.lineRow + 22 < phone.height - phone.bottom, "the line leaves the clock alone")
        #expect(phone.windowTimesTop + 2 * phone.windowTimeHeight + 8 < phone.windowChoiceTop)
        #expect(phone.windowChoiceTop + 44 < phone.height - phone.bottom)
        #expect(phone.smallClockRow - phone.clockSize * phone.smallClockScale * 0.364 > phone.edge)
        #expect(phone.startTop + phone.startHeight < phone.edge - 60, "room for the weight")
        #expect(phone.dialRow - phone.dialSize * 0.364 >= phone.edge + 24)
        #expect(phone.unitRow - 13 > phone.dialRow + phone.dialSize * 0.364)
        #expect(phone.actionRow - 18 >= phone.unitRow + 13)
        #expect(phone.actionRow + 18 < phone.height - phone.bottom)
        #expect(phone.clockRow - phone.clockSize * 0.364 > phone.edge + 24)
        #expect(phone.chevronRow > phone.clockRow + phone.clockSize * 0.364)
    }

    // MARK: The print

    @Test("The colour starts at its edge, is at the top after 0.17 s, and falls back to where it was")
    func printing() {
        let motion = print()
        #expect(motion.frame(after: 0).edge == phone.edge)
        #expect(motion.frame(after: 0).number == origin)
        #expect(motion.frame(after: PrintMotion.rise).edge == 0)
        #expect(motion.frame(after: 0.2).edge == 0, "it stands for 0.07 s")
        #expect(motion.frame(after: 0.35).edge > 0)
        #expect(abs(motion.frame(after: motion.duration - 0.001).edge - phone.edge) < 0.5)
        #expect(motion.frame(after: motion.duration) == PrintMotion(.still(.resting), start: start, geometry: phone).frame(after: 0))
        #expect(motion.scene == .resting)
    }

    @Test("Going up the number is only inside the colour; coming down it stays on the page and goes to its place")
    func number() throws {
        let motion = print()
        for time in [0.0, 0.05, 0.12, 0.2] {
            let frame = motion.frame(after: time)
            #expect(frame.numberInside == 1)
            #expect(frame.numberOnPage == 0)
            #expect(frame.clock == 0)
        }
        let falling = motion.frame(after: 0.36)
        #expect(falling.numberOnPage == 1)
        #expect(falling.clock == 1, "the clock runs already")
        let last = try #require(motion.frame(after: motion.duration - 0.001).number)
        #expect(abs(last.y - motion.printedPlace.y) < 0.5)
        #expect(abs(last.size - motion.printedPlace.size) < 0.5)
    }

    @Test("No picture jumps: 120 of them a second, in every motion", arguments: phones)
    func smooth(phone: PrintGeometry) {
        let place = NumberPlace(x: 46, y: phone.dialRow, size: 54)
        let resting = PrintMotion(.still(.resting), start: start, geometry: phone).frame(after: 0)
        let motions = [0.07, 0.24, 0.52].map { PrintMotion(.print(from: place, hold: $0, to: .resting), start: start, geometry: phone, unitWidth: 1.1) } + [
            PrintMotion(.lift(push: 1_500, bounce: 0.5, number: NumberPlace(x: 340, y: 480, size: 27), goesBack: false), start: start, geometry: phone, unitWidth: 1.1, from: resting),
            PrintMotion(.lift(push: 0, bounce: 0.8, number: NumberPlace(x: 201, y: phone.dialRow, size: 190), goesBack: true), start: start, geometry: phone, unitWidth: 1.1, from: resting),
            PrintMotion(.rest, start: start, geometry: phone, unitWidth: 1.1),
        ]
        for motion in motions {
            var last = motion.frame(after: 0)
            for step in 1...Int(motion.duration * 120) + 2 {
                let frame = motion.frame(after: Double(step) / 120)
                // The way up is 340 to 560 points in 0.17 s: fast, but never in one picture.
                #expect(abs(frame.edge - last.edge) < 0.2 * phone.height, "\(motion.kind) edge at \(step)")
                #expect(frame.edge >= -1 && frame.edge < phone.height)
                if let one = last.number, let two = frame.number {
                    #expect(abs(one.y - two.y) < 0.14 * phone.height, "\(motion.kind) number at \(step)")
                    #expect(abs(one.size - two.size) < 60, "\(motion.kind) size at \(step)")
                }
                last = frame
            }
        }
    }

    @Test("A new best stands longer", arguments: [0.07, 0.24, 0.52])
    func holds(hold: Double) {
        let motion = print(hold: hold)
        #expect(motion.frame(after: PrintMotion.rise + hold - 0.01).edge == 0)
        #expect(motion.frame(after: PrintMotion.rise + hold + 0.1).edge > 0)
    }

    @Test("At the end of the workout the colour stays")
    func full() {
        let motion = print(to: .full)
        #expect(motion.frame(after: 0.9).edge == 0)
        #expect(motion.frame(after: 5).edge == 0)
        #expect(motion.frame(after: 5).number == nil)
    }

    @Test("Undo in the middle of the print begins where the colour is")
    func interrupted() {
        let first = print().frame(after: 0.3)
        let back = PrintMotion(.lift(push: 0, bounce: 0.8, number: origin, goesBack: true), start: start, geometry: phone, unitWidth: 1.1, from: first, edgeSpeed: 400)
        #expect(back.frame(after: 0).edge == first.edge)
        #expect(back.frame(after: 0).number == first.number)
        #expect(back.frame(after: 2).edge == phone.edge)
        #expect(back.frame(after: 2).dial == 1)
    }

    @Test("When the rest is over the block pushes up and comes back")
    func push() {
        let resting = PrintMotion(.still(.resting), start: start, geometry: phone).frame(after: 0)
        let motion = PrintMotion(.lift(push: 1_500, bounce: 0.5, number: nil, goesBack: false), start: start, geometry: phone, from: resting)
        let highest = (0...120).map { motion.frame(after: Double($0) / 120).edge }.min() ?? 0
        #expect(highest < phone.edge - 25 && highest > phone.edge - 90)
        #expect((motion.frame(after: 0.35).level ?? 0) > 0.98, "and is all bright")
        #expect(motion.frame(after: 0.1).standing <= 0)
    }

    @Test("With Reduce Motion nothing moves, it only fades")
    func reduced() {
        let motion = PrintMotion(.fade(from: .lifting, to: .resting), start: start, geometry: phone)
        for time in [0.0, 0.05, 0.1, 0.2] { #expect(motion.frame(after: time).edge == phone.edge) }
        #expect(motion.frame(after: 0).dial == 1)
        #expect(motion.frame(after: 0.2).dial == 0)
        #expect(motion.frame(after: 0.2).clock == 1)
    }

    @Test("The curves begin and end where they should")
    func curves() {
        #expect(PrintCurve.bezier(0, 0.3, 0, 0.1, 1) == 0)
        #expect(PrintCurve.bezier(1, 0.3, 0, 0.1, 1) == 1)
        #expect(abs(PrintCurve.bezier(0.5, 0.25, 0.25, 0.75, 0.75) - 0.5) < 1e-6)
        #expect(PrintCurve.spring(from: 3, to: 9, response: 0.4, damping: 0.8, time: 0) == 3)
        #expect(abs(PrintCurve.spring(from: 3, to: 9, response: 0.4, damping: 0.8, time: 3) - 9) < 1e-6)
        #expect(abs(PrintCurve.spring(from: 3, to: 9, response: 0.4, damping: 1, time: 3) - 9) < 1e-6)
    }

    // MARK: The rest

    @Test("The rest is read from the clock", arguments: [
        (-5.0, "2:30", 0.0), (0.0, "2:30", 0.0), (0.4, "2:30", 0.4), (54.0, "1:36", 54.0),
        (90.5, "1:00", 90.5), (149.2, "0:01", 149.2), (150.0, "0:00", 150.0), (4_000.0, "0:00", 150.0),
    ])
    func rest(after seconds: Double, text: String, passed: Double) {
        let span = RestSpan(start: start, end: start.addingTimeInterval(150)), now = start.addingTimeInterval(seconds)
        // Before the start more is left than the whole rest: the clock says so, the colour does not go below the block.
        #expect(span.clock(at: max(now, start)) == text)
        #expect(abs(span.passed(at: now) - passed / 150) < 1e-9)
    }

    @Test("A rest of no length is over")
    func noRest() {
        let span = RestSpan(start: start, end: start)
        #expect(span.passed(at: start) == 1)
        #expect(span.clock(at: start) == "0:00")
    }

    @Test("The clock sleeps for 1.5 s after a set, longer while somebody hammers on it")
    func clockGuard() {
        var gate = TapGuard()
        func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        let opensAtOnce = gate.admits(at: start)
        #expect(opensAtOnce)
        gate.close(at: start, for: TapGuard.clock)
        let results = [0.4, 1.3, 1.6, 2.0, 2.6].map { gate.admits(at: after($0)) }
        #expect(results == [false, false, false, false, true])
    }
}
