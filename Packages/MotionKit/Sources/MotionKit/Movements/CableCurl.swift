import Foundation

extension Movement {
    /// Cue: stand a step from the low pulley, elbows at your ribs, curl the bar to your shoulders and lower it slowly.
    public static let cableCurl: Movement = {
        let start = PoseSpec(hips: V3(0, 0.928, 0), lean: 0, spine: 0, head: 2,
                             arms: ArmSpec(grip: V3(0.26, 0.85, 0.15), handle: V3(1, 0, 0), elbow: V3(0.1, 0, -1)),
                             legs: LegSpec(at: V3(0.12, 0, 0.1), toeOut: 10))
        return Movement("cable-curl", "Cable Curl", tempo: .liftFirst, view: Camera(yaw: 48, pitch: 8), turn: 40...106, trackSide: 1, still: 0.5, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            let a = radians(mix(26, 138, u))
                            p.aim(upperArm: V3(0.1, -1, mix(0.09, 0.14, u)), forearm: V3(0.09, -cos(a), sin(a)))
                        },
                        targets: [.clearOfThighs(at: Target.always, seenFromTheSide: true, atLeast: 0.14), .elbow(at: [0], 12...30), .elbow(at: [1], 120...145), .shoulder(at: Target.always, 0...18), .lean(at: Target.always, -4...4), .flatBack(-4...4),
                                  .init("underhand grip (thumb out)", at: Target.always, 0.95...1) { $0.handle[.left]?.x ?? 0 }],
                        equipment: { c in
            let l = c.pose[.grip(.left)], r = c.pose[.grip(.right)], mid = (l + r) / 2, wheel = V3(0, 0.16, 0.62)
            let hook = mid + normalize(wheel - mid) * 0.07
            var parts: [Equipment] = [.init(.bar, .rod(r - V3(0.09, 0, 0), l + V3(0.09, 0, 0), radius: 0.014)),
                                      .handle(mid, hook, radius: 0.012), .cable(hook, wheel + V3(0, 0.052, 0))]
            parts.append(.pulley(at: wheel, radius: 0.05))
            parts += [.beam(V3(0.035, 0.03, 0.62), V3(0.035, 0.16, 0.62), half: 0.009), .beam(V3(-0.035, 0.03, 0.62), V3(-0.035, 0.16, 0.62), half: 0.009),
                      .beam(V3(0, 0.026, 0.46), V3(0, 0.026, 0.798)), .beam(V3(0, 0.026, 0.82), V3(0, 1.45, 0.82))]
            return parts + .weightStack(at: V3(0, 0, 0.96), lift: 0.35 * c.progress, height: 1.45)
        })
    }()
}
