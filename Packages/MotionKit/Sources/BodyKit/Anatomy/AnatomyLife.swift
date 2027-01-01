import Foundation
import MotionKit

/// What makes the movement human: an easy tempo with a short hold, breath, and a body that follows a little late.
/// Call ``advance(_:)`` for every picture, then ``moment(_:)``. ``step(_:)`` is the step of `life.js`: the same steps give the
/// same numbers.
///
/// It is a body that goes on, not a loop that is played again: no two repetitions are quite the same, and where one ends and the
/// next begins there is nothing that could jump.
public struct AnatomyLife: Sendable {
    public let movementID: String
    /// The lift is the way out (press, row, curl), not the way back (squat).
    public let liftFirst: Bool
    /// One arm follows a little late (free dumbbells), and the upper body answers the weight (standing lifts).
    public let lateRight, standing: Bool
    /// Seconds of lift, hold, lower, rest; and how hard the muscle works at the start of each.
    let times, loads: [Double]

    var phase = 0
    var at = 0.0, length = 0.8
    /// How many lifts have begun.
    public private(set) var repetitions = 0
    var velocity = 0.0, goal = 0.0, lift = 0.0, lastVelocity = 0.0
    var past: [(time: Double, u: Double)] = []
    var time = 0.0, breath = 0.0, lean = 0.0, leanVelocity = 0.0, nod = 0.0
    /// Place on the path now (0 = start, 1 = turning point); it may pass both ends a little.
    public private(set) var progress = 0.0
    /// How far the chest is open: the value of ``AnatomyShapes/ribs(_:)``.
    public private(set) var chest = 0.0
    /// How hard the working muscle works now, 0...1: the tension of the shader.
    public private(set) var load = 0.5

    /// 0...1: how awake it is after ``start(from:)``; time runs slower at first.
    private var wake = 1.0

    static let standingLifts: Set<String> = ["db-biceps-curl", "barbell-back-squat", "goblet-squat", "hammer-curl", "standing-lateral-raises"]

    public init(_ movement: Movement) { self.init(id: movement.id, tempo: movement.tempo) }

    public init(id: String, tempo: Tempo) {
        movementID = id
        liftFirst = tempo.liftFirst
        func has(_ words: [String]) -> Bool { words.contains { id.contains($0) } }
        lateRight = (id.hasPrefix("db-") || id.contains("-db-") || has(["lateral-raises", "hammer"]))
            && !has(["one-arm", "overhead", "incline", "bench", "supported"])
        standing = Self.standingLifts.contains(id)
        let lifting = max(liftFirst ? tempo.out : tempo.back, 1) * 1.55, lowering = max(liftFirst ? tempo.back : tempo.out, 1.6) * 1.42
        times = [lifting, liftFirst ? 0.48 : 0.75, lowering, liftFirst ? 0.6 : 0.28]
        loads = liftFirst ? [1, 0.92, 0.74, 0.5] : [1, 0.5, 0.78, 1]
        phase = liftFirst ? 3 : 1
        aim()
        progress = goal
    }

    private var duration: Double { times[0] + times[1] + times[2] + times[3] }

    /// Where the repetition is, 0...1.
    public var share: Double { (times[0..<phase].reduce(0, +) + at / length * times[phase]) / duration }

    /// Shortness of the working muscle, 0 stretched ... 1 short.
    public var short: Double { min(max(liftFirst ? progress : 1 - progress, 0), 1) }

    /// Jumps to a place of the repetition.
    public mutating func seek(_ x: Double) {
        var r = min(max(x, 0), 0.9999) * duration, i = 0
        while r >= times[i], i < 3 { r -= times[i]; i += 1 }
        phase = i; length = times[i]; at = r
        aim()
        progress = goal; velocity = 0; past = []; lean = 0; leanVelocity = 0; load = loads[i]
    }

