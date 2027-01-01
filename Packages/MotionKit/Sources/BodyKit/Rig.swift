import Foundation

/// From MotionKit's skeleton to the 46 bones that move the skin: halves in the joints (so that an elbow or hip keeps
/// its thickness) and steps along the limbs (so that a turning hand does not wring the forearm).
public enum BodyRig {
    static let sideBones = ["clavicle", "shoulderHalf", "armSwing", "armMid", "armTurn", "elbowHalf", "fore1", "fore2", "fore3",
                            "wristHalf", "hand", "hipHalf", "thighSwing", "thighTurn", "kneeHalf", "shin", "ankleHalf", "foot", "toes"]
    /// The skin bones, in the order of the weights in the body files.
    public static let names = ["pelvis", "spineA", "lumbar", "spineB", "thorax", "neckHalf", "neck", "head"]
        + ["L", "R"].flatMap { side in sideBones.map { $0 + side } }
    public static let boneCount = 46
    /// Floats of one bone matrix: three rows of [rotation | translation].
    public static let floatsPerBone = 12

    static let upperArm = 0.30, forearm = 0.26, thigh = 0.435, shin = 0.43

    /// Names of the rest-pose joints of a body file, in the order of the file.
    public static let bindNames = ["pelvis", "lumbar", "thorax", "neck", "head",
                                   "clavicleL", "upperArmL", "forearmL", "handL", "thighL", "shinL", "footL", "toesL",
                                   "clavicleR", "upperArmR", "forearmR", "handR", "thighR", "shinR", "footR", "toesR"]
    // Places in `bindNames`.
    private enum Bind: Int { case clavicle = 5, upperArm, forearm, hand, thigh, shin, foot, toes
        func callAsFunction(_ side: Int) -> Int { rawValue + side * 8 }
    }
    // Places of the per-side skin bones behind the eight of the trunk.
    private enum Skin: Int { case clavicle, shoulderHalf, armSwing, armMid, armTurn, elbowHalf, fore1, fore2, fore3, wristHalf, hand,
                                  hipHalf, thighSwing, thighTurn, kneeHalf, shin, ankleHalf, foot, toes
        func callAsFunction(_ side: Int) -> Int { 8 + side * 19 + rawValue }
    }

    /// The bend of the joints of one side, radians; all zero in the rest pose.
    public struct SideAngles: Sendable, Equatable {
        public var give = 0.0, twist = 0.0, elbow = 0.0, armTwist = 0.0, legTwist = 0.0, wrist = 0.0, knee = 0.0
        /// Turn of the upper arm and of the thigh against the trunk, as quaternions (x, y, z, w).
        public var arm = SIMD4<Double>(0, 0, 0, 1), leg = SIMD4<Double>(0, 0, 0, 1)
    }
    public struct Angles: Sendable, Equatable {
        public var spine = 0.0
        public var left = SideAngles(), right = SideAngles()
        subscript(side: Int) -> SideAngles { side == 0 ? left : right }
    }

    public struct Result: Sendable {
        /// ``boneCount`` matrices of ``floatsPerBone`` floats: rest pose to world. A compute step takes them as they are.
        public var matrices: [Float]
        public var angles: Angles
        /// Where the joints of the limbs came to lie on this body.
        public var joints = (left: Joints(), right: Joints())
    }
    public struct Joints: Sendable, Equatable {
        public var shoulder = SIMD3<Double>.zero, elbow = SIMD3<Double>.zero, hand = SIMD3<Double>.zero
        public var hip = SIMD3<Double>.zero, knee = SIMD3<Double>.zero, ankle = SIMD3<Double>.zero
    }

    /// Two bones from `root` to `target` with the middle joint towards `pole` (a point).
    private static func twoBone(_ root: SIMD3<Double>, _ target: SIMD3<Double>, _ a: Double, _ b: Double,
                                _ pole: SIMD3<Double>) -> (mid: SIMD3<Double>, end: SIMD3<Double>, bend: SIMD3<Double>) {
        let gap = target - root, dir = RigMath.norm(gap)
        let d = RigMath.clamp(RigMath.length(gap), abs(a - b) + 0.02, (a + b) * 0.9999)
        let along = (a * a - b * b + d * d) / (2 * d), out = max(0, a * a - along * along).squareRoot()
        let bend = RigMath.perp(pole - root, dir)
        return (root + dir * along + bend * out, root + dir * d, bend)
    }

    /// Turn of a hand against the forearm in radians, measured around the forearm. 0 = palm to the biceps side.
    static func turnOf(_ foreUp: SIMD3<Double>, _ foreFront: SIMD3<Double>, _ palm: SIMD3<Double>) -> Double {
        let p = RigMath.perp(palm, foreUp)
        return atan2(dot(RigMath.cross(foreFront, p), foreUp), dot(foreFront, p))
    }

