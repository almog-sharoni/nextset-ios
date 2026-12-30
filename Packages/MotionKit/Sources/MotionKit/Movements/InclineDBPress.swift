import Foundation

extension Movement {
    /// Cue: bench at about 30 degrees, shoulder blades on the pad, forearms upright, lower until the elbows are a little
    /// below the shoulders at about 45 to 70 degrees from the trunk, press up over the upper chest.
    public static let inclineDBPress: Movement = {
        let top = 0.43
        let start = PoseSpec(hips: V3(0, top + 0.115, 0), lean: -58, spine: 0, head: -18,
                             arms: ArmSpec(grip: V3(0.2, 1.4, -0.3), handle: V3(-1, 0, 0), elbow: V3(1, 0, 0.4), reach: 2),
                             legs: LegSpec(at: V3(0.24, 0, 0.50), toeOut: 14))
        let end = start.with { for s in Side.allCases { $0[arm: s].reach = -12; $0[arm: s].handle = V3(-s.sign, 0, 0.2) } }
        let targets: [Target] = [
            .lean(at: [0, 1], -62 ... -50), .forearmVertical(within: 8), .elbow(at: [0], 5...20), .elbow(at: [1], 85...112),
            .shoulder(at: [1], 45...75), .flatBack(-6...3),
            .init("dumbbells over the shoulders (m in front of or behind them)", at: [0], -0.08...0.08) { p in p[.grip(.left)].z - p[.shoulder(.left)].z },
            .init("elbows below the shoulders at the bottom (m)", at: [1], 0.02...0.14) { p in p[.shoulder(.left)].y - p[.elbow(.left)].y },
        ]
        return Movement("incline-db-press", "Incline DB Press", tempo: .lowerFirst, view: Camera(yaw: 38, pitch: 14), turn: -20...130, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            let upper: V3 = mix(V3(0.12, 1, 0), V3(0.9, -0.27, 0.3), u)
                            p.aim(upperArm: upper, forearm: V3(mix(-0.05, 0.02, u), 1, 0))
                        },
                        targets: targets,
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.39, -0.145)), half: V3(0.14, 0.42, 0.035), holds: [.trunk, .head])
            parts += .pad(Frame(origin: V3(0, top - 0.035, 0.14)), half: V3(0.14, 0.035, 0.15), holds: .seat)
            let back: V3 = hips.point(V3(0, 0.55, -0.21))
            parts.append(.beam(V3(0, 0.028, -0.50), back))
            parts.append(.beam(V3(0, 0.028, -0.62), V3(0, 0.028, 0.24)))
            parts.append(.beam(V3(0, 0.05, 0.14), V3(0, top - 0.07, 0.14)))
            parts.append(.beam(V3(-0.19, 0.028, -0.56), V3(0.19, 0.028, -0.56)))
            parts.append(.beam(V3(-0.19, 0.028, 0.18), V3(0.19, 0.028, 0.18)))
            parts += .dumbbell(in: .left, of: c.pose)
            parts += .dumbbell(in: .right, of: c.pose)
            return parts
        })
    }()
}
