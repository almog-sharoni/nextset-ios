import Foundation

extension Movement {
    /// Cue: "Back and hips flat on the pad, shoulders under the pads, feet shoulder-width on the platform, lower until the
    /// thighs are at least parallel to the floor, drive through the middle of the foot and do not lock the knees."
    public static let hackSquat: Movement = {
        let tilt = 35.0, slope = 20.0, rail = V3(0, cos(radians(tilt)), -sin(radians(tilt)))
        let top = V3(0, 0.897, 0)
        let start = PoseSpec(hips: top, lean: -tilt, spine: 0, head: 10,
                             arms: ArmSpec(grip: V3(0.33, 0.20, 0.20), handle: V3(0, 0, 1), elbow: V3(0.7, -1, -0.1), in: .chest),
                             legs: LegSpec(at: V3(0.15, 0.22, 0.695), toeOut: 14, slope: slope))
        let end = start.with { $0.hips = top - rail * 0.30; $0.head = 4 }
        return Movement("hack-squat", "Hack Squat", tempo: .lowerFirst, view: Camera(yaw: 55, pitch: 9), turn: 30...116, track: .body,
                        keys: [(0, start), (1, end)],
                        adjust: { p, _ in p.squareWrists(to: 8) },
                        targets: [.wrists(within: 12), .knee(at: [0], 8...22), .knee(at: [1], 90...120), .flatBack(-3...3),
                                  .init("thigh from level (degrees, + = hip still above the knee)", at: [1], -15...5) { p in
                                      degrees(asin((p[.hip(.left)].y - p[.knee(.left)].y) / Proportions.thigh))
                                  }],
                        equipment: { c in
            let hips = c.pose.hips, chest = c.pose.chest
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.31, -0.147)), half: V3(0.17, 0.34, 0.035), holds: .back)
            parts += .pad(hips.moved(V3(0, 0.77, -0.094)), half: V3(0.11, 0.08, 0.04), holds: [.head])
            for s in Side.allCases {
                let x = 0.115 * s.sign
                parts += .pad(chest.moved(V3(x, 0.318, -0.02)), half: V3(0.04, 0.035, 0.085), holds: [.yoke(s)])
                parts.append(.beam(chest.point(V3(x, 0.30, -0.105)), chest.point(V3(x, 0.20, -0.20)), half: 0.018))
                let grip = c.pose[.grip(s)], h = c.pose.handle[s] ?? hips.front
                parts.append(.handle(grip - h * 0.06, grip + h * 0.06))
                // The handle's arm runs straight back past the outside of the shoulder, then across to the sled.
                let back: V3 = chest.point(V3(0.33 * s.sign, 0.22, -0.19))
                parts.append(.beam(grip - h * 0.06, back, half: 0.012))
                parts.append(.beam(back, chest.point(V3(x, 0.30, -0.19)), half: 0.012))
            }
            // The platform under both feet, fixed.
            let f = V3(0, sin(radians(slope)), cos(radians(slope))), n = V3(0, cos(radians(slope)), -sin(radians(slope)))
            let ball = V3(0, 0.22, 0.695)
            let board = Frame(origin: ball - n * 0.018 - f * 0.03, side: V3(1, 0, 0), up: n, front: f)
            parts.append(.init(.stack, .box(board, half: V3(0.30, 0.016, 0.20), round: 0.01), holds: .feet))
            // Two rails behind the pad; the sled with its plates runs on them.
            let back = V3(0, hips.front.y, hips.front.z) * -1
            let base: V3 = top + back * 0.29
            func along(_ x: Double, _ t: Double) -> V3 { base + rail * t + V3(x, 0, 0) }
            let travel = dot(hips.origin - top, rail)
            let foot = (0.04 - base.y) / rail.y
            for s in [-1.0, 1] {
                let x = 0.22 * s
                parts.append(.beam(along(x, foot), along(x, 0.80)))
                parts.append(.beam(along(x, 0.80), V3(x, 0.03, along(x, 0.80).z - 0.05)))
                parts.append(.beam(V3(x, 0.03, board.origin.z + 0.10), along(x, foot)))
                parts.append(.beam(along(x, travel - 0.06) - back * 0.045, along(x, travel + 0.46) - back * 0.045, half: 0.022))
                func peg(_ k: Double) -> V3 { along(k * s, travel + 0.30) - back * 0.045 }
                parts.append(.init(.handle, .rod(peg(0.245), peg(0.30), radius: 0.02)))
                parts.append(.init(.plate, .disc(peg(0.302), peg(0.36), radius: 0.17)))
                parts.append(.init(.plate, .disc(peg(0.362), peg(0.42), radius: 0.025)))
            }
            let under: V3 = board.origin - n * 0.04
            parts.append(.beam(V3(-0.24, under.y, under.z), V3(0.24, under.y, under.z), half: 0.018))
            for x in [-0.22, 0.22] { parts.append(.beam(V3(x, 0.03, under.z), V3(x, under.y - 0.02, under.z))) }
            parts.append(.beam(V3(-0.3, 0.026, along(0, 0.80).z - 0.05), V3(0.3, 0.026, along(0, 0.80).z - 0.05)))
            return parts
        })
    }()
}
