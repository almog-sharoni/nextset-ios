import Foundation

public enum Side: String, CaseIterable, Sendable, Hashable {
    case left, right
    /// +1 for the left side (+X), -1 for the right side.
    public var sign: Double { self == .left ? 1 : -1 }
    public var other: Side { self == .left ? .right : .left }
}

public enum Joint: Hashable, Sendable {
    case pelvis, waist, ribs, neck, skull, crown
    case sternum(Side), shoulder(Side), elbow(Side), wrist(Side), grip(Side)
    case hip(Side), knee(Side), ankle(Side), heel(Side), ball(Side), toe(Side)

    public static let all: [Joint] = [.pelvis, .waist, .ribs, .neck, .skull, .crown] + Side.allCases.flatMap {
        [.sternum($0), .shoulder($0), .elbow($0), .wrist($0), .grip($0),
         .hip($0), .knee($0), .ankle($0), .heel($0), .ball($0), .toe($0)]
    }
}

public enum Bone: Hashable, Sendable {
    case pelvis, lumbar, thorax, neck, head
    case clavicle(Side), upperArm(Side), forearm(Side), hand(Side)
    case thigh(Side), shin(Side), foot(Side)

    public static let all: [Bone] = [.pelvis, .lumbar, .thorax, .neck, .head] + Side.allCases.flatMap {
        [.clavicle($0), .upperArm($0), .forearm($0), .hand($0), .thigh($0), .shin($0), .foot($0)]
    }

    public var side: Side? {
        switch self {
        case .pelvis, .lumbar, .thorax, .neck, .head: nil
        case .clavicle(let s), .upperArm(let s), .forearm(let s), .hand(let s), .thigh(let s), .shin(let s), .foot(let s): s
        }
    }
    public var joints: (from: Joint, to: Joint) {
        switch self {
        case .pelvis: (.pelvis, .waist)
        case .lumbar: (.waist, .ribs)
        case .thorax: (.ribs, .neck)
        case .neck: (.neck, .skull)
        case .head: (.skull, .crown)
        case .clavicle(let s): (.sternum(s), .shoulder(s))
        case .upperArm(let s): (.shoulder(s), .elbow(s))
        case .forearm(let s): (.elbow(s), .wrist(s))
        case .hand(let s): (.wrist(s), .grip(s))
        case .thigh(let s): (.hip(s), .knee(s))
        case .shin(let s): (.knee(s), .ankle(s))
        case .foot(let s): (.ankle(s), .ball(s))
        }
    }
}

/// Bone lengths of an adult of 1.78 m (metres), after the usual segment ratios of body height.
public enum Proportions {
    public static let pelvis = 0.11, lumbar = 0.16, thorax = 0.25, neck = 0.085, head = 0.215
    public static let hipHalfWidth = 0.09
    /// Inner end of the collarbone and the resting shoulder joint, in the thorax frame.
    public static let sternum = V3(0.025, 0.205, 0.045)
    public static let shoulder = V3(0.185, 0.200, -0.005)
    public static let upperArm = 0.30, forearm = 0.26
    /// Wrist to the middle of the closed fist, where a handle sits.
    public static let hand = 0.078
    public static let thigh = 0.435, shin = 0.43
    /// The ankle above the sole, and how far the ball, heel and toe lie from it.
    public static let ankleHeight = 0.08, ankleToBall = 0.125, heelBack = 0.05, toeLength = 0.075

    public static func length(_ bone: Bone) -> Double {
        switch bone {
        case .pelvis: pelvis
        case .lumbar: lumbar
        case .thorax: thorax
        case .neck: neck
        case .head: head
        case .clavicle: MotionKit.length(shoulder - sternum)
        case .upperArm: upperArm
        case .forearm: forearm
        case .hand: hand
        case .thigh: thigh
        case .shin: shin
        case .foot: (ankleHeight * ankleHeight + ankleToBall * ankleToBall).squareRoot()
        }
    }
}

/// Healthy ranges of motion in degrees. The solver never bends elbows and knees past them; the
/// tests hold every movement to all of them.
public enum JointLimits {
    public static let knee = 0.0...150.0
    public static let elbow = 0.0...150.0
    /// Thigh against the pelvis: 0 = standing, positive = knee to chest.
    public static let hipFlexion = -25.0...130.0
    /// Shin against the foot: positive = toes towards the shin.
    public static let ankle = -60.0...40.0
    /// Upper arm against the chest: 0 = hanging, 180 = overhead.
    public static let shoulder = 0.0...180.0
    /// A fist bent towards the thumb or the little finger, either way.
    public static let sidewaysWrist = 0.0...40.0
    /// Hand against the forearm.
    public static let wrist = 0.0...70.0
    /// The palm flat on a bench bends the wrist further than a grip does.
    public static let flatWrist = 0.0...95.0
    /// Pelvis against the chest.
    public static let spine = -30.0...60.0
}

/// A solved body: every joint, every bone frame. Plain values, safe to share.
public struct Pose: Sendable {
    public internal(set) var joints: [Joint: V3] = [:]
    public internal(set) var frames: [Bone: Frame] = [:]
    /// How far (metres) a hand or foot misses its target. 0 when the pose is reachable.
    public internal(set) var miss: Double = 0
    /// Direction of the held handle, towards the thumb.
    public internal(set) var handle: [Side: V3] = [:]
    /// Hands that lie flat on a surface instead of gripping.
    public internal(set) var flatHands: Set<Side> = []

    public subscript(_ j: Joint) -> V3 { joints[j] ?? .zero }
    /// The frame at the near end of a bone (see ``Frame``).
    public subscript(bone b: Bone) -> Frame { frames[b] ?? Frame() }
    public var chest: Frame { self[bone: .thorax] }
    public var hips: Frame { self[bone: .pelvis] }

    public func flexion(knee s: Side) -> Double { angle(self[bone: .thigh(s)].up, self[bone: .shin(s)].up) }
    public func flexion(elbow s: Side) -> Double { angle(self[bone: .upperArm(s)].up, self[bone: .forearm(s)].up) }
    public func flexion(hip s: Side) -> Double {
        let d = self[bone: .thigh(s)].up, p = hips
        return degrees(atan2(dot(d, p.front), -dot(d, p.up)))
    }
    public func flexion(ankle s: Side) -> Double {
        let f = normalize(self[.ball(s)] - self[.heel(s)])
        return angle(self[bone: .shin(s)].up, f) - 90
    }
    public func elevation(shoulder s: Side) -> Double { angle(self[bone: .upperArm(s)].up, -chest.up) }
    /// How far a fist is bent sideways, in degrees: positive when the forearm leans towards the thumb side of the
    /// handle. The fist is square to its handle, so this is the angle between the forearm and that square plane.
    /// 0 for a flat hand.
    public func sideways(wrist s: Side) -> Double {
        guard !flatHands.contains(s), let h = handle[s] else { return 0 }
        return degrees(asin(clamp(dot(self[bone: .forearm(s)].up, h), -1, 1)))
    }
    public func bend(wrist s: Side) -> Double { angle(self[bone: .forearm(s)].up, self[bone: .hand(s)].up) }
    public var spineFlexion: Double {
        let c = chest.up, p = hips
        return degrees(atan2(dot(c, p.front), dot(c, p.up)))
    }
}
