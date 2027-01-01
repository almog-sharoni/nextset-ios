import Foundation
import MotionKit

/// The crop for a small picture: round the working muscle, 0.8 to 1.4 m high (`near()` of the page's `stage.js`).
/// Made once per exercise and body; ``near(_:yaw:pitch:points:wholeHead:)`` is then cheap for any moment and angle.
///
/// ``near(_:yaw:pitch:points:wholeHead:)`` is the page's crop, number by number. What was changed after looking at the small
/// pictures of all exercises is apart from it: ``corrections``, applied by ``still(_:points:yaw:pitch:)``.
public struct AnatomyCrop: Sendable, Equatable {
    /// Up to this width a picture is cut close; a wider one shows the whole lifter and the machine.
    public static let widestPoints = 92.0

    /// A box along the axes, metres.
    public struct Box: Sendable, Equatable {
        public var low, high: SIMD3<Double>
        /// Holds nothing yet.
        public init() { low = SIMD3(repeating: .infinity); high = SIMD3(repeating: -.infinity) }
        public init(low: SIMD3<Double>, high: SIMD3<Double>) { self.low = low; self.high = high }
        public var isEmpty: Bool { high.x < low.x }
        public var middle: SIMD3<Double> { isEmpty ? .zero : (low + high) * 0.5 }
        public var size: SIMD3<Double> { isEmpty ? .zero : high - low }
        public mutating func add(_ p: SIMD3<Double>) {
            low = SIMD3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
            high = SIMD3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
        }
        public mutating func add(_ box: Box) {
            if box.isEmpty { return }
            add(box.low)
            add(box.high)
        }
    }

    /// The main muscles half way along the path (both sides, also where only one works, as on the page).
    public let focus: Box
    /// The body at the start, half way and at the turning point, with what it has in its hands.
    public let whole: Box

    public init(focus: Box, whole: Box) { self.focus = focus; self.whole = whole }

    /// Poses the body three times on the processor, so make it once and away from the main thread.
    /// `body` is the one with the muscle bellies (`anatomy-man.nsbody`). `sides`: which sides the focus holds; both
    /// when left out.
    public init(_ movement: Movement, body: BodyMesh, drawing: AnatomyFile, sides: [Side]? = nil) {
        let hands = BodyHands(movement)
        let main = movement.primary, helping = movement.secondary
        let resting = AnatomyShapes.resting(main: main, helping: helping)
        let bulge = AnatomyShapes.bulge(body, drawing, main: main, helping: helping, sides: movement.sides)
        var poser = BodyPoser(body)
        poser.shapes = [(bulge, SIMD2(repeating: AnatomyShapes.bulgeValue(short: 0.5)))]
        let held = Self.heldParts(movement)
        var focus = Box(), whole = Box()
        for u in [0, 0.5, 1] {
            let scene = movement.scene(atProgress: u)
            var inputs = body.inputs(BodySkeleton(scene.pose), hands: hands, bar: BodyStage.backBar(scene.equipment))
            inputs.restSwelling(of: resting, in: body)
            poser.pose(inputs)
            for v in stride(from: 0, to: poser.positions.count, by: 3) { whole.add(SIMD3<Double>(poser.positions[v])) }
            for i in held { whole.add(Self.bounds(scene.equipment[i].solid)) }
            if u != 0.5 { continue }
            for v in stride(from: 0, to: poser.positions.count, by: 2) {
                let strap = Int(drawing.strap[v]) - 1
                guard strap >= 0, let group = drawing.muscles[strap].group, main.contains(group) else { continue }
                if let sides, !sides.contains(body.rest[v].x >= 0 ? .left : .right) { continue }
                focus.add(SIMD3<Double>(poser.positions[v]))
            }
        }
        self.focus = focus
        self.whole = whole
    }

