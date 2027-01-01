import Foundation

/// Turns a ``PoseSpec`` into a ``Pose``: forward kinematics for the trunk, two-bone inverse
/// kinematics for arms and legs. Bone lengths never change.
public enum PoseSolver {
    /// Two bones from `root` to `target`, the middle joint towards `pole`.
    /// `bend` is the unit direction of the middle joint away from the root-target line.
    static func twoBone(root: V3, target: V3, _ a: Double, _ b: Double, pole: V3, maxFlexion: Double)
        -> (mid: V3, end: V3, bend: V3) {
        let gap = target - root
        let dir = normalize(gap)
        let shortest = (a * a + b * b + 2 * a * b * cos(radians(maxFlexion))).squareRoot()
        let d = clamp(length(gap), shortest, (a + b) * 0.99995)
        let along = (a * a - b * b + d * d) / (2 * d)
        let out = max(0, a * a - along * along).squareRoot()
        let bend = perpendicular(pole, to: dir)
        return (root + dir * along + bend * out, root + dir * d, bend)
    }

    public static func solve(_ spec: PoseSpec) -> Pose {
        var pose = Pose()
        typealias P = Proportions

        // Trunk.
        let pelvis = Frame(origin: spec.hips).turned(yaw: spec.turn).turned(pitch: spec.lean, roll: spec.tilt)
        let lumbar = pelvis.moved(V3(0, P.pelvis, 0)).turned(pitch: spec.spine * 0.55, yaw: spec.twist * 0.4)
        let thorax = lumbar.moved(V3(0, P.lumbar, 0)).turned(pitch: spec.spine * 0.45, yaw: spec.twist * 0.6)
        let neck = thorax.moved(V3(0, P.thorax, 0)).turned(pitch: 14 + spec.head * 0.5)
        let head = neck.moved(V3(0, P.neck, 0)).turned(pitch: -14 + spec.head * 0.5)
        pose.frames[.pelvis] = pelvis; pose.frames[.lumbar] = lumbar; pose.frames[.thorax] = thorax
        pose.frames[.neck] = neck; pose.frames[.head] = head
        pose.joints[.pelvis] = pelvis.origin; pose.joints[.waist] = lumbar.origin; pose.joints[.ribs] = thorax.origin
        pose.joints[.neck] = neck.origin; pose.joints[.skull] = head.origin
        pose.joints[.crown] = head.point(V3(0, P.head, 0))

        for s in Side.allCases {
            solveLeg(spec[leg: s], s, pelvis, &pose)
            solveArm(spec[arm: s], s, pelvis, thorax, &pose)
        }
        return pose
    }

    private static func solveLeg(_ leg: LegSpec, _ s: Side, _ pelvis: Frame, _ pose: inout Pose) {
        typealias P = Proportions
        let hip = pelvis.point(V3(s.sign * P.hipHalfWidth, 0, 0))
        pose.joints[.hip(s)] = hip
        let heading = rotate(V3(0, 0, 1), around: V3(0, 1, 0), degrees: s.sign * leg.toeOut)
        let across = cross(V3(0, 1, 0), heading)

        let knee: V3, ankle: V3, bend: V3
        var foot: V3, instep: V3, flat: V3
        switch leg.mode {
        case .planted:
            flat = rotate(heading, around: across, degrees: -leg.slope)
            foot = rotate(flat, around: across, degrees: leg.heelLift)
            instep = cross(foot, across)
            let target = leg.point - foot * P.ankleToBall + instep * P.ankleHeight
            // The knee goes over the toes; on a sloped plate the toes point up, and so does the knee.
            let out = rotate(heading, around: V3(0, 1, 0), degrees: s.sign * leg.kneeOut)
            let pole = rotate(out, around: normalize(cross(V3(0, 1, 0), out)), degrees: -leg.slope) + V3(0, 0.15, 0)
            let r = twoBone(root: hip, target: target, P.thigh, P.shin, pole: pole, maxFlexion: JointLimits.knee.upperBound)
            knee = r.mid; ankle = r.end; bend = r.bend
            pose.miss = max(pose.miss, length(ankle - target))
        case .kneeling:
            let dx = leg.point.x - hip.x, dy = leg.point.y - hip.y
            let dz = P.thigh * P.thigh - dx * dx - dy * dy
            pose.miss = max(pose.miss, dz < 0 ? (dx * dx + dy * dy).squareRoot() - P.thigh : 0)
            knee = hip + normalize(V3(dx, dy, max(0, dz).squareRoot())) * P.thigh
            let shin = normalize(-heading + V3(0, -0.02, 0))
            ankle = knee + shin * P.shin
            bend = heading
            flat = normalize(shin + V3(0, -0.9, 0)); foot = flat; instep = -perpendicular(V3(0, 1, 0), to: foot)
        }
        pose.joints[.knee(s)] = knee; pose.joints[.ankle(s)] = ankle
        // The foot is rigid: heel and ball are fixed to the ankle. The toes stay flat when the heel lifts.
        let ball = ankle + foot * P.ankleToBall - instep * P.ankleHeight
        pose.joints[.ball(s)] = ball
        pose.joints[.heel(s)] = ankle - foot * P.heelBack - instep * P.ankleHeight
        pose.joints[.toe(s)] = ball + flat * P.toeLength
        pose.frames[.thigh(s)] = Frame(origin: hip, along: knee - hip, front: bend)
        let shinDir = normalize(ankle - knee)
        let shinFront = leg.mode == .kneeling ? V3(0, -1, 0) : bend
        pose.frames[.shin(s)] = Frame(origin: knee, along: shinDir, front: shinFront)
        pose.frames[.foot(s)] = Frame(origin: ankle, along: ball - ankle, front: instep)
    }

