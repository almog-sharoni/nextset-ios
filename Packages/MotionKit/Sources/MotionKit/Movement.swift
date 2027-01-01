import Foundation
import LiftCore

/// The timing of one repetition. A repetition goes along a path from 0 (start) to 1 (turning point) and back.
public struct Tempo: Sendable, Equatable {
    /// Seconds: start to turning point, hold there, back to the start, hold there.
    public var out: Double, holdOut: Double, back: Double, holdStart: Double
    /// True when the way out is the lift (press, row, pulldown), false when it is the lowering (squat).
    public var liftFirst: Bool

    /// The weight goes down first: squat, bench press, Romanian deadlift.
    public static let lowerFirst = Tempo(out: 1.9, holdOut: 0.25, back: 1.15, holdStart: 0.5, liftFirst: false)
    /// The weight goes up first: rows, pulldowns, curls, machine presses.
    public static let liftFirst = Tempo(out: 1.05, holdOut: 0.45, back: 1.9, holdStart: 0.3, liftFirst: true)

    /// Seconds for one repetition.
    public var duration: Double { out + holdOut + back + holdStart }

    /// Place on the path (0...1) at a phase. Periodic: phase 1 equals phase 0.
    public func progress(at phase: Double) -> Double {
        var t = (phase - phase.rounded(.down)) * duration
        if t < out { return ease(t / out, lifting: liftFirst) }
        t -= out
        if t < holdOut { return 1 }
        t -= holdOut
        if t < back { return 1 - ease(t / back, lifting: !liftFirst) }
        return 0
    }
    /// The phase at which the way out has covered `progress` (for still pictures).
    public func phase(atProgress p: Double) -> Double {
        if p >= 1 { return (out + holdOut / 2) / duration }
        var lo = 0.0, hi = 1.0
        for _ in 0..<40 {
            let m = (lo + hi) / 2
            if ease(m, lifting: liftFirst) < p { lo = m } else { hi = m }
        }
        return hi * out / duration
    }
    /// Lowering is even and controlled. A lift starts with more drive and slows towards the end.
    private func ease(_ t: Double, lifting: Bool) -> Double {
        let x = lifting ? t * (1.35 - 0.35 * t) : t
        let soft = x * x * x * (x * (x * 6 - 15) + 10)
        let steady = x * x * (3 - 2 * x)
        return lifting ? mix(soft, steady, 0.5) : steady
    }
}

/// What an equipment closure gets: the solved body and the place on the path.
public struct RigContext: Sendable {
    public let pose: Pose
    public let progress: Double
}

/// What the thin line beside the body follows: one path per exercise.
public enum Tracked: Sendable { case hands, feet, body, none }

