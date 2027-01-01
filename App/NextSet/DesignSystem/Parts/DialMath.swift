import Foundation

/// The sums behind the ``Dial``, without a view: where the row of numbers stands, where a flick lands, and whether a
/// finger tapped or slid. A position is counted in numbers: 10 is "10 in the middle", 10.5 is half way to 11.
struct DialScale: Equatable, Sendable {
    var range: ClosedRange<Int>
    /// Points the finger moves for one number: the distance of two numbers on the screen (``DialRow/pitch``), so a number
    /// stays under the finger that pulls it.
    var notch: Double

    /// Points per second from which letting go is a flick.
    static let flickSpeed = 120.0
    /// How far past the last number the row can be pulled, in numbers.
    static let give = 0.42
    /// Over the first points the row starts softly: a tap that slips a little does not shake it.
    static let softStart = 14.0

    func clamped(_ number: Int) -> Int { min(max(number, range.lowerBound), range.upperBound) }

    /// The number nearest to the middle.
    func nearest(to position: Double) -> Int {
        guard position.isFinite else { return range.lowerBound }
        return clamped(Int(min(max(position, -1e6), 1e6).rounded()))
    }

    /// Where the row stands when the finger has moved `translation` points to the right since `start`: from the soft start
    /// on exactly one number per ``notch``, without delay. Numbers grow to the right, so a finger that goes left brings
    /// larger ones. Past either end the row gives way less and less.
    func position(from start: Double, translation: Double) -> Double {
        let way = abs(translation), soft = Self.softStart
        let counted = way < soft ? way * way / (2 * soft) : way - soft / 2
        let free = start - (translation < 0 ? -counted : counted) / notch
        let low = Double(range.lowerBound), high = Double(range.upperBound)
        func held(_ beyond: Double) -> Double { Self.give * (1 - 1 / (beyond * 0.6 / Self.give + 1)) }
        if free < low { return low - held(low - free) }
        if free > high { return high + held(free - high) }
        return free
    }

    /// How many numbers a flick runs on, by the speed of the finger in points per second. Points, so that it feels the same on
    /// every phone: 1.5 numbers at 600, 4 at 1,200, 8 at 2,400, and never more than 20.
    static func run(speed: Double) -> Double {
        let speed = abs(speed)
        return speed < flickSpeed ? 0 : min(20, speed / 600 * (1 + min(speed, 1200) / 1200))
    }

    /// The number a released row comes to rest on.
    /// - Parameters:
    ///   - start: The number the finger came down on. A flick that has not left it yet goes to the next one.
    ///   - speed: The finger's, in points per second, positive to the right.
    func landing(from position: Double, start: Int, speed: Double) -> Int {
        let near = nearest(to: position)
        guard abs(speed) >= Self.flickSpeed else { return near }
        let run = Self.run(speed: speed), far = nearest(to: position + (speed < 0 ? run : -run))
        guard near == start, far == start, abs(speed) >= 2 * Self.flickSpeed else { return far }
        return clamped(start + (speed < 0 ? 1 : -1))
    }
}

/// A row that rolls by itself to a number after the finger has left it. The position comes from the time alone, so the
/// row can be caught at any moment and stands exactly where it was seen.
struct DialFlight: Equatable, Sendable {
    let from: Double
    /// Numbers per second at the start, positive towards larger numbers. A row that has to turn round starts from rest.
    let speed: Double
    let to: Int
    let start: Date
    /// Seconds until nothing moves any more.
    let duration: Double
    private let pace: Double