    /// Goes on from a still picture at a place on the path: with its place, its full tension and no breath, so nothing jumps. The
    /// weight goes up from there; from its highest point it is held first.
    public mutating func start(from place: Double) {
        let lifted = min(max(liftFirst ? place : 1 - place, 0), 1)
        at = 0
        if lifted < 0.002 {
            phase = 3
        } else if lifted > 0.985 {
            phase = 1
        } else {
            phase = 0
            length = times[0]
            var low = 0.0, high = length
            for _ in 0..<30 {
                at = (low + high) / 2
                aim()
                if lift < lifted { low = at } else { high = at }
            }
        }
        length = times[phase]
        aim()
        progress = min(max(place, 0), 1)
        velocity = 0; lastVelocity = 0; past = []; lean = 0; leanVelocity = 0
        breath = 0; chest = 0; nod = 0; load = 1; wake = 0
    }

    /// The time since the last picture: in steps of at most 1/25 s. After a longer gap (the app was busy) it goes on where it was,
    /// at most a tenth of a second later.
    public mutating func advance(_ seconds: Double) {
        let time = min(max(seconds, 0), 0.1)
        guard time > 0 else { return }
        let parts = (time * 25).rounded(.up), part = time / parts
        for _ in 0..<Int(parts) {
            wake = min(wake + part / 0.7, 1)
            step(part * wake * wake * (3 - 2 * wake))
        }
    }

    /// Way at share `s` of the time: soft start over `a`, even middle, soft stop over `b`.
    static func glide(_ s: Double, _ a: Double, _ b: Double) -> Double {
        let s = min(max(s, 0), 1)
        func f(_ q: Double) -> Double { q * q * q - pow(q, 4) / 2 }
        let x = s < a ? a * f(s / a) : s > 1 - b ? 1 - a / 2 - b / 2 - b * f((1 - s) / b) : a / 2 + s - a
        return x / (1 - a / 2 - b / 2)
    }
    static func wander(_ t: Double, _ a: Double, _ b: Double) -> Double { 0.6 * sin(t * a) + 0.4 * sin(t * b + 1.7) }

    private mutating func aim() {
        let s = at / length
        let x: Double // 0 = weight at rest, 1 = fully lifted
        switch phase {
        case 0: x = Self.glide(s, 0.34, 0.50) + 0.012 * sin(Double.pi * 2 * s) * s
        case 1: x = 1 - 0.012 * s * s
        case 2: x = 0.988 * (1 - Self.glide(s, 0.30, 0.52))
        default: x = 0
        }
        lift = x
        goal = liftFirst ? x : 1 - x
    }

    /// `dt`: seconds since the last picture; at most 0.05 count.
    public mutating func step(_ seconds: Double) {
        let dt = min(seconds, 0.05)
        time += dt; at += dt
        if at >= length {
            at -= length
            phase = (phase + 1) % 4
            if phase == 0 { repetitions += 1 }
            let spread = 1 + 0.05 * Self.wander(Double(repetitions) * 2.1 + Double(phase), 1.3, 3.1)
            let longRest = phase == (liftFirst ? 3 : 1) && repetitions % 5 == 4
            length = times[phase] * spread + (longRest ? 0.8 : 0)
        }
        aim()
        let parts = max(1, Int((dt / 0.008).rounded(.up))), h = dt / Double(parts), w = 15.0
        for _ in 0..<parts { // the body follows the plan a little late and settles
            let pull = w * w * (goal - progress), drag = 2 * 0.62 * w * velocity
            velocity += (pull - drag) * h
            progress += velocity * h
        }
        past.insert((time, progress), at: 0)
        while past.count > 2, past[past.count - 2].time < time - 0.2 { past.removeLast() }
        func follow(_ rate: Double) -> Double { 1 - exp(-dt * rate) }
        let acceleration = (velocity - lastVelocity) / max(dt, 0.001)
        lastVelocity = velocity
        load += (loads[phase] - load) * follow(phase == 0 ? 7 : 3)
        let air = [-0.75, liftFirst ? -0.35 : 0.2, 0.9, 0.6][phase] // in on the way down, out on the way up
        breath += (air - breath) * follow(1.9)
        chest += (breath - chest) * follow(6)
        let push = standing ? min(max(acceleration * (liftFirst ? 1 : -1) * 0.0016, -0.012), 0.012) : 0
        leanVelocity += (-38 * (lean - push) - 7 * leanVelocity) * dt
        lean += leanVelocity * dt
        nod += ((phase == 0 ? 0.035 : phase == 2 ? -0.012 : 0.005) - nod) * follow(2.5)
    }