/// A number that must hold at places on the path, for example "elbow 8 to 18 degrees at the end of a press". The
/// technique of an exercise is written down as targets; ``Inspector`` checks them.
public struct Target: Sendable {
    public var name: String
    public var at: [Double]
    public var range: ClosedRange<Double>
    public var measure: @Sendable (Pose) -> Double
    public init(_ name: String, at: [Double], _ range: ClosedRange<Double>, _ measure: @escaping @Sendable (Pose) -> Double) {
        self.name = name; self.at = at; self.range = range; self.measure = measure
    }
    /// Places for a target that holds during the whole repetition.
    public static let always = stride(from: 0.0, through: 1, by: 0.1).map { $0 }
    /// Degrees; 0 is a straight joint. The left side, unless you say otherwise.
    public static func knee(_ s: Side = .left, at u: [Double], _ r: ClosedRange<Double>) -> Target { .init("knee", at: u, r) { $0.flexion(knee: s) } }
    public static func hip(_ s: Side = .left, at u: [Double], _ r: ClosedRange<Double>) -> Target { .init("hip", at: u, r) { $0.flexion(hip: s) } }
    public static func elbow(_ s: Side = .left, at u: [Double], _ r: ClosedRange<Double>) -> Target { .init("elbow", at: u, r) { $0.flexion(elbow: s) } }
    /// Upper arm away from the chest: 0 = hanging, 90 = level, 180 = overhead.
    public static func shoulder(_ s: Side = .left, at u: [Double], _ r: ClosedRange<Double>) -> Target { .init("shoulder", at: u, r) { $0.elevation(shoulder: s) } }
    /// Chest from the vertical: positive = leaning forward.
    public static func lean(at u: [Double], _ r: ClosedRange<Double>) -> Target {
        .init("lean", at: u, r) { degrees(atan2($0.chest.up.z, $0.chest.up.y)) }
    }
    /// Pelvis against chest: keep it small where the back must not round.
    public static func flatBack(_ r: ClosedRange<Double> = -12...4) -> Target { .init("spine", at: always, r) { $0.spineFlexion } }
    /// How far the knee is beside the line of the foot, seen from above (metres): 0 = the knee tracks the toes.
    public static func kneeOverFoot(_ s: Side = .left, at u: [Double], within d: Double = 0.02) -> Target {
        .init("knee beside the line of the foot (m)", at: u, -d...d) { p in
            let heel = p[.heel(s)], foot = p[.ball(s)] - heel, knee = p[.knee(s)] - heel
            return (knee.x * foot.z - knee.z * foot.x) / (foot.x * foot.x + foot.z * foot.z).squareRoot()
        }
    }
    /// The fists in line with the forearms: sideways bend of the wrists, the larger of the two (degrees).
    public static func wrists(at u: [Double] = always, _ sides: [Side] = Side.allCases, within d: Double) -> Target {
        .init("wrist bent sideways (degrees)", at: u, 0...d) { p in sides.map { abs(p.sideways(wrist: $0)) }.max() ?? 0 }
    }
    /// How far the middle of a fist stays from the line of the thigh on its side (m). `seenFromTheSide` ignores the
    /// distance across the body: for a bar, which crosses in front of both thighs.
    public static func clearOfThighs(at u: [Double] = always, _ sides: [Side] = Side.allCases, seenFromTheSide: Bool = false,
                                     atLeast d: Double) -> Target {
        .init("hand from the thigh (m)", at: u, d...9) { p in
            sides.map { s in
                let flat: V3 = seenFromTheSide ? V3(0, 1, 1) : V3(1, 1, 1)
                func seen(_ v: V3) -> V3 { V3(v.x * flat.x, v.y * flat.y, v.z * flat.z) }
                let a = seen(p[.hip(s)]), b = seen(p[.knee(s)]), g = seen(p[.grip(s)])
                let t = clamp(dot(g - a, b - a) / dot(b - a, b - a), 0, 1)
                return length(g - a - (b - a) * t)
            }.min() ?? 9
        }
    }
    /// Forearm from the vertical.
    public static func forearmVertical(_ s: Side = .left, at u: [Double] = always, within d: Double) -> Target {
        .init("forearm from vertical", at: u, 0...d) { p in
            let a = angle(p[bone: .forearm(s)].up, V3(0, 1, 0)); return min(a, 180 - a)
        }
    }
}

/// One exercise: key poses along a path, a tempo, the equipment and the rules of good technique.
///
/// `keys` are the body at places on the path: 0 is the start of a repetition, 1 the turning point; add more in
/// between when a straight blend is not right. Everything else (loop, timing, bone lengths, hands on the
/// handle) follows.
public struct Movement: Sendable, Identifiable {
    /// The English catalogue name in kebab case, for example "barbell-back-squat". Stable: apps store it, so never
    /// change or reuse one.
    public let id: String
    /// The name exactly as in the exercise catalogue.
    public let name: String
    /// What it works, from the one table (``MuscleUse``).
    public let muscles: MuscleUse
    public var primary: [Muscle] { muscles.main }
    public var secondary: [Muscle] { muscles.helping }
    /// The sides that work; one side for one-arm and one-leg exercises.
    public let sides: [Side]
    public let tempo: Tempo
    /// The resting angle: the one that explains the exercise best.
    public let view: Camera
    /// How far the user may turn the figure (degrees of yaw). Angles where equipment hides the lifter stay outside.
    public let turn: ClosedRange<Double>
    /// The place on the path (0...1) that explains the exercise best in one still picture: list rows, cards, and in place of
    /// the loop when Reduce Motion is on (there next to ``Tempo`` 0 and 1 if there is room).
    public let still: Double
    public let targets: [Target]
    let keys: [(at: Double, pose: PoseSpec)]
    let adjust: (@Sendable (inout PoseSpec, Double) -> Void)?
    let gear: @Sendable (RigContext) -> [Equipment]
    /// The motion path beside the body, and the points that a camera has to show. Computed once.
    public private(set) var track = MotionTrack()
    public private(set) var framing = Framing()

