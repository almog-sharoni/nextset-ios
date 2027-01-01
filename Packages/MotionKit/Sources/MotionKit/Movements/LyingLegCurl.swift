import Foundation

extension Movement {
    /// Cue: "Knees just off the end of the bench in line with the pivot, hips pressed into the pad, curl the roller towards
    /// the glutes, lower under control until the legs are almost straight."
    public static let lyingLegCurl: Movement = {
        let hips = V3(0, 0.66, 0), thigh = V3(0, 0, -1)
        let start = PoseSpec(hips: hips, lean: 90, spine: 0, head: -34,
                             arms: ArmSpec(grip: V3(0.25, 0.47, 0.60), handle: V3(0, 0, 1), elbow: V3(1, 0, -0.35)),
                             legs: LegSpec(at: V3(0.09, 0.6, -1.0)))
        return Movement("lying-leg-curl", "Lying Leg Curl", tempo: .liftFirst, view: Camera(yaw: 74, pitch: 16), turn: 35...138, track: .feet,
                        keys: [(0, start)],
                        adjust: { p, u in
                            for s in Side.allCases { p[leg: s] = LegLever.leg(s, hips: hips, thigh: thigh, flexion: mix(8, 120, u)) }
                            p.squareWrists(to: 8) },
                        targets: [.wrists(within: 12), .knee(at: [0], 0...15), .knee(at: [1], 100...130), .flatBack(-3...3), .lean(at: [0, 0.5, 1], 85...95),
                                  .hip(at: [0, 0.5, 1], -5...5),
                                  .init("knee level with the pivot (m)", at: Target.always, -0.002...0.002) { $0[.knee(.left)].y - 0.66 }],
                        equipment: { c in
            var parts: [Equipment] = .pad(Frame(origin: V3(0, 0.505, 0.095)), half: V3(0.19, 0.04, 0.43), holds: .back)
            parts += LegLever.roller(c.pose, side: .left, front: -1, arms: [-1], discs: [-1], holds: [.shin(.left), .shin(.right)])
            for s in [-1.0, 1] {
                let side: Side = s > 0 ? .left : .right, grip = c.pose[.grip(side)], h = c.pose.handle[side] ?? V3(0, 0, 1)
                parts.append(.handle(grip - h * 0.06, grip + h * 0.06))
                parts.append(.beam(grip + h * 0.078, V3(0.06 * s, 0.34, 0.678), half: 0.012))
            }
            // Bench frame, and under the knees the support of the pivots.
            for z in [-0.22, 0.42] {
                parts.append(.beam(V3(0, 0.05, z), V3(0, 0.46, z), half: 0.03))
                parts.append(.beam(V3(-0.28, 0.026, z), V3(0.28, 0.026, z)))
            }
            parts.append(.beam(V3(0, 0.34, -0.19), V3(0, 0.34, 0.39), half: 0.022))
            parts.append(.beam(V3(-0.285, 0.34, -0.435), V3(0.285, 0.34, -0.435), half: 0.018))
            parts.append(.beam(V3(-0.285, 0.364, -0.435), V3(-0.285, 0.60, -0.435), half: 0.018))
            parts.append(.beam(V3(0, 0.34, -0.41), V3(0, 0.34, -0.252), half: 0.022))
            parts += .weightStack(at: V3(0, 0, 0.90), lift: c.progress * 0.28, height: 0.95)
            parts.append(.beam(V3(0, 0.026, 0.45), V3(0, 0.026, 0.815)))
            return parts
        })
    }()
}
