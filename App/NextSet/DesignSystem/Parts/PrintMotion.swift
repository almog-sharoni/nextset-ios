import Foundation

/// Places and sizes of the workout screen around the ``PrintBlock``, for any iPhone. Two drawings, 402 × 874 and
/// 375 × 667, and everything between is a mix. Top and bottom are counted from the edges of the glass.
struct PrintGeometry: Equatable, Sendable {
    let width: Double
    let height: Double
    let top: Double
    let bottom: Double
    /// 0 = the small drawing, 1 = the large one.
    let tallness: Double
    /// From the text size xLarge on the rest has places of its own: the words are larger, the printed number gives way.
    let isLargeText: Bool

    init(width: Double, height: Double, top: Double, bottom: Double, isLargeText: Bool = false) {
        self.isLargeText = isLargeText
        self.width = width
        self.height = height
        self.top = top
        self.bottom = bottom
        tallness = min(max((height - top - bottom - 647) / 134, 0), 1)
    }

    /// What a phone is taller than the large drawing.
    private var spare: Double { max(0, height - top - bottom - 781) }
    private func mix(_ small: Double, _ large: Double) -> Double { small + (large - small) * tallness }
    /// A place that is another one with large text.
    private func mix(_ small: Double, _ large: Double, text bigSmall: Double, _ bigLarge: Double) -> Double {
        isLargeText ? mix(bigSmall, bigLarge) : mix(small, large)
    }

    /// Top of the line with the name and Undo (28 high).
    var nameTop: Double { top + mix(4, 7) }
    /// The upper edge of the colour while lifting and resting. What stands above ends here.
    var edge: Double { height - bottom - mix(275, 308) }

    // What stands on the block: the weight and the marks
    var weightSize: Double { mix(54, 66) }
    /// The line the digits of the weight stand on.
    var weightBase: Double { edge - mix(17, 24) }
    /// The upper edge of these digits.
    var weightTop: Double { weightBase - 0.73 * weightSize }
    /// Middle of the marks of the sets.
    var marksRow: Double { weightBase - mix(20, 24) }

    // On the block
    var dialSize: Double { mix(146, 190) }
    var dialSideSize: Double { mix(46, 54) }
    var dialRow: Double { edge + mix(86, 112) }
    var unitRow: Double { edge + mix(163, 212) }
    var actionRow: Double { edge + mix(220, 261, text: 215, 261) }
    var clockSize: Double { mix(150, 176) }
    var clockRow: Double { edge + mix(112, 140) }
    var chevronRow: Double { edge + mix(177, 219) }
    /// Middle of the line under the clock: done earlier, taking turns, the reason for the question. 44 high for a finger.
    var lineRow: Double { edge + mix(229, 267) }
    /// Middle of a hint at the foot of the block while lifting.
    var hintRow: Double { edge + mix(252, 292) }
    /// The clock while the rest window stands on the block.
    var smallClockScale: Double { mix(0.46, 0.5) }
    var smallClockRow: Double { edge + mix(48, 64) }
    /// "−" and "+" beside it, round, their middles this far from the sides.
    static let windowStepSize = 56.0
    static let windowStepInset = 52.0
    /// The six times, 3 × 2 with gaps of 8, and below them "Only now / Always", 44 high.
    var windowTimesTop: Double { edge + mix(86, 118) }
    var windowTimeHeight: Double { mix(44, 46) }
    var windowTimeWidth: Double { (width - 64) / 3 }
    var windowChoiceTop: Double { edge + mix(192, 231) }

