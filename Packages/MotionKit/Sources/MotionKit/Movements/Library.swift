import Foundation

extension Movement {
    /// Every movement that is ready.
    public static let all: [Movement] = [barbellBackSquat, chestPressMachine, wideGripLatPulldown, oneArmDBRow]

    /// Bar on the traps, feet a little wider than the hips, knees over the toes, thighs just below parallel. The bar
    /// stays above the middle of the foot, so the trunk leans as far as it has to.
    public static let barbellBackSquat: Movement = {
        let bar = V3(0, 0.222, -0.088), midFoot = 0.0
        let arms = ArmSpec(grip: V3(0.40, 0.222, -0.088), handle: V3(-1, 0, 0), elbow: V3(0.15, -1, -0.45), in: .chest)
        let legs = LegSpec(at: V3(0.20, 0, 0.06), toeOut: 20, kneeOut: 4)
        let top = PoseSpec(hips: V3(0, 0.936, -0.02), lean: 11, spine: -6, head: 0, arms: arms, legs: legs)
        let bottom = top.with { $0.hips.y = 0.422; $0.lean = 37; $0.spine = 0; $0.head = -20 }
        // On the way the hips lead: a little more lean than a straight blend, so the knees do not shoot forward.
        let middle = top.with { $0.hips.y = 0.66; $0.lean = 31; $0.spine = -3; $0.head = -14 }
        return Movement("barbell-back-squat", "Barbell Back Squat", primary: [.quads, .glutes], secondary: [.hamstrings],
                        tempo: .lowerFirst, view: Camera(yaw: 48, pitch: 8), keys: [(0, top), (0.55, middle), (1, bottom)],
                        adjust: { p, _ in p.balance(bar, overZ: midFoot) },
                        equipment: { .barbell(at: $0.pose.chest.point(bar)) })
    }()

