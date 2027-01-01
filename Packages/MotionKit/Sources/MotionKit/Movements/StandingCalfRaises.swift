import Foundation

extension Movement {
    /// Cue: "Balls of the feet on the edge of the block, let the heels sink below it for a full stretch, rise as high as you
    /// can and pause, knees straight but not locked." The machine with shoulder pads and a weight stack.
    public static let standingCalfRaises: Movement = {
        let block = 0.13
        let legs = LegSpec(at: V3(0.10, block, 0.06), toeOut: 5, heelLift: -17)
        /// The hips above the ankles with the knees a few degrees short of straight.
        let over = V3(0, 0.8635, 0)
        let start = PoseSpec(hips: V3(0, ankle(of: legs, .left).y, ankle(of: legs, .left).z) + over, lean: 1, spine: 0, head: 0,
                             arms: ArmSpec(grip: V3(0.245, 0.24, 0.175), handle: V3(0, 0, 1), elbow: V3(0.5, -1, -0.15), in: .chest), legs: legs)
        let end = start.with { for s in Side.allCases { $0[leg: s].heelLift = 34 } }
        return Movement("standing-calf-raises", "Standing Calf Raises", tempo: .liftFirst, view: Camera(yaw: 148, pitch: 9), turn: 50...165, track: .none,
                        keys: [(0, start), (1, end)],
                        adjust: { p, _ in
            let a = ankle(of: p.leftLeg, .left)
            p.hips = V3(0, a.y, a.z) + over
            p.squareWrists(to: 8)
        }, targets: [.wrists(within: 12), .knee(at: [0, 0.5, 1], 3...12), .flatBack(-3...3),
                     .init("heel below the top of the block at the bottom (m)", at: [0], 0.02...0.08) { block - $0[.heel(.left)].y },
                     .init("heel above the top of the block at the top (m)", at: [1], 0.07...0.15) { $0[.heel(.left)].y - block }],
                        equipment: { c in
            let chest = c.pose.chest
            var parts: [Equipment] = []
            // The block under the balls of the feet; the heels hang free behind it.
            parts.append(.init(.stack, .box(Frame(origin: V3(0, block / 2, 0.135)), half: V3(0.27, block / 2, 0.095), round: 0.012), holds: .feet))
            let carry: V3 = chest.point(V3(0, 0.31, -0.02))
            for s in Side.allCases {
                let x = 0.14 * s.sign
                parts += .pad(chest.moved(V3(x, 0.313, -0.02)), half: V3(0.04, 0.035, 0.085), holds: [.yoke(s)])
                // The arm that carries the pad reaches forward over the shoulder to the sleeve on the post.
                parts.append(.beam(chest.point(V3(x * 1.55, 0.32, 0.02)), V3(x * 1.55, carry.y + 0.05, 0.45), half: 0.02))
                parts.append(.beam(chest.point(V3(x * 1.55, 0.32, 0.02)), chest.point(V3(x + 0.042 * s.sign, 0.295, 0.02)), half: 0.014))
                let grip = c.pose[.grip(s)], h = c.pose.handle[s] ?? chest.front
                parts.append(.handle(grip - h * 0.06, grip + h * 0.06))
                parts.append(.beam(grip + h * 0.075, V3(grip.x, carry.y + 0.01, grip.z + 0.09), half: 0.012))
            }
            parts.append(.beam(V3(-0.225, carry.y + 0.05, 0.474), V3(0.225, carry.y + 0.05, 0.474), half: 0.022))
            parts.append(.beam(V3(0, 0.03, 0.52), V3(0, 1.75, 0.52), half: 0.022))
            parts.append(.beam(V3(-0.34, 0.026, 0.52), V3(0.34, 0.026, 0.52)))
            parts.append(.beam(V3(0, 0.026, 0.232), V3(0, 0.026, 0.496)))
            parts += .weightStack(at: V3(0, 0, 0.66), lift: c.progress * 0.13 + 0.02, height: 1.75)
            return parts
        })
    }()
}
