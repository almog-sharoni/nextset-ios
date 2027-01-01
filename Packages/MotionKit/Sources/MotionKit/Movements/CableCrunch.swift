import Foundation

extension Movement {
    /// Cue: kneel facing the cable, rope beside your head; keep the hips still and curl the elbows down to your knees.
    public static let cableCrunch: Movement = {
        let start = PoseSpec(hips: V3(0, 0.528, -0.12), lean: 20, spine: -4, head: 0,
                             arms: ArmSpec(grip: V3(0.215, 0.43, 0.19), handle: V3(-0.3, 0.6, 0.75), elbow: V3(0.55, -0.3, 0.75), in: .chest),
                             legs: LegSpec(.kneeling, at: V3(0.12, 0.123, 0), toeOut: 0))
        // At the top the elbows are held high so they leave the belly free; at the bottom they come down towards the knees.
        let end = start.with { $0.lean = 44; $0.spine = 46; $0.head = 0 }
        return Movement("cable-crunch", "Cable Crunch", tempo: .liftFirst, view: Camera(yaw: 68, pitch: 9), turn: 55...130, trackSide: 1, still: 0.25, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            // The elbows stay high for the first half so they leave the belly free, then come down towards the knees.
                            let low = smoothstep(0.5, 1, u)
                            for s in Side.allCases {
                                p[arm: s].grip = V3(0.215 * s.sign, 0.43, 0.19) + V3(-0.01 * s.sign, -0.06, 0) * low
                                p[arm: s].elbow = V3(0.55 * s.sign, -0.3, 0.75) + V3(-0.2 * s.sign, -0.33, -0.05) * low
                            }
                            p.squareWrists(to: 10)
                        },
                        targets: [.wrists(within: 14), .init("spine", at: [0], -8...4) { $0.spineFlexion }, .init("spine curled", at: [1], 35...55) { $0.spineFlexion },
                                  .lean(at: [0], 10...30), .lean(at: [1], 70...95), .elbow(at: Target.always, 90...145),
                                  .init("hips stay up, not on the heels (m)", at: Target.always, 0.49...0.59) { $0.hips.origin.y },
                                  .init("elbow to knee at the bottom (m)", at: [1], 0...0.40) { length($0[.elbow(.left)] - $0[.knee(.left)]) }],
                        equipment: { c in
            let l = c.pose[.grip(.left)], r = c.pose[.grip(.right)], mid = (l + r) / 2, wheel = V3(0, 1.82, 0.72)
            let hook = mid + normalize(wheel - mid) * 0.40
            var parts: [Equipment] = [.cable(hook, wheel + V3(0, 0, -0.052))]
            for (s, g) in [(Side.left, l), (.right, r)] {
                let h = c.pose.handle[s] ?? V3(0, 1, 0), top = g + h * 0.05, low = g - h * 0.07
                parts += [.handle(hook, top, radius: 0.011), .handle(top, low, radius: 0.012), .handle(low, low - h * 0.012, radius: 0.022)]
            }
            parts += .hangingPulley(under: wheel + V3(0, 0.08, 0))
            parts += .pad(Frame(origin: V3(0, 0.034, 0.02)), half: V3(0.26, 0.034, 0.14), holds: [.shin(.left), .shin(.right)])
            parts += [.beam(V3(0, 1.92, 0.66), V3(0, 1.92, 1.02)), .beam(V3(0, 0.026, 0.92), V3(0, 1.92, 0.92)), .beam(V3(0, 0.026, 0.86), V3(0, 0.026, 1.04))]
            return parts + .weightStack(at: V3(0, 0, 1.08), lift: 0.4 * c.progress, height: 1.9)
        })
    }()
}