    // On the page, in the rest
    var printedSize: Double { mix(108, 172, text: 90, 160) }
    var printedSideSize: Double { mix(42, 50) }
    /// Distance of the printed number's neighbours from the sides: as on the block.
    static let printedInset = DialRow.inset
    var printedRow: Double { nameTop + mix(78, 115, text: 73, 112) + 0.25 * spare }
    /// Where the digits of the printed number end.
    var printedFoot: Double { printedRow + 0.364 * printedSize }
    /// Middle of the word below the printed number.
    var captionRow: Double { printedFoot + mix(19, 23) }
    /// The question "How many more could you do?" and its keys.
    var questionTop: Double { printedFoot + mix(8, 14, text: 5, 14) + 0.04 * spare }
    var questionHeight: Double { isLargeText ? 32 : 24 }
    var answerTop: Double { printedFoot + mix(36, 46, text: 41, 52) + 0.08 * spare }
    var answerHeight: Double { isLargeText ? 52 : mix(44, 46) }
    /// Top of "Start now": the same with the question, with its answer and without. The room above belongs to the keys.
    var startTop: Double { answerTop + answerHeight + mix(22, 26) + 0.1 * spare }
    var startHeight: Double { isLargeText ? 52 : 44 }
    /// How far a finger finds "Start now" from ``startTop`` down: never into the name of the next exercise.
    var startTargetHeight: Double { min(isLargeText ? 52 : 47, nextTargetTop - startTop) }
    /// Top of the name of the next exercise, above the weight.
    var nextTop: Double { weightTop - mix(30, 34, text: 35, 39) }
    /// A finger finds it from here to ``weightTop``.
    var nextTargetTop: Double { weightTop - 44 }
    /// The dial over the printed number: it begins below Undo and ends above the question.
    var printedDialTop: Double { nameTop + 40 }
    var printedDialBottom: Double { printedRow + 46 }

    /// Height of the line under the clock: what a finger needs.
    static let lineHeight = 44.0

    /// The colour goes on below the screen: pushed up, no gap opens there.
    static let below = 200.0

    /// Where the number stands at the hit.
    var hitRow: Double { height * 0.4 }

    /// Font size of the number at the hit.
    func hitSize(unitWidth: Double) -> Double {
        min(DialRow(width: width, size: dialSize, sideSize: dialSideSize).middleSize(unitWidth: unitWidth) * 1.5, (width - 24) / unitWidth)
    }
}

/// A number somewhere on the screen: the middle of its digits and its font size.
struct NumberPlace: Equatable, Sendable {
    var x: Double
    var y: Double
    var size: Double

    func mixed(with other: NumberPlace, _ part: Double) -> NumberPlace {
        NumberPlace(x: x + (other.x - x) * part, y: y + (other.y - y) * part, size: size + (other.size - size) * part)
    }
}

/// The curves of the print.
enum PrintCurve {
    /// A damped spring from `from` to `to`, by time alone.
    static func spring(from: Double, to: Double, speed: Double = 0, response: Double, damping: Double, time: Double) -> Double {
        guard time > 0 else { return from }
        let pace = 2 * Double.pi / response, offset = from - to
        if damping >= 1 { return to + (offset + (speed + pace * offset) * time) * exp(-pace * time) }
        let turn = pace * (1 - damping * damping).squareRoot()
        return to + exp(-damping * pace * time) * (offset * cos(turn * time) + (speed + damping * pace * offset) / turn * sin(turn * time))
    }

    /// `timingCurve(x1, y1, x2, y2)` at a part of its time.
    static func bezier(_ part: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        guard part > 0 else { return 0 }
        guard part < 1 else { return 1 }
        func value(_ u: Double, _ a: Double, _ b: Double) -> Double { 3 * (1 - u) * (1 - u) * u * a + 3 * (1 - u) * u * u * b + u * u * u }
        var low = 0.0, high = 1.0
        for _ in 0..<30 {
            let middle = (low + high) / 2
            if value(middle, x1, x2) < part { low = middle } else { high = middle }
        }
        return value((low + high) / 2, y1, y2)
    }

    static func ramp(_ time: Double, _ length: Double) -> Double { min(max(time / length, 0), 1) }
}