    /// - Parameters:
    ///   - trackSide: which side of the lifter the motion path stands on, as seen from the resting angle: 1 = right (or
    ///     above, for a level path), -1 = left (or below). Nil takes the side with more room.
    ///   - still: see ``still``; the turning point when you leave it out.
    ///   - small: what a picture below ``Projector/smallSize`` shows, see ``SmallCrop``.
    ///   - adjust: Optional last touch on the blended pose at a place on the path, for exact paths such as
    ///     the arc of a lever (``Arc``) or a bar that stays over the foot (``PoseSpec/balance(_:overZ:)``).
    public init(_ id: String, _ name: String, sides: [Side] = Side.allCases,
                tempo: Tempo, view: Camera, turn: ClosedRange<Double>, track tracked: Tracked = .hands, trackSide: Double? = nil, still: Double = 1, small: SmallCrop = .lifter,
                keys: [(Double, PoseSpec)], adjust: (@Sendable (inout PoseSpec, Double) -> Void)? = nil, targets: [Target],
                equipment: @escaping @Sendable (RigContext) -> [Equipment]) {
        guard let muscles = SeedData.exerciseID(named: name).flatMap({ MuscleUse.seed[$0] }) ?? MuscleUse.unseeded[name] else {
            preconditionFailure("\(name) has no muscles: add it to MuscleUse in MuscleKit")
        }
        self.id = id; self.name = name; self.muscles = muscles; self.sides = sides
        self.tempo = tempo; self.view = view; self.turn = turn; self.still = still; self.targets = targets; self.adjust = adjust; self.gear = equipment
        self.keys = keys.map { (at: $0.0, pose: $0.1) }.sorted { $0.at < $1.at }
        precondition(!keys.isEmpty, "A movement needs at least one key pose")
        let scenes = [0, 0.25, 0.5, 0.75, 1, still].map { scene(atProgress: $0) }
        framing = Framing(scenes, small: small)
        track = MotionTrack((0...16).map { i in
            let p = pose(atProgress: Double(i) / 16)
            let points: [V3] = switch tracked {
            case .hands: sides.map { p[.grip($0)] }
            case .feet: sides.map { p[.ball($0)] }
            case .body: [p.chest.point(V3(0, 0.2, 0))]
            case .none: [.zero]
            }
            return points.reduce(.zero, +) / Double(points.count)
        }, clear: framing.body + (tracked == .feet ? framing.plate : []), side: trackSide, rest: view)
    }

    /// The resting camera turned to `yaw`, held inside ``turn``.
    public func camera(yaw: Double) -> Camera { Camera(yaw: clamp(yaw, turn.lowerBound, turn.upperBound), pitch: view.pitch, distance: view.distance) }

    /// The blended key pose at a place on the path.
    public func spec(atProgress u: Double) -> PoseSpec {
        var s = blend(u)
        adjust?(&s, u)
        return s
    }
    public func pose(atProgress u: Double) -> Pose { PoseSolver.solve(spec(atProgress: u)) }
    /// The body at a phase 0...1 of the repetition. Pure: the same phase always gives the same pose.
    public func pose(at phase: Double) -> Pose { pose(atProgress: tempo.progress(at: phase)) }

    /// Everything a style draws, at a phase of the repetition.
    public func scene(at phase: Double) -> MotionScene { scene(atProgress: tempo.progress(at: phase)) }
    public func scene(atProgress u: Double) -> MotionScene {
        let p = pose(atProgress: u)
        var scene = MotionScene(pose: p, equipment: gear(RigContext(pose: p, progress: u)), primary: primary, secondary: secondary, sides: sides)
        scene.track = track; scene.progress = u
        return scene
    }

