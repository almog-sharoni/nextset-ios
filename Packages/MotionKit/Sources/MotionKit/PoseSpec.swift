import Foundation

/// The space a hand target is given in. A bar on the back moves with the chest; a machine handle does not.
public enum Space: Sendable, Equatable { case world, chest, hips }

/// Where one hand is and how the arm gets there.
public struct ArmSpec: Sendable, Equatable {
    /// Middle of the handle inside the fist. The hand is pinned here.
    public var grip: V3
    /// Direction of the handle, towards the thumb.
    public var handle: V3
    /// The direction the elbow points in (away from the shoulder-hand line).
    public var elbow: V3
    public var space: Space
    /// Extra shoulder blade movement in degrees: up, and forward (negative = pulled back).
    public var shrug = 0.0, reach = 0.0
    /// Set for a palm that lies flat: the way the fingers point. The hand is then not a fist.
    public var fingers: V3?
    /// For a flat hand: the way the palm faces. Down when nil.
    public var palm: V3?

    public init(grip: V3, handle: V3, elbow: V3, in space: Space = .world,
                shrug: Double = 0, reach: Double = 0, fingers: V3? = nil, palm: V3? = nil) {
        self.grip = grip; self.handle = handle; self.elbow = elbow; self.space = space
        self.shrug = shrug; self.reach = reach; self.fingers = fingers; self.palm = palm
    }
    /// Arm hanging at the side (`space` chest). Give positions for the LEFT arm; the right one is mirrored.
    public static let hanging = ArmSpec(grip: V3(0.24, -0.43, 0.02), handle: V3(0, 0, 1), elbow: V3(0.3, 0, -1), in: .chest)
    public var mirrored: ArmSpec {
        var a = self
        a.grip.x *= -1; a.handle.x *= -1; a.elbow.x *= -1; a.fingers?.x *= -1; a.palm?.x *= -1
        return a
    }
}

/// Where one foot is and how the leg gets there.
public struct LegSpec: Sendable, Equatable {
    public enum Mode: Sendable, Equatable { case planted, kneeling }
    public var mode: Mode
    /// Planted: the ball of the foot on the sole (y = 0 is the floor). Pinned.
    /// Kneeling: `x` and `y` of the knee joint; `z` is found so that the thigh keeps its length.
    public var point: V3
    /// Degrees the toes turn outwards, and how far the knee points further out than the toes.
    public var toeOut: Double, kneeOut: Double
    /// Degrees the heel is lifted around the ball (calf raise), and the slope of the platform
    /// (0 = floor, 90 = a vertical plate in front of the lifter).
    public var heelLift: Double, slope: Double

    public init(_ mode: Mode = .planted, at point: V3, toeOut: Double = 10, kneeOut: Double = 0,
                heelLift: Double = 0, slope: Double = 0) {
        self.mode = mode; self.point = point; self.toeOut = toeOut; self.kneeOut = kneeOut
        self.heelLift = heelLift; self.slope = slope
    }
    public var mirrored: LegSpec { var l = self; l.point.x *= -1; return l }
}

/// One key pose: a handful of numbers. ``Movement`` blends key poses, the solver makes a body of them.
public struct PoseSpec: Sendable, Equatable {
    /// Middle between the two hip joints.
    public var hips: V3
    /// Degrees: pelvis tipped forward, turned to the left, tipped to the left.
    public var lean: Double, turn: Double, tilt: Double
    /// Degrees between pelvis and chest: positive rounds forward, negative arches; and chest turn to the left.
    public var spine: Double, twist: Double
    /// Degrees the head looks down (negative: up) relative to the chest.
    public var head: Double
    public var leftArm: ArmSpec, rightArm: ArmSpec
    public var leftLeg: LegSpec, rightLeg: LegSpec

    /// Symmetric pose: give the left arm and leg, the right ones are mirrored.
    public init(hips: V3, lean: Double = 0, spine: Double = 0, head: Double = 0,
                arms: ArmSpec = .hanging, legs: LegSpec) {
        self.init(hips: hips, lean: lean, spine: spine, head: head,
                  leftArm: arms, rightArm: arms.mirrored, leftLeg: legs, rightLeg: legs.mirrored)
    }
    public init(hips: V3, lean: Double = 0, turn: Double = 0, tilt: Double = 0, spine: Double = 0, twist: Double = 0,
                head: Double = 0, leftArm: ArmSpec, rightArm: ArmSpec, leftLeg: LegSpec, rightLeg: LegSpec) {
        self.hips = hips; self.lean = lean; self.turn = turn; self.tilt = tilt; self.spine = spine; self.twist = twist
        self.head = head; self.leftArm = leftArm; self.rightArm = rightArm; self.leftLeg = leftLeg; self.rightLeg = rightLeg
    }
    public subscript(arm s: Side) -> ArmSpec {
        get { s == .left ? leftArm : rightArm }
        set { if s == .left { leftArm = newValue } else { rightArm = newValue } }
    }
    public subscript(leg s: Side) -> LegSpec {
        get { s == .left ? leftLeg : rightLeg }
        set { if s == .left { leftLeg = newValue } else { rightLeg = newValue } }
    }
    /// A copy with changes: `top.with { $0.lean = 40 }`.
    public func with(_ change: (inout PoseSpec) -> Void) -> PoseSpec { var c = self; change(&c); return c }

    /// Visits every number in a fixed order; blending is built on this.
    mutating func visit(_ f: (inout Double) -> Void) {
        func v(_ p: inout V3) { f(&p.x); f(&p.y); f(&p.z) }
        func arm(_ a: inout ArmSpec) {
            v(&a.grip); v(&a.handle); v(&a.elbow); f(&a.shrug); f(&a.reach)
            if var d = a.fingers { v(&d); a.fingers = d }
            if var d = a.palm { v(&d); a.palm = d }
        }
        func leg(_ l: inout LegSpec) { v(&l.point); f(&l.toeOut); f(&l.kneeOut); f(&l.heelLift); f(&l.slope) }
        v(&hips); f(&lean); f(&turn); f(&tilt); f(&spine); f(&twist); f(&head)
        arm(&leftArm); arm(&rightArm); leg(&leftLeg); leg(&rightLeg)
    }
    var numbers: [Double] { var c = self, out: [Double] = []; c.visit { out.append($0) }; return out }
    func replacingNumbers(_ n: [Double]) -> PoseSpec {
        var c = self, i = 0
        c.visit { $0 = n[i]; i += 1 }
        return c
    }
}
