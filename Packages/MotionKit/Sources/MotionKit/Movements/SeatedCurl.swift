import Foundation

extension Movement {
    /// Cue: sit tall with your back on the pad, arms hanging; turn the palms up as you curl and keep the elbows down.
    public static let seatedCurl: Movement = {
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -10, spine: 0, head: 8,
                             arms: ArmSpec(grip: V3(0.34, 0.5, 0), handle: V3(0, 0, 1), elbow: V3(0.1, 0, -1)),
                             legs: LegSpec(at: V3(0.13, 0, 0.56), toeOut: 6))
        return Movement("seated-curl", "Seated Curl", tempo: .liftFirst, view: Camera(yaw: 72, pitch: 10), turn: 66...110, still: 0.75, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            // The palm turns slowly, so the dumbbell is still nearly neutral while it passes the thigh.
                            let a = radians(mix(10, 142, u)), turned = radians(90 * smoothstep(0, 0.8, u))
                            for s in Side.allCases { p[arm: s].handle = V3(s.sign * sin(turned), 0, cos(turned)) }
                            p.aim(upperArm: V3(0.34, -1, mix(0.02, 0.12, u)), forearm: V3(0.34, -cos(a), sin(a)))
                            p.squareWrists(to: 10)
                        },
                        targets: [.wrists(within: 14), .elbow(at: [0], 5...20), .elbow(at: [1], 120...145), .shoulder(at: Target.always, 0...25), .lean(at: Target.always, -14 ... -6), .flatBack(-4...4),
                                  .init("neutral grip at the bottom (z of the handle)", at: [0], 0.95...1) { $0.handle[.left]?.z ?? 0 },
                                  .init("palms up at the top (x of the handle)", at: [1], 0.95...1) { $0.handle[.left]?.x ?? 0 }],
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.36, -0.145)), half: V3(0.14, 0.31, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.425, 0.10)), half: V3(0.14, 0.035, 0.19), holds: .seat)
            let back = hips.point(V3(0, 0.55, -0.21))
            parts += [.beam(V3(0, 0.026, -0.36), back), .beam(V3(0, 0.026, -0.40), V3(0, 0.026, 0.30)), .beam(V3(0, 0.05, 0.10), V3(0, 0.39, 0.10)),
                      .beam(V3(-0.24, 0.026, 0.30), V3(0.24, 0.026, 0.30)), .beam(V3(-0.24, 0.026, -0.40), V3(0.24, 0.026, -0.40))]
            return parts + .dumbbell(in: .left, of: c.pose, radius: 0.056) + .dumbbell(in: .right, of: c.pose, radius: 0.056)
        })
    }()
}