    /// The crop at an angle (degrees) in the moment `skeleton`, for a picture `points` wide. The size is the height of
    /// the picture at the point looked at (the width when it is narrower than high), as ``BodyFraming/Shot``.
    /// A head that the edge would cut comes in whole, unless `wholeHead` is false.
    public func near(_ skeleton: BodySkeleton, yaw: Double, pitch: Double, points: Double = widestPoints,
                     wholeHead: Bool = true) -> BodyFraming.Shot {
        let y = yaw * .pi / 180, p = pitch * .pi / 180
        let up = SIMD3<Double>(-sin(y) * sin(p), cos(p), -cos(y) * sin(p))
        let right = SIMD3<Double>(cos(y), 0, -sin(y))
        let extent = focus.size
        let longest = max(extent.x, extent.y, extent.z)
        var size = min(max(longest * 1.7, 0.8), 1.25) * (points > 60 ? 1.15 : 1)
        var at = focus.middle
        at += (whole.middle - at) * 0.22
        let head = skeleton.bones[BodySkeleton.head]
        let side = RigMath.cross(head.up, head.front)
        // The middle of the head's rod (``AnatomyCapsule``), with its numbers as the shader gets them.
        let local = SIMD3<Double>(0, 0.07, 0.005)
        let across = side * local.x, along = head.up * local.y, forward = head.front * local.z
        let middle: SIMD3<Double> = head.origin + across + along + forward
        let offset = middle - at
        let radius = 0.16
        let above = dot(offset, up), beside = abs(dot(offset, right))
        let over = above + radius - size / 2
        if wholeHead, over > 0, over < 2 * radius + 0.1, beside < size / 2 {
            let grow = min(over, 0.30)
            size += grow * 0.6
            at += up * (grow * 0.7)
        }
        return BodyFraming.Shot(at: at, size: size)
    }

    // MARK: The still picture

    /// A change to the page's crop for one exercise, so that the muscle or the exercise is recognised at 48 and 92 points.
    /// Chosen by eye (docs/decisions/body-crops.md, D-772).
    public struct Correction: Sendable, Equatable {
        /// The size of the picture is this many times the page's.
        public var grow: Double
        /// Metres the picture moves to its right and up, at the point looked at.
        public var right, up: Double
        /// Whether a head at the edge is still brought in whole.
        public var wholeHead: Bool
        public init(grow: Double = 1, right: Double = 0, up: Double = 0, wholeHead: Bool = true) {
            self.grow = grow; self.right = right; self.up = up; self.wholeHead = wholeHead
        }
    }

    /// The exercises not named here keep the page's crop.
    public static let corrections: [String: Correction] = [
        // The head pushed the thighs to the edge; now they and the lever fill the picture.
        "seated-leg-curl": Correction(right: -0.12, up: -0.08, wholeHead: false),
        // Head and cable were cut.
        "cable-crunch": Correction(grow: 1.1, up: 0.07),
        "assisted-pull-up": Correction(up: 0.08),
        // Weights or feet were cut.
        "seated-db-shoulder-press": Correction(grow: 1.12, up: 0.03),
        "db-biceps-curl": Correction(right: -0.06),
        "hammer-curl": Correction(right: -0.05),
        "seated-curl": Correction(right: -0.05),
        "lying-leg-curl": Correction(grow: 1.08, right: 0.08, up: 0.06),
    ]

    /// The crop of the still picture of an exercise, `points` wide: at ``TellingMoment``, from the camera of the look
    /// unless an angle is given, with the correction of the exercise. For pictures up to ``widestPoints``; a wider one
    /// shows the whole lifter (``BodyFraming``).
    public func still(_ movement: Movement, points: Double = widestPoints, yaw: Double? = nil, pitch: Double? = nil) -> BodyFraming.Shot {
        let angle = AnatomyLook.angle(of: movement)
        let yaw = yaw ?? angle.x, pitch = pitch ?? angle.y
        let change = Self.corrections[movement.id] ?? Correction()
        let skeleton = BodySkeleton(movement.pose(atProgress: TellingMoment.progress(of: movement)))
        var shot = near(skeleton, yaw: yaw, pitch: pitch, points: points, wholeHead: change.wholeHead)
        let y = yaw * .pi / 180, p = pitch * .pi / 180
        let up = SIMD3<Double>(-sin(y) * sin(p), cos(p), -cos(y) * sin(p))
        let right = SIMD3<Double>(cos(y), 0, -sin(y))
        shot.at += right * change.right
        shot.at += up * change.up
        shot.size *= change.grow
        return shot
    }

