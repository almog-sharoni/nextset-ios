import Foundation

extension Movement {
    /// Cue: hips stay on the seat, curl your ribs towards your hips; the arms only hold the handles.
    public static let totalAbdominal: Movement = {
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -8, spine: -2, head: 4,
                             arms: ArmSpec(grip: V3(0.27, 0.25, 0.24), handle: V3(-1, 0, 0), elbow: V3(0.5, -1, 0), in: .chest),
                             legs: LegSpec(at: V3(0.16, 0, 0.54), toeOut: 8))
        let end = start.with { $0.lean = 0; $0.spine = 44; $0.head = 16 }
        return Movement("total-abdominal", "Total Abdominal", tempo: .liftFirst, view: Camera(yaw: 50, pitch: 9), turn: 40...120, trackSide: -1, still: 0.6, keys: [(0, start), (1, end)],
                        targets: [.init("spine", at: [0], -6...4) { $0.spineFlexion }, .init("spine curled", at: [1], 35...55) { $0.spineFlexion },
                                  .lean(at: [0], -16 ... -6), .lean(at: [1], 35...55), .elbow(at: Target.always, 80...140),
                                  .init("hips stay on the seat (m)", at: Target.always, 0.555...0.565) { $0.hips.origin.y }],
                        equipment: { c in
            let pivot = V3(0.45, 0.66, -0.04)
            var parts: [Equipment] = .pad(Frame(origin: V3(0, 0.425, 0.06)), half: V3(0.16, 0.035, 0.19), holds: .seat)
            parts += .pad(Frame(origin: V3(0, 0.66, -0.168)).turned(pitch: -8), half: V3(0.14, 0.12, 0.035))
            parts += [.beam(V3(0, 0.026, -0.30), V3(0, 0.66, -0.23)), .beam(V3(0, 0.026, -0.56), V3(0, 0.026, 0.62)), .beam(V3(0, 0.05, 0.06), V3(0, 0.39, 0.06)),
                      .beam(V3(-0.48, 0.026, -0.04), V3(0.48, 0.026, -0.04)),
                      .init(.pad, .disc(V3(-0.39, 0.15, 0.62), V3(0.39, 0.15, 0.62), radius: 0.05)), .beam(V3(0, 0.026, 0.62), V3(0, 0.095, 0.62))]
            for s in Side.allCases {
                let g = c.pose[.grip(s)], h = c.pose.handle[s] ?? V3(-s.sign, 0, 0)
                let p = V3(pivot.x * s.sign, pivot.y, pivot.z), out = g - h * ((pivot.x - abs(g.x)) / max(abs(h.x), 0.5))
                parts += [.handle(g + h * 0.06, g - h * 0.075), .handle(g - h * 0.075, out), .init(.frame, .rod(p, out, radius: 0.017)),
                          .beam(V3(p.x + 0.035 * s.sign, 0.03, p.z), V3(p.x + 0.035 * s.sign, p.y, p.z), half: 0.016),
                          .init(.pulley, .disc(p + V3(0.052 * s.sign, 0, 0), p + V3(0.074 * s.sign, 0, 0), radius: 0.045))]
            }
            return parts + .weightStack(at: V3(0, 0, -0.56), lift: c.progress * 0.3)
        })
    }()
}