    private static func solveArm(_ arm: ArmSpec, _ s: Side, _ pelvis: Frame, _ thorax: Frame, _ pose: inout Pose) {
        typealias P = Proportions
        let space: Frame = switch arm.space {
        case .world: Frame()
        case .chest: thorax
        case .hips: pelvis
        }
        let grip = space.point(arm.grip)
        let handle = normalize(space.direction(arm.handle))
        let pole = normalize(space.direction(arm.elbow))

        // Shoulder girdle: the blade rises with the arm (about a third of a raise over 60 degrees).
        let sternum = thorax.point(V3(P.sternum.x * s.sign, P.sternum.y, P.sternum.z))
        let rest = V3((P.shoulder.x - P.sternum.x) * s.sign, P.shoulder.y - P.sternum.y, P.shoulder.z - P.sternum.z)
        let restJoint = sternum + thorax.direction(rest)
        let raise = angle(grip - restJoint, -thorax.up)
        let up = 20 * smoothstep(60, 170, raise) + arm.shrug
        var c = thorax.direction(rest)
        c = rotate(c, around: thorax.up, degrees: -s.sign * arm.reach)
        c = rotate(c, around: thorax.front, degrees: s.sign * up)
        let shoulder = sternum + c
        pose.joints[.sternum(s)] = sternum; pose.joints[.shoulder(s)] = shoulder
        pose.frames[.clavicle(s)] = Frame(origin: sternum, along: c, front: thorax.front)

        // The fist follows the forearm as far as the handle lets it: solve, turn the hand, repeat.
        var hand = arm.fingers.map { normalize(space.direction($0)) } ?? perpendicular(grip - shoulder, to: handle)
        if arm.fingers == nil {
            for _ in 0..<12 {
                let r = twoBone(root: shoulder, target: grip - hand * P.hand, P.upperArm, P.forearm, pole: pole,
                                maxFlexion: JointLimits.elbow.upperBound)
                hand = normalize(mix(hand, perpendicular(r.end - r.mid, to: handle, fallback: hand), 0.7))
            }
        } else {
            pose.flatHands.insert(s)
        }
        let target = grip - hand * P.hand
        let r = twoBone(root: shoulder, target: target, P.upperArm, P.forearm, pole: pole, maxFlexion: JointLimits.elbow.upperBound)
        pose.miss = max(pose.miss, length(r.end - target))
        pose.joints[.elbow(s)] = r.mid; pose.joints[.wrist(s)] = r.end; pose.joints[.grip(s)] = r.end + hand * P.hand
        pose.frames[.upperArm(s)] = Frame(origin: shoulder, along: r.mid - shoulder, front: -r.bend)
        pose.frames[.forearm(s)] = Frame(origin: r.mid, along: r.end - r.mid, front: -r.bend)
        // Palm side = front of the hand frame.
        let palm = arm.fingers == nil ? cross(hand, handle) * s.sign
            : arm.palm.map { perpendicular(space.direction($0), to: hand, fallback: V3(0, -1, 0)) } ?? V3(0, -1, 0)
        pose.frames[.hand(s)] = Frame(origin: r.end, along: hand, front: palm)
        pose.handle[s] = handle
    }
}

extension PoseSpec {
    /// Turns the handle in each fist towards square with the forearm until the wrist is bent sideways by no more than
    /// `most` degrees. The hands stay where they are; handles and dumbbells follow the turned direction. Call it last
    /// in a movement's `adjust` (the forearm moves a little with the handle, so a few turns are taken).
    public mutating func squareWrists(_ sides: [Side] = Side.allCases, to most: Double = 0) {
        for _ in 0..<6 {
            let pose = PoseSolver.solve(self)
            for s in sides {
                let bend = pose.sideways(wrist: s)
                guard abs(bend) > most + 0.05, self[arm: s].fingers == nil, let h = pose.handle[s] else { continue }
                let fore = pose[bone: .forearm(s)].up, square = perpendicular(h, to: fore, fallback: h)
                let off = degrees(asin(clamp(dot(fore, h), -1, 1))), keep = (off < 0 ? -most : most)
                let t = clamp((off - keep) / off, 0, 1)
                let turned = normalize(mix(h, square, t))
                let frame: Frame = switch self[arm: s].space {
                case .world: Frame()
                case .chest: pose.chest
                case .hips: pose.hips
                }
                self[arm: s].handle = V3(dot(turned, frame.side), dot(turned, frame.up), dot(turned, frame.front))
            }
        }
    }
}