    /// Cubic Hermite through the keys (a plain line for two keys): smooth, no overshoot at the ends.
    private func blend(_ u: Double) -> PoseSpec {
        guard let first = keys.first, let last = keys.last, keys.count > 1 else { return keys[0].pose }
        if u <= first.at { return first.pose }
        if u >= last.at { return last.pose }
        let i = keys.lastIndex { $0.at <= u } ?? 0
        let a = keys[i], b = keys[i + 1]
        let h = b.at - a.at, t = (u - a.at) / h
        let pa = a.pose.numbers, pb = b.pose.numbers
        let before = i > 0 ? keys[i - 1] : nil, after = i + 2 < keys.count ? keys[i + 2] : nil
        let na = before?.pose.numbers, nb = after?.pose.numbers
        let out = pa.indices.map { k -> Double in
            let slope = (pb[k] - pa[k]) / h
            let ma = na.map { (pb[k] - $0[k]) / (b.at - before!.at) } ?? slope
            let mb = nb.map { ($0[k] - pa[k]) / (after!.at - a.at) } ?? slope
            let t2 = t * t, t3 = t2 * t
            return (2 * t3 - 3 * t2 + 1) * pa[k] + (t3 - 2 * t2 + t) * h * ma + (3 * t2 - 2 * t3) * pb[k] + (t3 - t2) * h * mb
        }
        return a.pose.replacingNumbers(out)
    }
}

// MARK: - Lookup. The seeded exercise of a movement is found by its name.

extension Movement {
    /// The seeded exercise of this movement; nil for a movement that only custom exercises can use.
    public var exerciseID: UUID? { SeedData.exerciseID(named: name) }

    /// The movement that draws a seeded exercise, or nil when there is none yet.
    public static func `for`(exerciseID: UUID) -> Movement? { all.first { $0.exerciseID == exerciseID } }

    /// A movement by its stable ``id``: what to store when a user picks a movement for an own exercise.
    public static func withID(_ id: String) -> Movement? { all.first { $0.id == id } }
}

extension PoseSpec {
    /// Moves the hips forward or back so that a point of the chest (for example the bar) stays above `z`.
    public mutating func balance(_ chestPoint: V3, overZ z: Double) {
        let p = PoseSolver.solve(self).chest.point(chestPoint)
        hips.z += z - p.z
    }
    /// Places one hand by the directions of the upper arm and the forearm (world space, left arm; the right one is given as
    /// it is). Use it when the arm itself is the technique: forearm hanging in a row, upright in a dumbbell press, upper arm
    /// still in a pushdown.
    public mutating func aim(_ s: Side, upperArm: V3, forearm: V3) {
        let u = normalize(upperArm), f = normalize(forearm)
        self[arm: s].space = .world
        self[arm: s].elbow = perpendicular(u - f, to: normalize(u * Proportions.upperArm + f * Proportions.forearm), fallback: self[arm: s].elbow)
        // The shoulder moves a little with the hand, so repeat.
        for _ in 0..<4 {
            let p = PoseSolver.solve(self)
            self[arm: s].grip = p[.shoulder(s)] + u * Proportions.upperArm + f * Proportions.forearm + p[bone: .hand(s)].up * Proportions.hand
        }
    }
    /// The same for both arms; the right one is the mirror image.
    public mutating func aim(upperArm u: V3, forearm f: V3) {
        aim(.left, upperArm: u, forearm: f)
        aim(.right, upperArm: V3(-u.x, u.y, u.z), forearm: V3(-f.x, f.y, f.z))
    }
}

/// The path of a handle on a machine lever: a circle around a pivot.
public struct Arc: Sendable {
    public var pivot: V3, start: V3, axis: V3, degrees: Double
    /// From `start`, `degrees` around `pivot`. The default axis swings the handle forward over the top.
    public init(pivot: V3, start: V3, degrees: Double, axis: V3 = V3(1, 0, 0)) {
        self.pivot = pivot; self.start = start; self.axis = normalize(axis); self.degrees = degrees
    }
    public func point(_ u: Double) -> V3 { pivot + rotate(start - pivot, around: axis, degrees: degrees * u) }
    public var mirrored: Arc {
        Arc(pivot: V3(-pivot.x, pivot.y, pivot.z), start: V3(-start.x, start.y, start.z), degrees: degrees,
            axis: V3(axis.x, -axis.y, -axis.z))
    }
}