    /// - Parameters:
    ///   - speed: The finger's, in numbers per second.
    ///   - pitch: Points between two numbers on the screen: what was a flick, and when the rest of the way can no longer be seen.
    init(from: Double, speed: Double, to: Int, start: Date, pitch: Double) {
        self.from = from
        self.to = to
        self.start = start
        let way = Double(to) - from, length = abs(way), goesOn = speed * way > 0, speed = goesOn ? speed : 0
        self.speed = speed
        // A row that was let go closes quickly, like a notch that pulls; a flick runs out, the longer the softer.
        let isFlick = goesOn && abs(speed) * pitch >= DialScale.flickSpeed && length > 0.3
        let pace = isFlick ? min(max(2 * abs(speed) / length, 7), 24) : 20
        self.pace = pace
        var time = 0.0, still = 0.0
        while time < 3 {
            time += 1.0 / 120
            if abs(Self.offset(time, -way, speed, pace)) * pitch > 0.4 { still = time }
        }
        duration = still + 1.0 / 120
    }

    private static func offset(_ time: Double, _ start: Double, _ speed: Double, _ pace: Double) -> Double {
        (start + (speed + pace * start) * time) * exp(-pace * time)
    }

    func position(after time: Double) -> Double {
        guard time < duration else { return Double(to) }
        return Double(to) + Self.offset(max(time, 0), from - Double(to), speed, pace)
    }

    func position(at date: Date) -> Double { position(after: date.timeIntervalSince(start)) }

    /// Whether the row still visibly moves: a finger that comes down now catches it and does not mean the number.
    func isRolling(at date: Date) -> Bool {
        let time = date.timeIntervalSince(start)
        return abs(position(after: time) - Double(to)) > 0.25
    }
}

/// One finger on the dial, from touching to lifting: where it puts the row, and whether it is a tap or a slide.
///
/// The row follows the finger in both cases. What differs is the end: a tap means the number it touched, a slide never
/// means more than "bring another number to the middle". It counts as a slide, and stays one, as soon as
/// - another number is in the middle,
/// - the finger is ``reach`` (40 pt) away from where it came down, in any direction, or
/// - it is ``sure`` (20 pt) away to the side, and at least as far to the side as up or down: the arc of a thumb that begins
///   to slide.
///
/// Speed does not matter. So a tap may slip up to 40 pt up or down, and up to 20 pt to the side.
struct DialTouch: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case tap, slide }

    static let reach = 40.0
    static let sure = 20.0
    /// Sideways means at least this many times as far to the side as up or down.
    static let sideways = 1.0
    /// The part of the way the speed is taken from, in seconds.
    static let window = 0.07

    private struct Sample: Equatable, Sendable {
        var x: Double
        var time: TimeInterval
    }

    let start: CGPoint
    /// Where the row stands now.
    private(set) var position: Double
    private(set) var kind: Kind
    private let scale: DialScale
    private let startPosition: Double
    private var samples: [Sample]

    /// - Parameters:
    ///   - position: Where the row stood when the finger came down.
    ///   - catchesRow: It came down on a rolling row: it stops the row and saves nothing.
    init(at point: CGPoint, time: TimeInterval, on scale: DialScale, position: Double, catchesRow: Bool = false) {
        start = point
        self.position = position
        kind = catchesRow ? .slide : .tap
        self.scale = scale
        startPosition = position
        samples = [Sample(x: Double(point.x), time: time)]
    }

    mutating func move(to point: CGPoint, time: TimeInterval) {
        let x = Double(point.x - start.x), y = Double(point.y - start.y)
        position = scale.position(from: startPosition, translation: x)
        samples.append(Sample(x: Double(point.x), time: time))
        // One sample older than the window stays: the way is measured from there.
        while samples.count > 2, samples[1].time <= time - Self.window { samples.removeFirst() }
        guard kind == .tap else { return }
        let isSideways = abs(x) >= Self.sure && abs(x) >= abs(y) * Self.sideways
        if scale.nearest(to: position) != scale.nearest(to: startPosition) || (x * x + y * y).squareRoot() >= Self.reach || isSideways {
            kind = .slide
        }
    }

    /// A second finger came down: whatever this was, it is no tap.
    mutating func spoil() { kind = .slide }

    /// The number the row goes to when the finger leaves now.
    func landing(at time: TimeInterval) -> Int {
        scale.landing(from: position, start: scale.nearest(to: startPosition), speed: speed(at: time))
    }

    /// Numbers per second at that moment, positive towards larger ones.
    func pace(at time: TimeInterval) -> Double { -speed(at: time) / scale.notch }

    /// Points per second to the right, over the last moments. A finger that rested before it lifted has none.
    func speed(at time: TimeInterval) -> Double {
        guard let last = samples.last else { return 0 }
        let begin = time - Self.window
        // Where the finger was when the window began, between two samples if need be.
        var from = samples[0]
        for (one, next) in zip(samples, samples.dropFirst()) where one.time <= begin {
            from = next.time > begin && next.time > one.time
                ? Sample(x: one.x + (next.x - one.x) * (begin - one.time) / (next.time - one.time), time: begin) : next
        }
        if last.time <= begin { return 0 }
        // Two samples in one frame would give a wild number.
        return (last.x - from.x) / max(time - from.time, 0.03)
    }
}

