import Foundation

extension Movement {
    /// Cue: back on the incline pad, handles start at upper-chest height, press up and slightly together until the arms are almost straight, elbows below the shoulders. Plate-loaded: the levers hang from a pivot behind the head.
    public static let inclineChestPressMachine: Movement = {
        let pivot = V3(0.45, 1.61, -0.48)
        let path = Arc(pivot: V3(0.34, pivot.y, pivot.z), start: V3(0.34, 1.02, 0.0), degrees: -30.2)
        @Sendable func grip(_ u: Double, _ s: Double) -> V3 {
            let p = path.point(u)
            return V3(s * (p.x - 0.11 * u), p.y, p.z)
        }
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -35, spine: 0, head: 20,
                             arms: ArmSpec(grip: grip(0, 1), handle: V3(-1, 0, 0), elbow: V3(0.8, -0.75, -0.3), reach: -12),
                             legs: LegSpec(at: V3(0.20, 0, 0.55), toeOut: 12))
        let end = start.with {
            for s in Side.allCases { $0[arm: s].grip = grip(1, s.sign); $0[arm: s].elbow = V3(0.9 * s.sign, -0.6, 0.2); $0[arm: s].reach = 4 }
        }
        let targets: [Target] = [
                            .lean(at: [0, 1], -45 ... -28), .elbow(at: [0], 75...120), .elbow(at: [1], 6...22),
                            .shoulder(at: [0], 25...70), .shoulder(at: [1], 85...125), .flatBack(-3...3),
                            .init("handles at upper-chest height (m up the trunk)", at: [0], 0.10...0.21) { p in p.chest.local(p[.grip(.left)]).y },
                            .init("press goes up (hands above the shoulders, m)", at: [1], 0.25...0.50) { p in p[.grip(.left)].y - p[.shoulder(.left)].y },
                        ]
        return Movement("incline-chest-press-machine", "Incline Chest Press Machine", tempo: .liftFirst, view: Camera(yaw: 50, pitch: 9), turn: -10...105, trackSide: -1, small: .withPlates, keys: [(0, start), (1, end)],
                        adjust: { p, u in p.leftArm.grip = grip(u, 1); p.rightArm.grip = grip(u, -1) },
                        targets: targets,
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.35, -0.145)), half: V3(0.15, 0.28, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.425, 0.08)), half: V3(0.17, 0.035, 0.19), holds: .seat)
            let back = hips.point(V3(0, 0.45, -0.21))
            parts += [.beam(V3(0, 0.026, -0.60), back), .beam(V3(0, 0.026, -0.72), V3(0, 0.026, 0.30)), .beam(V3(0, 0.05, 0.10), V3(0, 0.39, 0.10)),
                      .beam(V3(-0.50, 0.026, -0.66), V3(0.50, 0.026, -0.66))]
            for s: Double in [1, -1] {
                let h: V3 = grip(c.progress, s), top = V3(pivot.x * s, pivot.y, pivot.z), outer = V3(pivot.x * s, h.y, h.z)
                parts.append(.beam(V3(top.x, 0.03, -0.66), top, half: 0.02))
                parts.append(Equipment(.frame, .rod(top, outer, radius: 0.019)))
                parts.append(.handle(outer, V3(h.x - 0.06 * s, h.y, h.z)))
                let on: V3 = mix(top, outer, 0.45)
                func disc(_ a: Double, _ b: Double, _ r: Double) -> Equipment {
                    Equipment(.plate, .disc(V3(on.x + s * a, on.y, on.z), V3(on.x + s * b, on.y, on.z), radius: r))
                }
                parts.append(disc(0.021, 0.055, 0.14))
                parts.append(disc(0.057, 0.087, 0.11))
                parts.append(disc(0.089, 0.14, 0.022))
            }
            parts.append(.beam(V3(-pivot.x, pivot.y + 0.03, pivot.z), V3(pivot.x, pivot.y + 0.03, pivot.z)))
            return parts
        })
    }()
}
