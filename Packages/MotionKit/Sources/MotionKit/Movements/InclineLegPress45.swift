import Foundation

extension Movement {
    /// Back and seat stay on the pads, feet flat on the plate, knees over the toes. The sled comes down on its 45 degree rails
    /// until the knees are at about a right angle and goes up until they are almost straight.
    public static let inclineLegPress45: Movement = {
        let hip = V3(0, 0.40, 0), rail = normalize(V3(0, 1, 1)), up = normalize(V3(0, 1, -1)), travel = 0.254
        /// The middle of the foot plate on the side of the feet.
        @Sendable func plate(_ u: Double) -> V3 { hip + rail * (0.935 - travel * u) + up * 0.17 }
        let start = PoseSpec(hips: hip, lean: -63, spine: 0, head: 14,
                             arms: ArmSpec(grip: V3(0.29, 0.02, 0.06), handle: V3(0, 0, 1), elbow: V3(0.6, 0, -1), in: .hips),
                             legs: LegSpec(at: V3(0.15, 0, 0), toeOut: 8, slope: 135))
        return Movement("45-incline-leg-press", "45° Incline Leg Press", primary: [.quads, .glutes], secondary: [.hamstrings],
                        tempo: .lowerFirst, view: Camera(yaw: 112, pitch: 12), turn: 55...165, track: .feet, keys: [(0, start)],
                        adjust: { p, u in for s in Side.allCases { let c: V3 = plate(u) + up * 0.04; p[leg: s].point = V3(0.15 * s.sign, c.y, c.z) } },
                        targets: [.knee(at: [0], 6...22), .knee(at: [1], 84...105), .hip(at: [1], 90...125), .flatBack(-3...3)],
                        equipment: { c in
            let hips = c.pose.hips, p: V3 = plate(c.progress), front = hips.front
            let board = Frame(origin: p + rail * 0.016, side: V3(1, 0, 0), up: up, front: -rail)
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.36, -0.147)), half: V3(0.17, 0.33, 0.035), holds: .back)
            parts += .pad(hips.moved(V3(0, -0.138, -0.005)), half: V3(0.18, 0.035, 0.125), holds: .back)
            parts.append(.init(.stack, .box(board, half: V3(0.27, 0.19, 0.016), round: 0.01), holds: .feet))
            // Rails and stand; the sled slides on the rails.
            let foot = V3(0, 0.05, -0.12), sled: V3 = foot + rail * dot(p - foot, rail)
            func at(_ x: Double, _ base: V3, _ along: Double) -> V3 { V3(x, base.y + rail.y * along, base.z + rail.z * along) }
            let end = at(0, foot, 1.62)
            for s in [-1.0, 1] {
                let x = 0.32 * s, grip = c.pose[.grip(s > 0 ? .left : .right)]
                parts.append(.beam(at(x, foot, 0), at(x, foot, 1.62)))
                parts.append(.beam(V3(x, 0.026, end.z), at(x, foot, 1.62)))
                parts.append(.beam(at(x, sled, 0.02), at(x, sled, 0.46), half: 0.03))
                parts.append(.beam(at(x * 0.8, p, 0.05), at(x, sled, 0.44)))
                func peg(_ k: Double) -> V3 { at(x * k, sled, 0.42) }
                parts.append(.init(.plate, .disc(peg(1.09), peg(1.135), radius: 0.03)))
                parts.append(.init(.plate, .disc(peg(1.14), peg(1.26), radius: 0.17)))
                parts.append(.init(.plate, .disc(peg(1.28), peg(1.40), radius: 0.17)))
                parts.append(.init(.plate, .disc(peg(1.405), peg(1.6), radius: 0.022)))
                parts.append(.handle(grip - front * 0.06, grip + front * 0.06))
                parts.append(.beam(grip - front * 0.06, V3(grip.x, 0.03, grip.z - front.z * 0.06), half: 0.014))
            }
            parts.append(.beam(at(-0.32, foot, 0), at(0.32, foot, 0)))
            parts.append(.beam(at(-0.32, end, 0), at(0.32, end, 0)))
            parts.append(.beam(V3(-0.36, 0.026, end.z), V3(0.36, 0.026, end.z)))
            parts.append(.beam(V3(0, 0.026, -0.62), V3(0, 0.026, end.z)))
            parts.append(.beam(V3(-0.3, 0.026, -0.62), V3(0.3, 0.026, -0.62)))
            parts.append(.beam(V3(0, 0.026, -0.52), hips.point(V3(0, 0.50, -0.20))))
            parts.append(.beam(V3(0, 0.026, 0.02), hips.point(V3(0, -0.16, -0.01))))
            return parts
        })
    }()
}
