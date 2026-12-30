import Foundation

extension Movement {
    /// Standing close to the cable, a slight lean from the hips. The upper arms stay still beside the ribs, only the forearms
    /// move; at the bottom the arms are straight and the ends of the rope go apart.
    public static let tricepsRopePushdown: Movement = {
        let start = PoseSpec(hips: V3(0, 0.915, -0.06), lean: 13, spine: -2, head: 2,
                             arms: ArmSpec(grip: V3(0.1, 1.2, 0.3), handle: V3(-0.25, 1, -0.2), elbow: V3(0.2, -1, -0.4), shrug: -3),
                             legs: LegSpec(at: V3(0.13, 0, 0.07), toeOut: 10))
        let end = start.with { for s in Side.allCases { $0[arm: s].handle = V3(-0.45 * s.sign, 0.35, 1) } }
        return Movement("triceps-rope-pushdown", "Triceps Rope Pushdown", tempo: .liftFirst, view: Camera(yaw: 130, pitch: 8), turn: 60...170, trackSide: 1, still: 0.85, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            let a = radians(mix(112, 4, u))
                            p.aim(upperArm: V3(0.16, -1, 0.02), forearm: V3(mix(-0.24, 0.12, u), -cos(a), sin(a)))
                        },
                        targets: [.elbow(at: [0], 95...120), .elbow(at: [1], 0...10), .shoulder(at: Target.always, 0...25), .flatBack(-5...2), .lean(at: Target.always, 5...16)],
                        equipment: { c in
            let l = c.pose[.grip(.left)], r = c.pose[.grip(.right)], mid = (l + r) / 2, wheel = V3(0, 1.98, 0.36)
            let hook = mid + V3(0, mix(0.16, 0.20, c.progress), mix(0.03, 0.10, c.progress))
            var parts: [Equipment] = [.cable(hook + V3(0, 0.05, 0), wheel - V3(0, 0, 0.0) + V3(0, -0.03, -0.045)), .handle(hook, hook + V3(0, 0.05, 0), radius: 0.014)]
            for (s, g) in [(Side.left, l), (.right, r)] {
                // The free ends hang well below the fists and fan out, with a knob each: that says rope, not bar.
                let h = c.pose.handle[s] ?? V3(0, 1, 0), low = g - h * 0.075
                let tail = low + V3(0.07 * s.sign, -0.075, 0) * c.progress
                parts += [.handle(hook, g + h * 0.05, radius: 0.012), .handle(g + h * 0.05, low, radius: 0.012), .handle(low, tail, radius: 0.012),
                          .handle(tail, tail - h * 0.015, radius: 0.034)]
            }
            parts += .hangingPulley(under: wheel + V3(0, 0.08, 0))
            parts += [.beam(V3(0, 2.08, 0.30), V3(0, 2.08, 0.72)), .beam(V3(0, 0.026, 0.60), V3(0, 2.08, 0.60)),
                      .beam(V3(0, 0.026, 0.40), V3(0, 0.026, 0.74))]
            return parts + .weightStack(at: V3(0, 0, 0.74), lift: 0.45 * c.progress, height: 2.06)
        })
    }()
}
