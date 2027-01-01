import Foundation

extension Movement {
    /// Cue: "Sit tall with the pad on the thighs just above the knees and the balls of the feet on the block, drop the heels
    /// for a full stretch, press up as high as possible and pause." Plates on the lever.
    public static let seatedCalfRaises: Movement = {
        let block = 0.13, hips = V3(0, 0.64, 0)
        let legs = LegSpec(at: V3(0.11, block, 0.555), toeOut: 3, heelLift: -17)
        let start = PoseSpec(hips: hips, lean: 4, spine: 2, head: 4,
                             arms: ArmSpec(grip: V3(0.235, 0.72, 0.36), handle: V3(-1, 0, 0), elbow: V3(0.6, -0.4, -1)), legs: legs)
        let end = start.with { for s in Side.allCases { $0[leg: s].heelLift = 34 } }
        /// Where the pad rests: on top of the thighs, a little behind the knees.
        @Sendable func pad(_ p: Pose) -> Frame {
            let knee = (p[.knee(.left)] + p[.knee(.right)]) / 2, root = (p[.hip(.left)] + p[.hip(.right)]) / 2
            let along = normalize(knee - root), up = normalize(cross(along, V3(1, 0, 0)))
            let top = up.y > 0 ? up : -up
            return Frame(origin: knee - along * 0.085 + top * 0.104, side: V3(1, 0, 0), up: top, front: along)
        }
        return Movement("seated-calf-raises", "Seated Calf Raises", tempo: .liftFirst, view: Camera(yaw: 124, pitch: 10), turn: 35...145, track: .feet,
                        keys: [(0, start), (1, end)],
                        adjust: { p, _ in
            // The hands ride on the handles of the pad.
            let f = pad(PoseSolver.solve(p))
            for s in Side.allCases { p[arm: s].grip = f.point(V3(0.215 * s.sign, 0.125, -0.03)) }
            p.squareWrists(to: 8)
        }, targets: [.wrists(within: 12), .knee(at: [0, 0.5, 1], 75...105), .hip(at: [0, 0.5, 1], 75...115), .flatBack(-3...4), .lean(at: [0, 1], -5...10),
                     .init("heel below the top of the block at the bottom (m)", at: [0], 0.02...0.08) { block - $0[.heel(.left)].y },
                     .init("heel above the top of the block at the top (m)", at: [1], 0.07...0.15) { $0[.heel(.left)].y - block }],
                        equipment: { c in
            let f = pad(c.pose)
            var parts: [Equipment] = .pad(f, half: V3(0.19, 0.035, 0.06), holds: [.thigh(.left), .thigh(.right)])
            // The pad reaches past the knees, so its ends show outside the legs (own pieces: they sort on their own).
            for s in [-1.0, 1] { parts += .pad(f.moved(V3(0.23 * s, 0, 0)), half: V3(0.04, 0.035, 0.06)) }
            parts.append(.init(.stack, .box(Frame(origin: V3(0, block / 2, 0.63)), half: V3(0.24, block / 2, 0.095), round: 0.012), holds: .feet))
            parts += .pad(Frame(origin: V3(0, 0.516, -0.02)), half: V3(0.19, 0.035, 0.15), holds: .seat)
            for s in [-1.0, 1] {
                let side: Side = s > 0 ? .left : .right, grip = c.pose[.grip(side)], h = c.pose.handle[side] ?? V3(-s, 0, 0)
                parts.append(.handle(grip - h * 0.06, grip + h * 0.06))
                // The handle stands on a short post on top of the pad's outer end.
                parts.append(.init(.frame, .rod(f.point(V3(0.255 * s, 0.047, -0.03)), grip - h * 0.062, radius: 0.011)))
            }
            // The lever: from a low pivot in front up to the pad, with a horn for the plates.
            let pivot = V3(0, 0.30, 1.02), head: V3 = f.point(V3(0, 0.035, 0.085))
            parts.append(.beam(f.point(V3(0, 0.055, 0.0)), head, half: 0.02))
            parts.append(.beam(head, pivot, half: 0.026))
            let horn: V3 = mix(head, pivot, 0.34)
            for s in [-1.0, 1] {
                func peg(_ x: Double) -> V3 { horn + V3(x * s, 0, 0) }
                parts.append(.init(.handle, .rod(peg(0.045), peg(0.098), radius: 0.02)))
                parts.append(.init(.plate, .disc(peg(0.10), peg(0.145), radius: 0.14)))
                parts.append(.init(.plate, .disc(peg(0.147), peg(0.20), radius: 0.025)))
            }
            parts.append(.beam(V3(0, 0.03, pivot.z + 0.03), V3(0, pivot.y - 0.02, pivot.z + 0.03), half: 0.03))
            parts.append(.beam(V3(-0.28, 0.026, pivot.z + 0.03), V3(0.28, 0.026, pivot.z + 0.03)))
            parts.append(.beam(V3(0, 0.026, 0.752), V3(0, 0.026, pivot.z)))
            parts.append(.beam(V3(0, 0.026, -0.10), V3(0, 0.026, 0.508)))
            parts.append(.beam(V3(0, 0.05, -0.02), V3(0, 0.47, -0.02), half: 0.03))
            parts.append(.beam(V3(-0.26, 0.026, -0.10), V3(0.26, 0.026, -0.10)))
            return parts
        })
    }()
}