/// One moment of a movement: what a ``FigureStyle`` draws.
public struct MotionScene: Sendable {
    public var pose: Pose
    public var equipment: [Equipment]
    public var primary: [Muscle]
    public var secondary: [Muscle]
    public var sides: [Side]
    /// The motion path; empty when the scene was not made by a movement.
    public var track = MotionTrack()
    public var progress = 0.0

    public init(pose: Pose, equipment: [Equipment] = [], primary: [Muscle] = [], secondary: [Muscle] = [],
                sides: [Side] = Side.allCases) {
        self.sides = sides; self.pose = pose; self.equipment = equipment; self.primary = primary; self.secondary = secondary
    }
    /// Points around the patch of floor that carries the feet and the equipment.
    public var floorRing: [V3] {
        var p = Side.allCases.flatMap { [pose[.ball($0)], pose[.heel($0)]] }
        if equipment.contains(where: { $0.kind == .frame }) { p += equipment.filter { $0.kind == .frame }.flatMap(\.solid.corners) }
        p = p.filter { $0.y < 0.1 }
        guard let f = p.first else { return [] }
        let lo = p.reduce(f) { V3(min($0.x, $1.x), 0, min($0.z, $1.z)) }, hi = p.reduce(f) { V3(max($0.x, $1.x), 0, max($0.z, $1.z)) }
        let c = (lo + hi) / 2, r = (hi - lo) / 2
        return (0..<24).map { i in
            let t = Double(i) * .pi / 12
            return c + V3(cos(t) * (r.x * 1.1 + 0.22), 0, sin(t) * (r.z * 1.1 + 0.22))
        }
    }
    /// The fill for a muscle on one side, or nil when it does not work in this exercise.
    public func role(of muscle: Muscle, on side: Side) -> FillRole? {
        guard sides.contains(side) else { return nil }
        if primary.contains(muscle) { return .workingMusclePrimary }
        if secondary.contains(muscle) { return .workingMuscleSecondary }
        return nil
    }
}

/// The way of the weight (or of the body, or the feet) from the start to the turning point, drawn beside the lifter.
public struct MotionTrack: Sendable {
    public private(set) var points: [V3] = []
    /// Points the line has to stay clear of.
    private var clear: [V3] = []
    private var side = 1.0

    init() {}
    init(_ points: [V3], clear: [V3], side: Double?, rest: Camera) {
        self.points = points
        guard let a = points.first, let b = points.last, length(b - a) > 0.02 else { self.points = []; return }
        let way = b - a, l = length(way), u = way / l
        self.clear = clear.filter { let d = dot($0 - a, u); return d > -0.14 && d < l + 0.14 }
        let axes = Projector(camera: rest, size: .zero, target: .zero, zoom: 1)
        if let side { self.side = side } else {
            let n = normal(axes)
            self.side = reach(n) <= reach(n * -1) ? 1 : -1
        }
    }
    /// Across the path on the screen: to the right of a steep path, above a level one.
    private func normal(_ view: Projector) -> V3 {
        guard let a = points.first, let b = points.last else { return view.right }
        let n = cross(b - a, view.toward), l = length(n)
        if l < 1e-6 { return view.right }
        return n / l * (dot(n, view.right + view.up * 0.6) < 0 ? -1 : 1)
    }
    private func reach(_ n: V3) -> Double {
        guard let a = points.first else { return 0 }
        return max(0, clear.map { dot($0 - a, n) }.max() ?? 0)
    }
    /// The path moved out beside the lifter for a camera, and how much it says from there: 0 when it runs towards the viewer.
    public func placed(for view: Projector) -> (points: [V3], strength: Double) {
        guard let a = points.first, let b = points.last else { return ([], 0) }
        let n = normal(view) * side, own = points.map { dot($0 - a, n) }.min() ?? 0, off = n * (reach(n) + 0.07 - own), way = b - a
        let flat = way - view.toward * dot(way, view.toward)
        return (points.map { $0 + off }, smoothstep(0.10, 0.20, length(flat)))
    }
    public func point(_ u: Double, on p: [V3]) -> V3 {
        guard p.count > 1 else { return .zero }
        let x = clamp(u, 0, 1) * Double(p.count - 1), i = min(Int(x), p.count - 2)
        return mix(p[i], p[i + 1], x - Double(i))
    }
}
