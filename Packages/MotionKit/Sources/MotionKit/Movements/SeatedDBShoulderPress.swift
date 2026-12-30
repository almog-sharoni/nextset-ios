import Foundation

extension Movement {
    /// Cue: sit tall against the upright pad, dumbbells beside the ears with the forearms upright and the elbows a little
    /// in front of the body, press up until the arms are almost straight without arching.
    public static let seatedDBShoulderPress: Movement = {
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -9, spine: 0, head: 6,
                             arms: ArmSpec(grip: V3(0.45, 1.3, 0.1), handle: V3(-1, 0, 0), elbow: V3(1, -0.5, 0.4)),
                             legs: LegSpec(at: V3(0.23, 0, 0.50), toeOut: 14))
        let end = start.with { for s in Side.allCases { $0[arm: s].handle = V3(-s.sign, 0, 0) } }
        let targets: [Target] = [
            .forearmVertical(within: 10), .elbow(at: [0], 80...115), .elbow(at: [1], 5...24),
            .shoulder(at: [0], 55...92), .shoulder(at: [1], 150...178), .lean(at: Target.always, -15...0), .flatBack(-3...3),
            .init("dumbbells at ear height at the start (m above the shoulders)", at: [0], 0.15...0.30) { p in p[.grip(.left)].y - p[.shoulder(.left)].y },
            .init("elbows a little in front of the shoulders (m)", at: [0], 0.05...0.20) { p in p.chest.local(p[.elbow(.left)]).z - p.chest.local(p[.shoulder(.left)]).z },
        ]
        return Movement("seated-db-shoulder-press", "Seated DB Shoulder Press", tempo: .liftFirst, view: Camera(yaw: 24, pitch: 9), turn: -60...115, trackSide: 1, still: 0.25, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            let upper: V3 = mix(V3(0.82, -0.30, 0.48), V3(0.17, 1, 0.08), u)
                            p.aim(upperArm: upper, forearm: V3(mix(0.02, -0.04, u), 1, 0))
                        },
                        targets: targets,
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.33, -0.145)), half: V3(0.13, 0.30, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.425, 0.07)), half: V3(0.15, 0.035, 0.18), holds: .seat)
            let back: V3 = hips.point(V3(0, 0.45, -0.21))
            parts.append(.beam(V3(0, 0.028, -0.46), back))
            parts.append(.beam(V3(0, 0.028, -0.52), V3(0, 0.028, 0.28)))
            parts.append(.beam(V3(0, 0.05, 0.10), V3(0, 0.39, 0.10)))
            parts.append(.beam(V3(-0.22, 0.028, -0.52), V3(0.22, 0.028, -0.52)))
            parts.append(.beam(V3(-0.22, 0.028, 0.28), V3(0.22, 0.028, 0.28)))
            parts += .dumbbell(in: .left, of: c.pose)
            parts += .dumbbell(in: .right, of: c.pose)
            return parts
        })
    }()
}