/// One picture of the block: everything that moves, as numbers.
struct PrintFrame: Equatable, Sendable {
    /// The upper edge of the colour.
    var edge: Double
    /// How much of what stands on the block is pushed up by it (0 or less).
    var standing: Double
    /// How high the bright colour stands in the block, 0…1; `nil` = as much as of the rest has passed.
    var level: Double?
    /// Bright colour over all of it, 0…1: it fades when the clock appears.
    var flash: Double
    /// The dial and the words on the block, and how far they still are below their place.
    var dial: Double
    var dialShift: Double
    var clock: Double
    /// The number on its own, on its way or at the hit; `nil` when a dial shows it.
    var number: NumberPlace?
    /// The number inside the colour (clipped by it) and the one on the page.
    var numberInside: Double
    var numberOnPage: Double
    /// What belongs to the printed number: its neighbours, its caption.
    var printed: Double
}

/// The motion of the block, as a pure function of the time since it began. Nothing counts frames: an interrupted or late
/// picture is right by itself, and the same numbers are tested without a screen.
struct PrintMotion: Equatable, Sendable {
    enum Scene: Equatable, Sendable { case lifting, resting, full }

    enum Kind: Equatable, Sendable {
        /// Nothing moves.
        case still(Scene)
        /// The colour shoots up from under the number, hits, and falls back (or stays: the end of the workout).
        case print(from: NumberPlace, hold: Double, to: Scene)
        /// Back to the next set. `push`: speed of the edge at the start, points per second upwards. `number`: where the printed number goes.
        case lift(push: Double, bounce: Double, number: NumberPlace?, goesBack: Bool)
        /// Back into a rest that goes on.
        case rest
        /// Reduce Motion: the new picture appears over the old one.
        case fade(from: Scene, to: Scene)
    }

    /// Seconds from the tap to the hit.
    static let rise = 0.17
    /// Seconds a printed number needs to its place in the line of sets, and back onto the block.
    static let flight = 0.36
    static let flightBack = 0.26

    let kind: Kind
    let start: Date
    /// The picture at the moment the motion began (its `level` with the value the rest had), and how fast the edge moved.
    let from: PrintFrame
    let edgeSpeed: Double
    let geometry: PrintGeometry
    /// Font size of the number at the hit and on the page.
    let hitSize: Double
    let printedSize: Double

    init(
        _ kind: Kind, start: Date, geometry: PrintGeometry, unitWidth: Double = 1, from: PrintFrame? = nil, edgeSpeed: Double = 0
    ) {
        self.kind = kind
        self.start = start
        self.geometry = geometry
        self.edgeSpeed = edgeSpeed
        hitSize = geometry.hitSize(unitWidth: unitWidth)
        printedSize = DialRow(width: geometry.width, size: geometry.printedSize, sideSize: geometry.printedSideSize, inset: PrintGeometry.printedInset)
            .middleSize(unitWidth: unitWidth)
        self.from = from ?? Self.still(.lifting, geometry)
    }

    /// Where a printed number rests.
    var printedPlace: NumberPlace { NumberPlace(x: geometry.width / 2, y: geometry.printedRow, size: printedSize) }
    private var hitPlace: NumberPlace { NumberPlace(x: geometry.width / 2, y: geometry.hitRow, size: hitSize) }

    /// The scene in the end.
    var scene: Scene {
        switch kind {
        case .still(let scene): scene
        case .print(_, _, let to), .fade(_, let to): to
        case .lift: .lifting
        case .rest: .resting
        }
    }

    /// Seconds until nothing moves.
    var duration: Double {
        switch kind {
        case .still: 0
        case .print(_, let hold, _): Self.rise + hold + 1
        case .lift: 1
        case .rest: 0.7
        case .fade: 0.15
        }
    }

    func isMoving(at date: Date) -> Bool { date.timeIntervalSince(start) < duration }

    func frame(at date: Date) -> PrintFrame { frame(after: date.timeIntervalSince(start)) }

    func frame(after time: Double) -> PrintFrame {
        guard time < duration else { return Self.still(scene, geometry) }
        let time = max(time, 0)
        switch kind {
        case .still(let scene): return Self.still(scene, geometry)
        case .print(let origin, let hold, let scene): return printing(time, origin, hold, scene)
        case .lift(let push, let bounce, let number, let goesBack): return lifting(time, push, bounce, number, goesBack)
        case .rest: return resting(time)
        case .fade(let old, let new): return fading(time, old, new)
        }
    }