    private static func twistAngle(_ q: SIMD4<Double>, around u: SIMD3<Double>) -> Double {
        let t = 2 * atan2(q.x * u.x + q.y * u.y + q.z * u.z, q.w)
        return t > .pi ? t - 2 * .pi : t < -.pi ? t + 2 * .pi : t
    }

    /// `rest`: the rest pose of the body that is moved (its own shoulders and hips), in the order of ``bindNames``.
    static func pose(_ sk: BodySkeleton, rest bind: [RestJoint], hands: BodyHands) -> Result {
        var out = [Float](repeating: 0, count: boneCount * floatsPerBone)
        var angles = Angles()
        var joints = (left: Joints(), right: Joints())
        func set(_ bone: Int, _ turn: Mat3, _ joint: SIMD3<Double>, _ restJoint: SIMD3<Double>) {
            let t = joint - turn * restJoint, k = bone * floatsPerBone
            for (r, row) in [turn.r0, turn.r1, turn.r2].enumerated() {
                out[k + r * 4] = Float(row.x); out[k + r * 4 + 1] = Float(row.y); out[k + r * 4 + 2] = Float(row.z)
                out[k + r * 4 + 3] = Float(t[r])
            }
        }
        /// The turn that carries the rest frame of a bone to the frame (`up`, `front`).
        func turn(_ b: Int, _ up: SIMD3<Double>, _ front: SIMD3<Double>) -> Mat3 {
            RigMath.frame(up: up, front: front) * bind[b].turn.transposed
        }

        // The trunk. MotionKit order pelvis, lumbar, thorax, neck, head sits at skin bones 0, 2, 4, 6, 7.
        var trunk: [Mat3] = []
        for (b, skin) in [0, 2, 4, 6, 7].enumerated() {
            let bone = sk.bones[b], r = turn(b, bone.up, bone.front)
            trunk.append(r)
            set(skin, r, bone.origin, bind[b].origin)
        }
        for (skin, a, b) in [(1, BodySkeleton.pelvis, BodySkeleton.lumbar), (3, BodySkeleton.lumbar, BodySkeleton.thorax),
                             (5, BodySkeleton.thorax, BodySkeleton.neck)] {
            set(skin, RigMath.between(trunk[a], trunk[b]), sk.bones[b].origin, bind[b].origin)
        }
        let pelvis = sk.bones[BodySkeleton.pelvis], chest = sk.bones[BodySkeleton.thorax].up
        angles.spine = atan2(dot(chest, pelvis.front), dot(chest, pelvis.up))

        let thorax = trunk[BodySkeleton.thorax], hips = trunk[BodySkeleton.pelvis]
        for s in 0..<2 {
            let flat = hands.flat(s)
            var side = SideAngles()
            // Shoulder girdle: MotionKit's collar bone turn, with this body's own shoulder width.
            let collar = sk.bones[BodySkeleton.clavicle(s)], hand = sk.bones[BodySkeleton.hand(s)]
            let collar0 = turn(Bind.clavicle(s), collar.up, collar.front)
            let arm0 = collar0 * (bind[Bind.upperArm(s)].origin - bind[Bind.clavicle(s)].origin), s0 = collar.origin + arm0
            // A nearly straight arm: the shoulder gives the last millimetres, so the elbow never snaps and the hand
            // stays on the bar.
            let gap = hand.origin - s0, far = RigMath.length(gap), soft = 0.006, near = upperArm + forearm - soft - 0.0004
            let give = far > near ? far - near - soft * (1 - exp((near - far) / soft)) : 0
            let shoulder = s0 + gap * (give / far)
            let c = give != 0 ? RigMath.shortest(RigMath.norm(arm0), RigMath.norm(shoulder - collar.origin)) * collar0 : collar0
            set(Skin.clavicle(s), c, collar.origin, bind[Bind.clavicle(s)].origin)
            side.give = give
            // Arm: hand where MotionKit has it, elbow on the same side, lengths of the skeleton.
            let ik = twoBone(shoulder, hand.origin, upperArm, forearm, sk.bones[BodySkeleton.forearm(s)].origin)
            let upU = RigMath.norm(ik.mid - shoulder), upF = RigMath.norm(ik.end - ik.mid), front = ik.bend * -1
            let upperFull = turn(Bind.upperArm(s), upU, front), foreFull = turn(Bind.forearm(s), upF, front)
            let swing = RigMath.shortest(thorax * bind[Bind.upperArm(s)].turn.column1, upU) * thorax
            let sh0 = bind[Bind.upperArm(s)].origin, el0 = bind[Bind.forearm(s)].origin, wr0 = bind[Bind.hand(s)].origin
            set(Skin.shoulderHalf(s), RigMath.between(c, swing), shoulder, sh0)
            set(Skin.armSwing(s), swing, shoulder, sh0)
            set(Skin.armMid(s), RigMath.between(swing, upperFull), shoulder, sh0)
            set(Skin.armTurn(s), upperFull, shoulder, sh0)
            set(Skin.elbowHalf(s), RigMath.between(upperFull, foreFull), ik.mid, el0)
            // Hand: a fist may hold a bar from either side; take the one a human wrist can do.
            var palm = hand.front
            if !flat && hands.turned(s) { palm *= -1 }
            let h = turn(Bind.hand(s), hand.up, palm)
            let handRest = bind[Bind.hand(s)].turn, foreRest = bind[Bind.forearm(s)].turn
            let restTurn = turnOf(foreRest.column1, foreRest.column2, handRest.column2)
            var twist = turnOf(upF, RigMath.perp(front, upF), palm) - restTurn
            while twist > .pi { twist -= 2 * .pi }
            while twist < -.pi { twist += 2 * .pi }
            for (bone, share) in [(Skin.fore1, 0.12), (Skin.fore2, 0.5), (Skin.fore3, 0.9)] {
                set(bone(s), RigMath.axisAngle(upF, twist * share) * foreFull, ik.mid, el0)
            }
            let f3 = RigMath.axisAngle(upF, twist * 0.9) * foreFull
            set(Skin.wristHalf(s), RigMath.between(f3, h), hand.origin, wr0)
            set(Skin.hand(s), h, hand.origin, wr0)
            side.twist = twist
            side.elbow = acos(RigMath.clamp(dot(upU, upF), -1, 1))
            side.arm = RigMath.quaternion(thorax.transposed * swing)
            side.armTwist = twistAngle(RigMath.quaternion(upperFull * swing.transposed), around: upU)

            // Leg: foot where MotionKit has it, this body's own hip width.
            let hip = pelvis.origin + hips * (bind[Bind.thigh(s)].origin - bind[BodySkeleton.pelvis].origin)
            let foot = sk.bones[BodySkeleton.foot(s)], shinBone = sk.bones[BodySkeleton.shin(s)]
            let leg = twoBone(hip, foot.origin, thigh, shin, shinBone.origin)
            let upT = RigMath.norm(leg.mid - hip), upS = RigMath.norm(leg.end - leg.mid)
            let straight = dot(upT, upS) > 0.9995
            let thighFront = straight ? sk.bones[BodySkeleton.thigh(s)].front : leg.bend
            let shinFront = dot(shinBone.front, leg.bend) < 0.3 ? shinBone.front : thighFront
            let thighFull = turn(Bind.thigh(s), upT, thighFront), shinTurn = turn(Bind.shin(s), upS, shinFront)
            let thighSwing = RigMath.shortest(hips * bind[Bind.thigh(s)].turn.column1, upT) * hips
            let hp0 = bind[Bind.thigh(s)].origin, kn0 = bind[Bind.shin(s)].origin, an0 = bind[Bind.foot(s)].origin
            set(Skin.hipHalf(s), RigMath.between(hips, thighSwing), hip, hp0)
            set(Skin.thighSwing(s), RigMath.between(thighSwing, thighFull, 0.35), hip, hp0)
            set(Skin.thighTurn(s), thighFull, hip, hp0)
            set(Skin.kneeHalf(s), RigMath.between(thighFull, shinTurn), leg.mid, kn0)
            set(Skin.shin(s), shinTurn, leg.mid, kn0)
            let footTurn = turn(Bind.foot(s), foot.up, foot.front)
            set(Skin.ankleHalf(s), RigMath.between(shinTurn, footTurn), leg.end, an0)
            set(Skin.foot(s), footTurn, leg.end, an0)
            let ball = leg.end + footTurn * (bind[Bind.toes(s)].origin - an0)
            let toe = s == 0 ? sk.toeLeft : sk.toeRight
            let toeDirection = RigMath.norm(toe - (foot.origin + foot.up * hypot(0.08, 0.125)))
            set(Skin.toes(s), turn(Bind.toes(s), toeDirection, RigMath.cross(toeDirection, footTurn * SIMD3(1, 0, 0))),
                ball, bind[Bind.toes(s)].origin)
            side.legTwist = twistAngle(RigMath.quaternion(thighFull * thighSwing.transposed), around: upT)
            side.wrist = acos(RigMath.clamp(dot(upF, hand.up), -1, 1))
            side.knee = acos(RigMath.clamp(dot(upT, upS), -1, 1))
            side.leg = RigMath.quaternion(hips.transposed * thighSwing)
            if s == 0 { angles.left = side } else { angles.right = side }
            let at = Joints(shoulder: shoulder, elbow: ik.mid, hand: hand.origin, hip: hip, knee: leg.mid, ankle: leg.end)
            if s == 0 { joints.left = at } else { joints.right = at }
        }
        return Result(matrices: out, angles: angles, joints: joints)
    }
}

/// A joint of the rest pose of one body.
struct RestJoint: Sendable {
    var origin: SIMD3<Double>
    var turn: Mat3
}
