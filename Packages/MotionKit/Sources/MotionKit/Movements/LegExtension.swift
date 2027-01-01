import Foundation

extension Movement {
    /// Cue: "Knees in line with the pivot, roller on the lower shins just above the feet, back and hips against the seat,
    /// straighten the knees almost fully and squeeze, lower under control to about a right angle."
    public static let legExtension: Movement = legExtension(id: "leg-extension", name: "Leg Extension", working: Side.allCases)

    static func legExtension(id: String, name: String, working: [Side]) -> Movement {
        let hips = V3(0, 0.66, 0), thigh = V3(0, 0, 1), bottom = 98.0, top = 8.0
        /// The resting leg of the one-leg version hangs a little further back, out of the roller's way.
        let rest = 101.0
        let start = PoseSpec(hips: hips, lean: -14, spine: 0, head: 8,
                             arms: ArmSpec(grip: V3(0.25, 0.005, 0.06), handle: V3(0, 0, 1), elbow: V3(0.6, 0, -1), in: .hips),
                             legs: LegSpec(at: V3(0.09, 0.2, 0.4)))
        return Movement(id, name, sides: working, tempo: .liftFirst, view: Camera(yaw: working.count == 1 ? 58 : 76, pitch: 9), turn: 30...138, track: .feet,
                        keys: [(0, start)],
                        adjust: { p, u in
            for s in Side.allCases { p[leg: s] = LegLever.leg(s, hips: hips, thigh: thigh, flexion: working.contains(s) ? mix(bottom, top, u) : rest) }
            p.squareWrists(to: 8)
        }, targets: [.wrists(within: 12), .knee(at: [0], 85...105), .knee(at: [1], 0...15), .flatBack(-3...3), .hip(at: [0, 0.5, 1], 70...100),
                     .init("knee level with the pivot (m)", at: Target.always, -0.002...0.002) { $0[.knee(.left)].y - 0.66 }]
                     + (working.count == 1 ? [.knee(.right, at: [0, 0.5, 1], 90...110)] : []),
                        equipment: { c in
            let h = c.pose.hips
            var parts: [Equipment] = .pad(h.moved(V3(0, 0.33, -0.147)), half: V3(0.17, 0.29, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.548, 0.115)), half: V3(0.21, 0.035, 0.20), holds: .seat)
            parts += LegLever.roller(c.pose, side: working[0], front: 1, holds: working.map { .shin($0) })
            for s in [-1.0, 1] {
                let side: Side = s > 0 ? .left : .right, grip = c.pose[.grip(side)], along = c.pose.handle[side] ?? h.front
                parts.append(.handle(grip - along * 0.06, grip + along * 0.06))
                parts.append(.beam(grip - along * 0.06, V3(grip.x, 0.50, grip.z - 0.05), half: 0.014))
                // The frame that carries the pivots.
                parts.append(.beam(V3(0.32 * s, 0.026, 0.435), V3(0.32 * s, 0.60, 0.435), half: 0.024))
                parts.append(.beam(V3(0.32 * s, 0.026, -0.36), V3(0.32 * s, 0.026, 0.56)))
            }
            parts.append(.beam(V3(-0.295, 0.49, -0.04), V3(0.295, 0.49, -0.04), half: 0.018))
            parts.append(.beam(V3(0, 0.05, -0.04), V3(0, 0.465, -0.04), half: 0.03))
            parts.append(.beam(V3(0, 0.026, -0.36), h.point(V3(0, 0.50, -0.215))))
            parts.append(.beam(V3(-0.30, 0.026, -0.36), V3(0.30, 0.026, -0.36)))
            parts += .weightStack(at: V3(0, 0, -0.55), lift: c.progress * 0.28)
            return parts
        })
    }
}