    private static func still(_ scene: Scene, _ geometry: PrintGeometry) -> PrintFrame {
        PrintFrame(
            edge: scene == .full ? 0 : geometry.edge, standing: 0, level: scene == .resting ? nil : 1, flash: 0, dial: scene == .lifting ? 1 : 0, dialShift: 0,
            clock: scene == .resting ? 1 : 0, number: nil, numberInside: 0, numberOnPage: 0, printed: scene == .resting ? 1 : 0
        )
    }

    private func printing(_ time: Double, _ origin: NumberPlace, _ hold: Double, _ scene: Scene) -> PrintFrame {
        var frame = PrintFrame(
            edge: 0, standing: 0, level: 1, flash: 0, dial: max(0, from.dial - time / 0.07), dialShift: 0, clock: 0, number: hitPlace, numberInside: 1, numberOnPage: 0,
            printed: max(0, from.printed - time / 0.07)
        )
        if time < Self.rise {
            let part = PrintCurve.bezier(time / Self.rise, 0.3, 0, 0.1, 1)
            frame.edge = from.edge * (1 - part)
            frame.number = origin.mixed(with: hitPlace, part)
            return frame
        }
        frame.dial = 0
        frame.printed = 0
        // The colour hits: the number swells for a moment.
        let sinceHit = time - Self.rise
        frame.number?.size *= 1 + 0.045 * exp(-sinceHit / 0.045)
        guard sinceHit > hold else { return frame }

        let fall = sinceHit - hold
        if scene == .full {
            let part = PrintCurve.spring(from: 0, to: 1, response: 0.42, damping: 0.74, time: fall)
            frame.number?.y -= 60 * part
            frame.numberInside = min(max(1 - part * 2.5, 0), 1)
            return frame
        }
        frame.edge = fallingEdge(fall)
        frame.level = nil
        frame.flash = 1 - PrintCurve.ramp(fall - 0.09, 0.22)
        frame.clock = 1
        frame.numberOnPage = 1
        // The edge passes the number first: it stays, printed. Then it goes to its place.
        let fly = PrintCurve.spring(from: 0, to: 1, response: 0.42, damping: 0.74, time: fall - passing)
        frame.number = (frame.number ?? hitPlace).mixed(with: printedPlace, fly)
        frame.printed = PrintCurve.ramp(fall - passing - 0.12, 0.2)
        return frame
    }

    private func fallingEdge(_ time: Double) -> Double {
        PrintCurve.spring(from: 0, to: geometry.edge, response: 0.41, damping: 0.8, time: time)
    }

    /// Seconds after the hold at which the edge has passed the number, 0.26 at the latest.
    private var passing: Double {
        var time = 0.0
        while time < 0.26, fallingEdge(time) < geometry.hitRow + hitSize * 0.3 { time += 1.0 / 240 }
        return time
    }

    private func lifting(_ time: Double, _ push: Double, _ bounce: Double, _ target: NumberPlace?, _ goesBack: Bool) -> PrintFrame {
        var frame = Self.still(.lifting, geometry)
        frame.edge = PrintCurve.spring(
            from: from.edge, to: geometry.edge, speed: edgeSpeed - push, response: 0.42, damping: bounce, time: time
        )
        frame.standing = min(0, frame.edge - geometry.edge)
        frame.level = 1 - (1 - (from.level ?? 0)) * exp(-14 * time)
        frame.flash = from.flash * (1 - PrintCurve.ramp(time, 0.22))
        frame.clock = max(0, from.clock - time / 0.08)
        frame.printed = max(0, from.printed - time / 0.1)
        let origin = from.number ?? printedPlace
        let hasNumber = from.number != nil || from.printed > 0
        let length = goesBack ? Self.flightBack : Self.flight
        if hasNumber, let target, time < length {
            frame.number = origin.mixed(with: target, PrintCurve.bezier(time / length, 0.3, 0, 0.15, 1))
            frame.numberOnPage = 1
            frame.numberInside = goesBack ? 1 : 0
        } else if hasNumber, target == nil, time < 0.16 {
            frame.number = origin
            frame.numberOnPage = 1 - time / 0.16
        }
        // The dial comes up when the number is back in the middle of it, and at once otherwise.
        let dial = goesBack && hasNumber && target != nil ? (time < length ? 0 : 1) : PrintCurve.ramp(time, 0.16)
        frame.dial = max(dial, hasNumber ? 0 : from.dial)
        frame.dialShift = goesBack ? 0 : (1 - dial) * 18
        return frame
    }