    /// Back on the pad, handles level with the middle of the chest, elbows below the shoulders, arms almost straight at the end.
    public static let chestPressMachine: Movement = {
        let path = Arc(pivot: V3(0.36, 0.16, 0.36), start: V3(0.31, 0.935, 0.15), degrees: 30.5, axis: V3(1, 0, 0.16))
        let start = PoseSpec(hips: V3(0, 0.55, 0), lean: -8, spine: 0, head: 8,
                             arms: ArmSpec(grip: path.start, handle: V3(-1, 0, 0), elbow: V3(0.75, -0.6, -0.8), reach: -12),
                             legs: LegSpec(at: V3(0.17, 0, 0.50), toeOut: 10))
        let end = start.with {
            $0.leftArm.elbow = V3(0.8, -0.7, -0.2); $0.rightArm.elbow = V3(-0.8, -0.7, -0.2)
            $0.leftArm.reach = 6; $0.rightArm.reach = 6
        }
        return Movement("chest-press-machine", "Chest Press Machine", primary: [.chest], secondary: [.shoulders, .triceps],
                        tempo: .liftFirst, view: Camera(yaw: 52, pitch: 10), keys: [(0, start), (1, end)],
                        adjust: { p, u in p.leftArm.grip = path.point(u); p.rightArm.grip = path.mirrored.point(u) },
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.36, -0.148)), half: V3(0.15, 0.30, 0.035))
            parts += .pad(Frame(origin: V3(0, 0.425, 0.10)), half: V3(0.17, 0.035, 0.20))
            let back = hips.point(V3(0, 0.62, -0.225)), foot = V3(0, 0.026, -0.30)
            parts += [.beam(foot, back), .beam(V3(0, 0.026, -0.36), V3(0, 0.026, 0.36)), .beam(V3(0, 0.05, 0.10), V3(0, 0.39, 0.10)),
                      .beam(V3(-0.40, 0.026, -0.30), V3(0.40, 0.026, -0.30)), .beam(V3(-0.40, 0.026, 0.36), V3(0.40, 0.026, 0.36))]
            for (arc, s) in [(path, 1.0), (path.mirrored, -1.0)] {
                let h = arc.point(c.progress), outer = h + V3(0.085 * s, 0, 0)
                parts += [.beam(V3(arc.pivot.x + 0.035 * s, 0.03, arc.pivot.z), V3(arc.pivot.x + 0.035 * s, arc.pivot.y, arc.pivot.z)),
                          .init(.frame, .rod(arc.pivot + V3(0.035 * s, 0, 0), outer, radius: 0.02)),
                          .init(.handle, .rod(outer, h - V3(0.06 * s, 0, 0), radius: 0.016))]
            }
            return parts
        })
    }()

    /// Wide overhand grip, thighs under the roller, slight lean back. The bar comes down to the top of the chest, elbows
    /// down and a little back.
    public static let wideGripLatPulldown: Movement = {
        let slope = V3(-1, 0.22, 0)
        let start = PoseSpec(hips: V3(0, 0.55, 0), lean: -6, spine: 0, head: -8,
                             arms: ArmSpec(grip: V3(0.42, 1.612, 0.16), handle: slope, elbow: V3(0.8, -0.5, -0.1), shrug: 4),
                             legs: LegSpec(at: V3(0.17, 0, 0.47), toeOut: 10))
        let end = start.with {
            $0.lean = -12; $0.spine = -4; $0.head = 2
            for s in Side.allCases {
                $0[arm: s].grip.y = 1.045; $0[arm: s].grip.z = 0.13; $0[arm: s].shrug = -5; $0[arm: s].reach = -10
                $0[arm: s].elbow = V3(0.35 * s.sign, -1, -0.10)
            }
        }
        return Movement("wide-grip-lat-pulldown", "Wide Grip Lat Pulldown", primary: [.back], secondary: [.biceps, .rearDelts],
                        tempo: .liftFirst, view: Camera(yaw: 145, pitch: 8), keys: [(0, start), (1, end)], equipment: { c in
            let l = c.pose[.grip(.left)], r = c.pose[.grip(.right)], dir = normalize(slope)
            let li = l + dir * 0.12, ri = r + V3(-dir.x, dir.y, 0) * 0.12, mid = (li + ri) / 2
            let wheel = V3(0, 2.0, 0.10), hook = V3(0, mid.y + 0.06, mid.z)
            var parts: [Equipment] = [.init(.bar, .rod(l - dir * 0.13, li, radius: 0.014)), .init(.bar, .rod(r - V3(-dir.x, dir.y, 0) * 0.13, ri, radius: 0.014)),
                                      .init(.bar, .rod(li, ri, radius: 0.014)), .init(.bar, .rod(mid, hook, radius: 0.012)),
                                      .cable(hook, wheel + V3(0, 0, 0.055)), .pulley(at: wheel)]
            parts += .pad(Frame(origin: V3(0, 0.425, 0.04)), half: V3(0.17, 0.035, 0.17))
            parts += [.init(.pad, .disc(V3(-0.24, 0.70, 0.27), V3(0.24, 0.70, 0.27), radius: 0.055)),
                      .beam(V3(0, 0.70, 0.27), V3(0, 0.70, 0.70)), .beam(V3(0, 0.026, 0.74), V3(0, 2.10, 0.74)),
                      .beam(V3(0, 2.10, 0.76), V3(0, 2.10, 0.06)), .beam(V3(0, 0.026, -0.12), V3(0, 0.026, 0.72)),
                      .beam(V3(0, 0.05, 0.04), V3(0, 0.39, 0.04)), .beam(V3(-0.30, 0.026, 0.74), V3(0.30, 0.026, 0.74)),
                      .beam(V3(-0.24, 0.026, -0.12), V3(0.24, 0.026, -0.12))]
            return parts
        })
    }()

    /// Left knee and hand on the bench, back flat and nearly level. The right elbow travels back close to the body, the
    /// dumbbell goes from under the shoulder to the hip.
    public static let oneArmDBRow: Movement = {
        let top = 0.43
        let start = PoseSpec(hips: V3(0, 0.885, 0), lean: 78, twist: 3, head: 2,
                             leftArm: ArmSpec(grip: V3(0.17, top + 0.018, 0.60), handle: V3(-1, 0, 0), elbow: V3(0.5, 0, -1), fingers: V3(0, 0, 1)),
                             rightArm: ArmSpec(grip: V3(-0.20, 0.318, 0.49), handle: V3(0, 0, 1), elbow: V3(-0.2, 0.2, -1), reach: 12),
                             leftLeg: LegSpec(.kneeling, at: V3(0.10, top + 0.055, 0), toeOut: 0),
                             rightLeg: LegSpec(at: V3(-0.24, 0, -0.05), toeOut: 12))
        let end = start.with {
            $0.twist = -4; $0.rightArm.grip = V3(-0.235, 0.765, 0.215); $0.rightArm.reach = -14
            $0.rightArm.elbow = V3(-0.12, 0.8, -0.8)
        }
        return Movement("one-arm-db-row", "One-Arm DB Row", primary: [.back], secondary: [.biceps, .rearDelts], sides: [.right],
                        tempo: .liftFirst, view: Camera(yaw: -125, pitch: 18), keys: [(0, start), (1, end)], equipment: {
            .bench(x: 0.13, from: -0.36, to: 0.84, top: top) + .dumbbell(in: .right, of: $0.pose)
        })
    }()
}
