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

/// One exercise: key poses along a path, a tempo and the equipment.
///
/// `keys` are the body at places on the path: 0 is the start of a repetition, 1 the turning point; add more in
/// between when a straight blend is not right. Everything else (loop, timing, bone lengths, hands on the
/// handle) follows.
public struct Movement: Sendable, Identifiable {
    /// The English catalogue name in kebab case, for example "barbell-back-squat".
    public let id: String
    /// The name exactly as in the exercise catalogue.
    public let name: String
    public let primary: [MuscleGroup]
    public let secondary: [MuscleGroup]
    /// The sides that work; one side for one-arm and one-leg exercises.
    public let sides: [Side]
    public let tempo: Tempo
    /// The angle that explains the exercise best.
    public let view: Camera
    let keys: [(at: Double, pose: PoseSpec)]
    let adjust: (@Sendable (inout PoseSpec, Double) -> Void)?
    let gear: @Sendable (RigContext) -> [Equipment]
    /// The way of each working hand from the start to the turning point, in world space. Computed once.
    public private(set) var handPaths: [[V3]] = []

    /// - Parameters:
    ///   - adjust: Optional last touch on the blended pose at a place on the path, for exact paths such as
    ///     the arc of a lever (``Arc``) or a bar that stays over the foot (``PoseSpec/balance(_:overZ:)``).
    public init(_ id: String, _ name: String, primary: [MuscleGroup], secondary: [MuscleGroup] = [], sides: [Side] = Side.allCases,
                tempo: Tempo, view: Camera, keys: [(Double, PoseSpec)],
                adjust: (@Sendable (inout PoseSpec, Double) -> Void)? = nil,
                equipment: @escaping @Sendable (RigContext) -> [Equipment]) {
        self.id = id; self.name = name; self.primary = primary; self.secondary = secondary; self.sides = sides
        self.tempo = tempo; self.view = view; self.adjust = adjust; self.gear = equipment
        self.keys = keys.map { (at: $0.0, pose: $0.1) }.sorted { $0.at < $1.at }
        precondition(!keys.isEmpty, "A movement needs at least one key pose")
        let way = (0...16).map { pose(atProgress: Double($0) / 16) }
        handPaths = sides.map { s in way.map { $0[.grip(s)] } }
    }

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
        scene.handPaths = handPaths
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

extension PoseSpec {
    /// Moves the hips forward or back so that a point of the chest (for example the bar) stays above `z`.
    public mutating func balance(_ chestPoint: V3, overZ z: Double) {
        let p = PoseSolver.solve(self).chest.point(chestPoint)
        hips.z += z - p.z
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
    public var primary: [MuscleGroup]
    public var secondary: [MuscleGroup]
    public var sides: [Side]
    /// See ``Movement/handPaths``; empty when the scene was not made by a movement.
    public var handPaths: [[V3]] = []

    public init(pose: Pose, equipment: [Equipment] = [], primary: [MuscleGroup] = [], secondary: [MuscleGroup] = [],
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
    public func role(of group: MuscleGroup, on side: Side) -> FillRole? {
        guard sides.contains(side) else { return nil }
        if primary.contains(group) { return .workingMusclePrimary }
        if secondary.contains(group) { return .workingMuscleSecondary }
        return nil
    }
}
