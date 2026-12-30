import Foundation

extension Movement {
    /// Cue: "Knees in line with the pivot, thigh pad snug on top, back against the seat, curl the roller down and under
    /// the seat as far as it goes, hips stay down, let it back up slowly until the knees are almost straight."
    public static let seatedLegCurl: Movement = {
        let hips = V3(0, 0.66, 0), thigh = V3(0, 0, 1)
        let start = PoseSpec(hips: hips, lean: -18, spine: 0, head: 10,
                             arms: ArmSpec(grip: V3(0.25, 0.005, 0.06), handle: V3(0, 0, 1), elbow: V3(0.6, 0, -1), in: .hips),
                             legs: LegSpec(at: V3(0.09, 0.6, 1.0)))
        return Movement("seated-leg-curl", "Seated Leg Curl", tempo: .liftFirst, view: Camera(yaw: 76, pitch: 9), turn: 30...105, track: .feet,
                        keys: [(0, start)],
                        adjust: { p, u in for s in Side.allCases { p[leg: s] = LegLever.leg(s, hips: hips, thigh: thigh, flexion: mix(12, 108, u)) } },
                        targets: [.knee(at: [0], 0...20), .knee(at: [1], 90...125), .flatBack(-3...3), .hip(at: [0, 0.5, 1], 65...100),
                                  .init("knee level with the pivot (m)", at: Target.always, -0.002...0.002) { $0[.knee(.left)].y - 0.66 }],
                        equipment: { c in
            let h = c.pose.hips
            var parts: [Equipment] = .pad(h.moved(V3(0, 0.33, -0.147)), half: V3(0.17, 0.29, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.548, 0.06)), half: V3(0.17, 0.035, 0.15), holds: .seat)
            // The pad that holds the thighs down, on a bar from the pivot posts.
            parts += .pad(Frame(origin: V3(0, 0.765, 0.30)), half: V3(0.20, 0.035, 0.055), holds: [.thigh(.left), .thigh(.right)])
            parts += LegLever.roller(c.pose, side: .left, front: -1, discs: [-1], holds: [.shin(.left), .shin(.right)])
            for s in [-1.0, 1] {
                let grip = c.pose[.grip(s > 0 ? .left : .right)]
                parts.append(.handle(grip - h.front * 0.06, grip + h.front * 0.06))
                parts.append(.beam(grip - h.front * 0.06, V3(grip.x, 0.50, grip.z - 0.05), half: 0.014))
                parts.append(.beam(V3(0.37 * s, 0.026, -0.36), V3(0.37 * s, 0.026, 0.56)))
            }
            // The frame that carries pivot and thigh pad stands on the far side only, so nothing crosses the near thigh.
            parts.append(.beam(V3(-0.37, 0.026, 0.435), V3(-0.37, 0.765, 0.435)))
            parts.append(.beam(V3(-0.37, 0.765, 0.412), V3(-0.37, 0.765, 0.30), half: 0.018))
            parts.append(.init(.frame, .rod(V3(-0.205, 0.765, 0.30), V3(-0.346, 0.765, 0.30), radius: 0.016)))
            parts.append(.beam(V3(-0.295, 0.49, -0.04), V3(0.295, 0.49, -0.04), half: 0.018))
            parts.append(.beam(V3(0, 0.05, -0.04), V3(0, 0.465, -0.04), half: 0.03))
            parts.append(.beam(V3(0, 0.026, -0.36), h.point(V3(0, 0.50, -0.215))))
            parts.append(.beam(V3(-0.32, 0.026, -0.36), V3(0.32, 0.026, -0.36)))
            parts += .weightStack(at: V3(0, 0, -0.56), lift: c.progress * 0.28)
            return parts
        })
    }()
}