/// Where the numbers of the dial stand and how large they are, for any position of the row.
struct DialRow: Equatable, Sendable {
    /// Distance of a neighbour's middle from the edge of the dial, unless another is given.
    static let inset = 46.0
    /// A neighbour stays at least this far from the edge.
    static let margin = 14.0
    /// Nobody means a number with the outermost points: a hand holds the phone there.
    static let deadEdge = 8.0
    /// A neighbour can be tapped this far from the edge, and this far above and below its middle.
    static let neighborZone = CGSize(width: 86, height: 58)

    var width: Double
    /// Font size of the number in the middle and of its neighbours, when there is room for it.
    var size: Double
    var sideSize: Double
    /// Distance of a neighbour's middle from the edge.
    var inset = DialRow.inset

    /// Points between the middle and a neighbour, which is also how far the finger pulls for one number.
    var pitch: Double { width / 2 - inset }

    /// Font size of a number in the middle, from its width at size 1: large digits never shrink by themselves. As much room
    /// as a neighbour has to the edge it also has to the middle number.
    func middleSize(unitWidth: Double) -> Double { min(size, (width - 4 * inset) / unitWidth) }
    /// The same beside it.
    func neighborSize(unitWidth: Double) -> Double { min(sideSize, 2 * (inset - Self.margin) / unitWidth) }

    /// Middle of a number that is `distance` numbers away from the middle of the dial.
    func x(distance: Double) -> Double {
        let far = abs(distance), way = far <= 1 ? far * pitch : pitch + (far - 1) * 60
        return width / 2 + (distance < 0 ? -way : way)
    }

    /// A number beyond the neighbours is gone before the edge of the screen could cut it.
    func opacity(distance: Double) -> Double { min(max(1 - (abs(distance) - 1) / 0.4, 0), 1) }

    /// Font size on the way between the two places, and a little smaller beyond the neighbours.
    func size(distance: Double, unitWidth: Double) -> Double {
        let middle = middleSize(unitWidth: unitWidth), side = neighborSize(unitWidth: unitWidth), far = abs(distance)
        guard far < 1 else { return side * (1 - 0.25 * min(far - 1, 1)) }
        return middle * pow(side / middle, far * far * (3 - 2 * far))
    }

    enum Part: Equatable, Sendable { case middle, less, more }

    /// What a tap at `point` means; `row` is the height of the numbers' middle. `nil` at the outermost edge.
    func part(at point: CGPoint, row: Double) -> Part? {
        let x = Double(point.x)
        guard x >= Self.deadEdge, x <= width - Self.deadEdge else { return nil }
        guard abs(Double(point.y) - row) <= Double(Self.neighborZone.height) else { return .middle }
        if x < Double(Self.neighborZone.width) { return .less }
        if x > width - Double(Self.neighborZone.width) { return .more }
        return .middle
    }
}