    private func resting(_ time: Double) -> PrintFrame {
        var frame = Self.still(.resting, geometry)
        frame.edge = PrintCurve.spring(from: from.edge, to: geometry.edge, speed: edgeSpeed, response: 0.45, damping: 0.85, time: time)
        frame.standing = min(0, frame.edge - geometry.edge)
        frame.flash = max(from.flash, from.level ?? 0) * (1 - PrintCurve.ramp(time, 0.22))
        frame.dial = max(0, from.dial - time / 0.07)
        frame.clock = PrintCurve.ramp(time, 0.12)
        frame.printed = PrintCurve.ramp(time, 0.2)
        frame.number = printedPlace
        frame.numberOnPage = frame.printed
        return frame
    }

    private func fading(_ time: Double, _ old: Scene, _ new: Scene) -> PrintFrame {
        let part = PrintCurve.ramp(time, 0.15), was = Self.still(old, geometry)
        var frame = Self.still(new, geometry)
        frame.dial = was.dial + (frame.dial - was.dial) * part
        frame.clock = was.clock + (frame.clock - was.clock) * part
        frame.printed = was.printed + (frame.printed - was.printed) * part
        // The bright colour covers the clock or uncovers it.
        frame.level = old == .resting ? from.level : frame.level
        frame.flash = old == .resting ? part : new == .resting ? 1 - part : 0
        frame.number = printedPlace
        frame.numberOnPage = frame.printed
        return frame
    }
}

/// A rest between two moments. What is left is always worked out from the clock, never counted down.
struct RestSpan: Equatable, Hashable, Sendable {
    var start: Date
    var end: Date

    func remaining(at now: Date) -> TimeInterval { max(0, end.timeIntervalSince(now)) }

    /// How much of it has passed, 0…1: the bright part of the block.
    func passed(at now: Date) -> Double {
        let whole = end.timeIntervalSince(start)
        return whole > 0 ? 1 - min(max(end.timeIntervalSince(now) / whole, 0), 1) : 1
    }

    /// "1:36", rounded up: it says 0:00 only when it is over.
    func clock(at now: Date) -> String {
        let seconds = Int(min(remaining(at: now), 35_999).rounded(.up))
        let text = String(seconds % 60)
        return "\(seconds / 60):" + (text.count < 2 ? "0" + text : text)
    }
}

/// The clock of the rest lies where "Done" was, and "Done" where the clock was: after each change the new one sleeps until
/// the tapping has stopped.
///
/// It counts by ``Uptime``: with the time of the phone it would refuse every tap for an hour after that was set back.
struct TapGuard: Equatable, Sendable {
    /// The clock after a set was saved.
    static let clock = 1.5
    /// "Done" after the rest ran out by itself: the tap may have been meant for the clock.
    static let restOver = 0.7
    /// "Done" after any other change.
    static let change = 0.3

    private var opens = -TimeInterval.infinity

    mutating func close(at now: TimeInterval, for seconds: Double) { opens = now + seconds }

    /// Whether a tap at `now` counts. One that comes too early keeps it asleep a little longer.
    mutating func admits(at now: TimeInterval) -> Bool {
        if now >= opens { return true }
        opens = max(opens, now + 0.5)
        return false
    }
}

/// Seconds since the phone was started. Nobody can set them: for what sleeps a moment so that a second tap does nothing.
enum Uptime {
    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