    // MARK: What the hands hold

    /// Places of the parts the picture must hold: plates, weights, bars and handles that move.
    static func heldParts(_ movement: Movement) -> [Int] {
        let kinds: Set<Equipment.Kind> = [.plate, .weight, .bar, .handle]
        let frames = (0...16).map { movement.scene(atProgress: Double($0) / 16).equipment }
        return frames[0].indices.filter { i in
            guard kinds.contains(frames[0][i].kind) else { return false }
            var low = numbers(frames[0][i].solid), high = low
            for frame in frames.dropFirst() {
                for (k, x) in numbers(frame[i].solid).enumerated() { low[k] = min(low[k], x); high[k] = max(high[k], x) }
            }
            // A part that never moves is part of the machine.
            return zip(low, high).contains { $1 - $0 >= 2e-5 }
        }
    }

    private static func numbers(_ solid: Solid) -> [Double] {
        switch solid {
        case let .rod(a, b, r), let .disc(a, b, r):
            return [a.x, a.y, a.z, b.x, b.y, b.z, r]
        case let .box(f, half, round):
            var out: [Double] = []
            for v in [f.origin, f.side, f.up, f.front, half] { out += [v.x, v.y, v.z] }
            out.append(round)
            return out
        }
    }

    /// The box along the axes round the page's mesh of a part: a rod is a capsule of 18 sides, whose own box is then
    /// turned with it.
    static func bounds(_ solid: Solid) -> Box {
        let middle: SIMD3<Double>, x: SIMD3<Double>, y: SIMD3<Double>, z: SIMD3<Double>
        switch solid {
        case let .box(f, half, _):
            middle = f.origin
            x = f.side * half.x; y = f.up * half.y; z = f.front * half.z
        case let .rod(a, b, r):
            let long = max(RigMath.length(b - a), 1e-3)
            middle = (a + b) * 0.5
            let axes = turned(b - a, long: long)
            // 18 sides: the corners reach the full radius one way and sin(80) of it the other.
            let short = r * sin(80 * Double.pi / 180)
            x = axes.x * r; y = axes.y * (long / 2 + r); z = axes.z * short
        case let .disc(a, b, r):
            let long = RigMath.length(b - a)
            middle = (a + b) * 0.5
            let axes = turned(b - a, long: long)
            x = axes.x * r; y = axes.y * (long / 2); z = axes.z * r
        }
        let reach = SIMD3<Double>(abs(x.x) + abs(y.x) + abs(z.x), abs(x.y) + abs(y.y) + abs(z.y), abs(x.z) + abs(y.z) + abs(z.z))
        return Box(low: middle - reach, high: middle + reach)
    }

    /// The axes after the shortest turn of the y axis to `way` (three.js `setFromUnitVectors`).
    private static func turned(_ way: SIMD3<Double>, long: Double) -> (x: SIMD3<Double>, y: SIMD3<Double>, z: SIMD3<Double>) {
        let d: SIMD3<Double> = way / (long == 0 ? 1 : long)
        var q = SIMD4<Double>(d.z, 0, -d.x, 1 + d.y)
        if q.w < 1e-12 { q = SIMD4(0, 0, 1, 0) }
        q /= (q * q).sum().squareRoot()
        let (i, j, k, w) = (q.x, q.y, q.z, q.w)
        let x = SIMD3<Double>(1 - 2 * (j * j + k * k), 2 * (i * j + w * k), 2 * (i * k - w * j))
        let y = SIMD3<Double>(2 * (i * j - w * k), 1 - 2 * (i * i + k * k), 2 * (j * k + w * i))
        let z = SIMD3<Double>(2 * (i * k + w * j), 2 * (j * k - w * i), 1 - 2 * (i * i + j * j))
        return (x, y, z)
    }
}