    /// The place on the path `seconds` ago.
    private func late(_ seconds: Double) -> Double {
        let t = time - seconds
        for i in past.indices.dropFirst() where past[i].time <= t {
            let q = (t - past[i].time) / max(past[i - 1].time - past[i].time, 1e-4)
            return past[i].u + (past[i - 1].u - past[i].u) * q
        }
        return past.last?.u ?? progress
    }

    /// The turn and shift of everything above the feet, for what the hands hold: `rows * p + offset`.
    public struct Lean: Sendable, Equatable {
        public var row0, row1, row2, offset: SIMD3<Double>
        public func apply(_ p: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3((row0 * p).sum(), (row1 * p).sum(), (row2 * p).sum()) + offset
        }
    }

    public struct Moment: Sendable {
        public var skeleton: BodySkeleton
        /// Where the equipment and the right arm's own equipment are on the path.
        public var progress, rightProgress: Double
        public var lean: Lean?
    }

    /// This moment. `skeleton` gives the movement's skeleton at a place on the path.
    public func moment(_ skeleton: (Double) -> BodySkeleton) -> Moment {
        let u = progress, right = lateRight ? late(0.045 + 0.02 * sin(time * 0.7)) : u
        var k = skeleton(u)
        if lateRight { // clavicle, upper arm, forearm, hand of the right side
            let r = skeleton(right)
            for i in 12...15 { k.bones[i] = r.bones[i] }
        }
        // Breath lifts the collar bones, the head floats.
        for s in 0..<2 { k.bones[BodySkeleton.clavicle(s)].origin += k.bones[BodySkeleton.thorax].up * (0.0035 * chest) }
        let head = BodySkeleton.head, neck = BodySkeleton.neck
        let side = RigMath.norm(RigMath.cross(k.bones[head].up, k.bones[head].front))
        let tip = RigMath.axisAngle(side, -nod * 0.9 + 0.012 * Self.wander(time, 0.9, 1.43) - 0.012 * chest)
        let look = RigMath.axisAngle(k.bones[head].up, 0.03 * Self.wander(time, 0.37, 0.61))
        let turn = look * tip
        k.bones[head].up = turn * k.bones[head].up
        k.bones[head].front = turn * k.bones[head].front
        let half = RigMath.axisAngle(side, -nod * 0.4)
        k.bones[neck].up = half * k.bones[neck].up
        k.bones[neck].front = half * k.bones[neck].front
        let raised = half * k.bones[neck].up - k.bones[neck].up
        k.bones[head].origin += raised * 0.08

        var out: Lean?
        if standing { // the feet stay, everything above answers the weight
            let feet = k.bones[BodySkeleton.foot(0)].origin + k.bones[BodySkeleton.foot(1)].origin
            let o = feet * 0.5
            let forward = RigMath.axisAngle(SIMD3(1, 0, 0), -lean + 0.0035 * Self.wander(time, 0.8, 1.27))
            let sideways = RigMath.axisAngle(SIMD3(0, 0, 1), 0.003 * Self.wander(time, 0.53, 0.97))
            let r = forward * sideways
            for i in k.bones.indices where i != BodySkeleton.foot(0) && i != BodySkeleton.foot(1) {
                k.bones[i].origin = o + r * (k.bones[i].origin - o)
                k.bones[i].up = r * k.bones[i].up
                k.bones[i].front = r * k.bones[i].front
            }
            out = Lean(row0: r.r0, row1: r.r1, row2: r.r2, offset: o - r * o)
        }
        return Moment(skeleton: k, progress: u, rightProgress: right, lean: out)
    }
}
