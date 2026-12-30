import Foundation

extension Movement {
    /// Cue: kneel facing the cable, rope beside your head; keep the hips still and curl the elbows down to your knees.
    public static let cableCrunch: Movement = {
        let start = PoseSpec(hips: V3(0, 0.49, -0.12), lean: 20, spine: -4, head: 0,
                             arms: ArmSpec(grip: V3(0.205, 0.37, 0.19), handle: V3(-0.3, 0.6, 0.75), elbow: V3(0.35, -0.6, 0.7), in: .chest),
                             legs: LegSpec(.kneeling, at: V3(0.12, 0.085, 0), toeOut: 0))
        let end = start.with { $0.lean = 43; $0.spine = 46; $0.head = 0 }
        return Movement("cable-crunch", "Cable Crunch", tempo: .liftFirst, view: Camera(yaw: 64, pitch: 9), turn: 40...130, trackSide: -1, still: 0.45, keys: [(0, start), (1, end)],
                        targets: [.init("spine", at: [0], -8...4) { $0.spineFlexion }, .init("spine curled", at: [1], 35...55) { $0.spineFlexion },
                                  .lean(at: [0], 10...30), .lean(at: [1], 70...95), .elbow(at: Target.always, 90...145),
                                  .init("hips stay up, not on the heels (m)", at: Target.always, 0.45...0.55) { $0.hips.origin.y },
                                  .init("elbow to knee at the bottom (m)", at: [1], 0...0.40) { length($0[.elbow(.left)] - $0[.knee(.left)]) }],
                        equipment: { c in
            let l = c.pose[.grip(.left)], r = c.pose[.grip(.right)], mid = (l + r) / 2, wheel = V3(0, 1.82, 0.72)
            let hook = mid + normalize(wheel - mid) * 0.40
            var parts: [Equipment] = [.cable(hook, wheel + V3(0, 0, -0.052))]
            for (s, g) in [(Side.left, l), (.right, r)] {
                let h = c.pose.handle[s] ?? V3(0, 1, 0), top = g + h * 0.05, low = g - h * 0.07
                parts += [.handle(hook, top, radius: 0.011), .handle(top, low, radius: 0.012), .handle(low, low - h * 0.012, radius: 0.022)]
            }
            parts += .hangingPulley(under: wheel + V3(0, 0.08, 0))
            parts += .pad(Frame(origin: V3(0, 0.015, 0.02)), half: V3(0.26, 0.015, 0.14), holds: [.shin(.left), .shin(.right)])
            parts += [.beam(V3(0, 1.92, 0.66), V3(0, 1.92, 0.96)), .beam(V3(0, 0.026, 0.86), V3(0, 1.92, 0.86)), .beam(V3(0, 0.026, 0.62), V3(0, 0.026, 0.98))]
            return parts + .weightStack(at: V3(0, 0, 1.02), lift: 0.4 * c.progress, height: 1.9)
        })
    }()
}
