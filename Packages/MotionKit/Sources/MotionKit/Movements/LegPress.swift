import Foundation

extension Movement {
    /// Cue: "Feet hip-width on the middle of the plate, lower until the knees are at a right angle, hips and back stay on the
    /// pads, press through the whole foot and never lock the knees." The horizontal machine with a weight stack.
    public static let legPress: Movement = {
        let slope = 80.0
        let start = PoseSpec(hips: V3(0, 0.50, 0), lean: -33, spine: 0, head: 14,
                             arms: ArmSpec(grip: V3(0.29, 0.03, 0.08), handle: V3(0, 0, 1), elbow: V3(0.6, 0, -1), in: .hips),
                             legs: LegSpec(at: V3(0.13, 0.74, 0.935), toeOut: 8, slope: slope))
        let end = start.with { for s in Side.allCases { $0[leg: s].point.z = 0.678 } }
        return Movement("leg-press", "Leg Press", tempo: .lowerFirst, view: Camera(yaw: 108, pitch: 9), turn: 55...148, track: .feet,
                        keys: [(0, start), (1, end)],
                        adjust: { p, _ in p.squareWrists(to: 8) },
                        targets: [.wrists(within: 12), .knee(at: [0], 10...25), .knee(at: [1], 85...100), .hip(at: [1], 85...120), .flatBack(-3...3),
                                  .lean(at: [0, 0.5, 1], -35 ... -20)],
                        equipment: { c in
            let hips = c.pose.hips, ball = (c.pose[.ball(.left)] + c.pose[.ball(.right)]) / 2
            let up = V3(0, sin(radians(slope)), cos(radians(slope))), toward = V3(0, cos(radians(slope)), -sin(radians(slope)))
            let board = Frame(origin: ball - toward * 0.018 - up * 0.04, side: V3(1, 0, 0), up: up, front: toward)
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.34, -0.147)), half: V3(0.17, 0.31, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.392, 0.02)), half: V3(0.19, 0.035, 0.14), holds: .seat)
            parts.append(.init(.stack, .box(board, half: V3(0.25, 0.20, 0.016), round: 0.01), holds: .feet))
            // The carriage: the plate hangs on two arms that slide on low rails.
            let back: V3 = board.point(V3(0, -0.06, -0.04))
            for s in [-1.0, 1] {
                let x = 0.27 * s, side: Side = s > 0 ? .left : .right, grip = c.pose[.grip(side)], h = c.pose.handle[side] ?? hips.front
                parts.append(.beam(V3(x, 0.20, 0.30), V3(x, 0.20, 1.34), half: 0.026))
                parts.append(.beam(V3(x, back.y, back.z), V3(x, 0.262, back.z + 0.10), half: 0.024))
                parts.append(.beam(V3(x, 0.246, back.z - 0.02), V3(x, 0.246, back.z + 0.20), half: 0.016))
                parts.append(.beam(V3(x, 0.03, 1.34), V3(x, 0.174, 1.34)))
                parts.append(.beam(V3(x, 0.03, 0.30), V3(x, 0.174, 0.30)))
                parts.append(.handle(grip - h * 0.06, grip + h * 0.06))
                parts.append(.beam(grip - h * 0.06, V3(grip.x, 0.03, grip.z - h.z * 0.06), half: 0.014))
            }
            parts.append(.beam(V3(-0.245, back.y, back.z - 0.008), V3(0.245, back.y, back.z - 0.008), half: 0.018))
            parts.append(.beam(V3(-0.32, 0.026, 0.30), V3(0.32, 0.026, 0.30)))
            parts.append(.beam(V3(-0.32, 0.026, 1.34), V3(0.32, 0.026, 1.34)))
            parts.append(.beam(V3(0, 0.026, -0.45), V3(0, 0.026, 1.34)))
            parts.append(.beam(V3(0, 0.05, 0.02), V3(0, 0.357, 0.02)))
            parts.append(.beam(V3(0, 0.05, -0.20), hips.point(V3(0, 0.42, -0.215))))
            parts += .weightStack(at: V3(0, 0, 1.45), lift: (1 - c.progress) * 0.27, height: 1.15)
            return parts
        })
    }()
}
