import Foundation
import Testing
@testable import NextSet

/// The sums behind the dial: finger to number, where a flick lands, tap or slide.
@Suite("Dial: the sums")
struct DialMathTests {
    /// The distance of two numbers on 375, 402 and 440 points.
    private static let pitches = [375.0, 402, 440].map { DialRow(width: $0, size: 190, sideSize: 54).pitch }
    /// 402 points wide: 155 between two numbers.
    private let scale = DialScale(range: 0...100, notch: 155)

    // MARK: Finger to number

    @Test("One number for every notch of the finger: left brings larger numbers", arguments: [
        (0.0, 10.0), (162.0, 9.0), (-162.0, 11.0), (-84.5, 10.5), (317.0, 8.0), (-1_557.0, 20.0),
    ])
    func follows(translation: Double, expected: Double) {
        #expect(abs(scale.position(from: 10, translation: translation) - expected) < 1e-9)
    }

    @Test("The distance of two numbers is half the width less 46")
    func pitch() { #expect(Self.pitches == [141.5, 155, 174]) }

    @Test("A number taken at its middle stays under the finger and stands in the middle when the finger is there", arguments: [375.0, 402, 440])
    func staysUnderTheFinger(width: Double) {
        for row in [DialRow(width: width, size: 190, sideSize: 54), DialRow(width: width, size: 172, sideSize: 50, inset: PrintGeometry.printedInset)] {
            let scale = DialScale(range: 0...100, notch: row.pitch)
            for side in [-1.0, 1] {
                for points in stride(from: 0.0, through: row.pitch, by: 0.5) {
                    let position = scale.position(from: 10, translation: -side * points)
                    let finger = row.x(distance: side) - side * points, number = row.x(distance: 10 + side - position)
                    #expect(abs(finger - number) <= 8, "\(points): the finger is at \(finger), the number at \(number)")
                }
                let end = scale.position(from: 10, translation: -side * row.pitch)
                #expect(scale.landing(from: end, start: 10, speed: 0) == 10 + Int(side))
            }
        }
    }

    @Test("It starts softly and without a jump, and then follows exactly")
    func softStart() {
        var last = 10.0
        for tenths in 1...2_000 {
            let position = scale.position(from: 10, translation: -Double(tenths) / 10), step = position - last
            #expect(step > 0 && step <= 0.1 / 155 + 1e-12)
            if tenths > 141 { #expect(abs(step - 0.1 / 155) < 1e-12, "exact after the first points") }
            last = position
        }
        #expect(scale.position(from: 10, translation: 8) > 9.98, "a tap that slips 8 pt does not shake the row")
    }

    @Test("Past the first and the last number the row gives way less and less, and never reaches another number")
    func ends() {
        var last = 0.0
        for points in stride(from: 10.0, through: 2000, by: 10) {
            let position = scale.position(from: 0, translation: points)
            #expect(position < last)
            #expect(position > -DialScale.give)
            #expect(abs(scale.position(from: 100, translation: -points) - 100 - -position) < 1e-9, "both ends are alike")
            last = position
        }
        #expect(scale.nearest(to: last) == 0)
    }

    @Test("The nearest number, also for nonsense")
    func nearest() {
        #expect(scale.nearest(to: 9.49) == 9)
        #expect(scale.nearest(to: 9.51) == 10)
        #expect(scale.nearest(to: -3) == 0)
        #expect(scale.nearest(to: 400) == 100)
        #expect(scale.nearest(to: .infinity) == 0)
        #expect(scale.nearest(to: .nan) == 0)
    }

    // MARK: Landing

    @Test("Let go without speed: the nearest number", arguments: [(10.4, 0.0, 10), (10.6, 0.0, 11), (10.4, -119.0, 10), (9.7, 119.0, 10)])
    func released(position: Double, speed: Double, expected: Int) {
        #expect(scale.landing(from: position, start: 10, speed: speed) == expected)
    }

    @Test("A flick runs on, the faster the further", arguments: [
        (10.2, -300.0, 11), (9.8, 300.0, 9), (10.0, -240.0, 11), (10.0, 240.0, 9),   // short: one number at least
        (11.1, -130.0, 11),                         // not stopped quite: no extra number
        (10.5, -600.0, 12), (10.6, -1_200.0, 15), (10.8, -3_000.0, 21), (9.0, 2_000.0, 2), (4.0, 2_400.0, 0),
    ])
    func flicked(position: Double, speed: Double, expected: Int) {
        #expect(scale.landing(from: position, start: 10, speed: speed) == expected)
    }

    @Test("How far a flick runs on comes from the points of the finger, not from the phone", arguments: pitches)
    func sameOnEveryPhone(pitch: Double) {
        #expect(DialScale.run(speed: 119) == 0)
        #expect(DialScale.run(speed: 600) == 1.5 && DialScale.run(speed: -600) == 1.5)
        #expect(DialScale.run(speed: 1_200) == 4)
        #expect(DialScale.run(speed: 2_400) == 8)
        #expect(DialScale.run(speed: 100_000) == 20)
        let scale = DialScale(range: 0...100, notch: pitch)
        #expect(scale.landing(from: 50.1, start: 50, speed: -600) == 52 && scale.landing(from: 49.9, start: 50, speed: 600) == 48)
        #expect(scale.landing(from: 50.1, start: 50, speed: -1_200) == 54 && scale.landing(from: 49.9, start: 50, speed: 1_200) == 46)
        #expect(scale.landing(from: 50.1, start: 50, speed: -2_400) == 58 && scale.landing(from: 49.9, start: 50, speed: 2_400) == 42)
    }

    @Test("A flick never falls back behind the nearest number, and never leaves the range")
    func flickDirection() {
        for tenth in 0...1000 {
            let position = Double(tenth) / 10, near = scale.nearest(to: position)
            for speed in [250.0, 400, 900, 2500, 9000] {
                let down = scale.landing(from: position, start: near, speed: speed), up = scale.landing(from: position, start: near, speed: -speed)
                #expect(down <= near && up >= near)
                #expect(scale.range.contains(down) && scale.range.contains(up))
                #expect(down >= near - 21 && up <= near + 21)
            }
        }
    }

    @Test("A flight begins where and as fast as the finger left, runs one way, and ends on its number")
    func flight() {
        for (from, points) in [(10.6, -1_200.0), (10.8, -3_000.0), (9.0, 2_000.0), (10.2, -300.0), (10.6, 0.0)] {
            let to = scale.landing(from: from, start: 10, speed: points), speed = -points / scale.notch
            let flight = DialFlight(from: from, speed: speed, to: to, start: Date(timeIntervalSince1970: 0), pitch: 155)
            #expect(flight.position(after: 0) == from)
            #expect(flight.position(after: -1) == from, "a picture that is older than the flight")
            let first = (flight.position(after: 0.001) - from) / 0.001
            #expect(abs(first - speed) < abs(speed) * 0.06 + 0.3)
            #expect(flight.position(after: flight.duration) == Double(to))
            #expect(flight.duration > 0.1 && flight.duration < 1.5, "\(from) \(points): \(flight.duration) s")
            var last = from
            for step in 1...180 {
                let position = flight.position(after: Double(step) / 120)
                let isForward = Double(to) > from ? position >= last - 0.003 : position <= last + 0.003
                #expect(isForward, "\(from) \(points) at \(step)")
                last = position
            }
        }
    }

    @Test("A row that has to turn round does not first run on the wrong way")
    func flightBack() {
        let flight = DialFlight(from: 10.3, speed: 0.7, to: 10, start: .distantPast, pitch: 155)
        for step in 0...120 { #expect(flight.position(after: Double(step) / 120) <= 10.3) }
        #expect(flight.duration < 0.4)
    }

    @Test("A flick against the end stops there")
    func flightAgainstTheEnd() {
        let flight = DialFlight(from: 1.2, speed: -30, to: 0, start: .distantPast, pitch: 155)
        for step in 0...360 { #expect(flight.position(after: Double(step) / 120) > -0.3) }
        #expect(flight.duration < 1)
    }

    @Test("A row is caught while it rolls, not when only its last breath is left")
    func rolling() {
        let start = Date(timeIntervalSince1970: 0)
        let flight = DialFlight(from: 10, speed: 12, to: 14, start: start, pitch: 155)
        #expect(flight.isRolling(at: start.addingTimeInterval(0.1)))
        #expect(!flight.isRolling(at: start.addingTimeInterval(flight.duration)))
        #expect(!DialFlight(from: 10.05, speed: 0, to: 10, start: start, pitch: 155).isRolling(at: start))
    }

    // MARK: Tap or slide

    /// A finger that goes the given ways in the given times, a sample every 1/120 s, on a dial that stands on 10.
    private func touch(_ legs: [(dx: Double, dy: Double, seconds: Double)]) -> (kind: DialTouch.Kind, speed: Double, landing: Int) {
        var time = 100.0, x = 200.0, y = 600.0
        var touch = DialTouch(at: CGPoint(x: x, y: y), time: time, on: scale, position: 10)
        for leg in legs {
            let steps = max(1, Int((leg.seconds * 120).rounded()))
            for _ in 0..<steps {
                time += leg.seconds / Double(steps)
                x += leg.dx / Double(steps)
                y += leg.dy / Double(steps)
                touch.move(to: CGPoint(x: x, y: y), time: time)
            }
        }
        return (touch.kind, touch.speed(at: time), touch.landing(at: time))
    }

    @Test("A tap is a tap, also when it slips", arguments: [
        (0.0, 0.0, 0.08), (4.0, 3.0, 0.1), (14.0, 2.0, 0.05), (-18.0, 5.0, 0.06),   // a wet finger, in any way
        (8.0, 34.0, 0.1), (6.0, 34.0, 0.1), (-20.0, 33.0, 0.1), (3.0, -38.0, 0.05),                  // up and down, fast
        (15.0, 0.0, 0.5), (-19.0, 0.0, 0.6),                                   // to the side, slowly
        (0.0, 0.0, 3.0),                                                     // held
    ])
    func taps(dx: Double, dy: Double, seconds: Double) {
        #expect(touch([(dx, dy, seconds)]).kind == .tap)
    }

    @Test("A slide is a slide, short or slow", arguments: [
        (24.0, 0.0, 0.05), (-30.0, 6.0, 0.1),   // a short flick
        (28.0, 26.0, 0.2), (25.0, 18.0, 0.2), (30.0, 30.0, 0.2), (-22.0, -20.0, 0.08),   // slanted: the arc of a thumb
        (26.0, 2.0, 1.0), (-22.0, 0.0, 3.0), (45.0, 0.0, 2.0), (-155.0, 10.0, 1.5),        // slow: a slide never saves
        (10.0, 60.0, 0.2), (0.0, -45.0, 1.0),         // far up or down: not meant for a number
    ])
    func slides(dx: Double, dy: Double, seconds: Double) {
        #expect(touch([(dx, dy, seconds)]).kind == .slide)
    }

    @Test("A slide that comes back to where it began stays a slide")
    func slideAndBack() {
        #expect(touch([(-120, 0, 0.3), (120, 0, 0.3)]).kind == .slide)
        #expect(touch([(-32, 0, 0.1), (32, 0, 0.1), (0, 0, 1)]).kind == .slide)
    }

    @Test("As soon as another number is in the middle it is a slide: a tap never means a number that cannot be seen")
    func otherNumber() {
        for points in stride(from: 1.0, through: 200, by: 0.5) {
            var finger = DialTouch(at: .zero, time: 0, on: scale, position: 10)
            for step in 1...20 { finger.move(to: CGPoint(x: -points * Double(step) / 20, y: 0), time: Double(step) * 0.1) }
            if finger.kind == .tap { #expect(scale.nearest(to: finger.position) == 10, "\(points)") }
        }
    }

    @Test("What a slide brings", arguments: [
        (-155.0, 0.8, 11), (155.0, 0.8, 9), (-90.0, 0.8, 11), (-80.0, 0.8, 10), (-465.0, 1.5, 13),
        (-30.0, 0.06, 11), (30.0, 0.06, 9), (-50.0, 0.05, 13),
    ])
    func slideLands(dx: Double, seconds: Double, expected: Int) {
        // The finger comes to a stop, or leaves while it moves.
        let result = seconds > 0.5 ? touch([(dx, 0, seconds), (0, 0, 0.1)]) : touch([(dx, 0, seconds)])
        #expect(result.kind == .slide)
        #expect(result.landing == expected)
    }

    @Test("There and back again is still a slide, and brings the same number")
    func thereAndBack() {
        let result = touch([(26, 0, 0.4), (-26, 0, 0.4), (0, 0, 0.1)])
        #expect(result.kind == .slide)
        #expect(result.landing == 10)
    }

    @Test("A finger on a rolling row, or a second finger, saves nothing")
    func noTap() {
        #expect(DialTouch(at: .zero, time: 0, on: scale, position: 10.4, catchesRow: true).kind == .slide)
        var touch = DialTouch(at: .zero, time: 0, on: scale, position: 10)
        touch.spoil()
        #expect(touch.kind == .slide)
    }

    @Test("The speed is the one of the last moments; a finger that rests before it lifts has none")
    func speed() {
        #expect(abs(touch([(-100, 0, 0.2)]).speed + 500) < 1)
        #expect(abs(touch([(-100, 0, 0.5), (60, 0, 0.1)]).speed - 600) < 1)
        #expect(abs(touch([(-100, 0, 0.1), (0, 0, 0.2)]).speed) < 1)
        var still = DialTouch(at: .zero, time: 0, on: scale, position: 10)
        still.move(to: CGPoint(x: -50, y: 0), time: 0.05)
        #expect(still.speed(at: 0.4) == 0, "no more samples came")
        #expect(abs(still.speed(at: 0.05)) < 1_001)
        #expect(DialTouch(at: .zero, time: 0, on: scale, position: 10).speed(at: 0) == 0)
    }

    // MARK: Places

    @Test("The middle and its neighbours: what a tap means", arguments: [375.0, 402, 440])
    func parts(width: Double) {
        let row = DialRow(width: width, size: 190, sideSize: 54)
        #expect(row.part(at: CGPoint(x: width / 2, y: 112), row: 112) == .middle)
        #expect(row.part(at: CGPoint(x: 46, y: 112), row: 112) == .less)
        #expect(row.part(at: CGPoint(x: width - 46, y: 160), row: 112) == .more)
        #expect(row.part(at: CGPoint(x: 46, y: 300), row: 112) == .middle, "where a thumb lands below the numbers")
        #expect(row.part(at: CGPoint(x: 5, y: 112), row: 112) == nil)
        #expect(row.part(at: CGPoint(x: width - 5, y: 300), row: 112) == nil)
        #expect(row.x(distance: -1) == 46)
        #expect(row.x(distance: 1) == width - 46)
    }

    @Test("A number that leaves is gone before the edge could cut it", arguments: [375.0, 402, 440])
    func edges(width: Double) {
        let row = DialRow(width: width, size: 190, sideSize: 54)
        for distance in stride(from: -2.0, through: 2, by: 0.01) where row.opacity(distance: distance) >= 0.5 {
            // The widest neighbour is 72 wide.
            let half = 36 * min(row.size(distance: distance, unitWidth: 1.4) / row.neighborSize(unitWidth: 1.4), 1)
            guard abs(distance) >= 1 else { continue }
            #expect(row.x(distance: distance) - half >= -0.5, "\(distance)")
            #expect(row.x(distance: distance) + half <= width + 0.5, "\(distance)")
        }
        #expect(row.opacity(distance: 1) == 1)
        #expect(row.opacity(distance: 1.5) == 0)
        #expect(row.size(distance: 0, unitWidth: 1) == row.middleSize(unitWidth: 1))
        #expect(abs(row.size(distance: 1, unitWidth: 1) - 54) < 1e-9)
    }
}
