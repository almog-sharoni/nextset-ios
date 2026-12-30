import Foundation

extension Movement {
    /// Cue: back on the pad without arching, handles start about ear height with the forearms upright and the elbows a
    /// little in front of the shoulders, press up until the arms are almost straight.
    public static let shoulderPressMachine: Movement = {
        let pivot = V3(0.56, 1.40, -0.55)
        let path = Arc(pivot: V3(0.40, pivot.y, pivot.z), start: V3(0.465, 1.25, 0.06), degrees: -42)
        @Sendable func grip(_ u: Double, _ s: Double) -> V3 {
            let p = path.point(u)
            return V3(s * (p.x - 0.20 * u * u), p.y, p.z)
        }
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -8, spine: 0, head: 6,
                             arms: ArmSpec(grip: grip(0, 1), handle: V3(-1, 0, 0), elbow: V3(1, -0.45, 0.3)),
                             legs: LegSpec(at: V3(0.20, 0, 0.52), toeOut: 12))
        let end = start.with { for s in Side.allCases { $0[arm: s].grip = grip(1, s.sign); $0[arm: s].elbow = V3(s.sign, -0.35, 0.3) } }
        let targets: [Target] = [
            .forearmVertical(at: [0, 0.5, 1], within: 15), .elbow(at: [0], 75...110), .elbow(at: [1], 5...24),
            .shoulder(at: [0], 55...92), .shoulder(at: [1], 150...178), .lean(at: Target.always, -15...0), .flatBack(-3...3),
            .init("handles at ear height at the start (m above the shoulders)", at: [0], 0.12...0.28) { p in p[.grip(.left)].y - p[.shoulder(.left)].y },
            .init("elbows a little in front of the shoulders (m)", at: [0], 0.02...0.20) { p in p.chest.local(p[.elbow(.left)]).z - p.chest.local(p[.shoulder(.left)]).z },
        ]
        return Movement("shoulder-press-machine", "Shoulder Press Machine", tempo: .liftFirst, view: Camera(yaw: 28, pitch: 9), turn: -30...110, trackSide: 1, still: 0.3, keys: [(0, start), (1, end)],
                        adjust: { p, u in p.leftArm.grip = grip(u, 1); p.rightArm.grip = grip(u, -1) },
                        targets: targets,
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.33, -0.145)), half: V3(0.15, 0.27, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.425, 0.08)), half: V3(0.17, 0.035, 0.19), holds: .seat)
            let back: V3 = hips.point(V3(0, 0.36, -0.21))
            parts.append(.beam(V3(0, 0.026, -0.36), back))
            parts.append(.beam(V3(0, 0.026, -0.62), V3(0, 0.026, 0.30)))
            parts.append(.beam(V3(0, 0.05, 0.10), V3(0, 0.39, 0.10)))
            parts.append(.beam(V3(-pivot.x, 0.026, pivot.z), V3(pivot.x, 0.026, pivot.z)))
            for s: Double in [1, -1] {
                let h: V3 = grip(c.progress, s), top = V3(pivot.x * s, pivot.y, pivot.z), outer = V3(pivot.x * s, h.y, h.z)
                parts.append(.beam(V3(top.x, 0.03, top.z), top, half: 0.022))
                parts.append(Equipment(.frame, .rod(top, outer, radius: 0.019)))
                parts.append(.handle(outer, V3(h.x - 0.065 * s, h.y, h.z)))
                parts.append(.pulley(at: V3(top.x + 0.04 * s, top.y, top.z), radius: 0.045))
            }
            parts += .weightStack(at: V3(0, 0, -0.74), lift: c.progress * 0.34, height: 1.25)
            return parts
        })
    }()
}
