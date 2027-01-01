import Foundation

extension Movement {
    /// Cue: sit on the end of a flat bench, chest up and slightly forward, raise the elbows to shoulder height without swinging.
    public static let seatedLateralRaises: Movement = {
        let start = PoseSpec(hips: V3(0, 0.565, 0), lean: 6, spine: 0, head: -2,
                             arms: ArmSpec(grip: V3(0.33, 0.5, 0.05), handle: V3(0, 0, 1), elbow: V3(0.3, 0, -1)),
                             legs: LegSpec(at: V3(0.15, 0, 0.56), toeOut: 10))
        return Movement("seated-lateral-raises", "Seated Lateral Raises", tempo: .liftFirst, view: Camera(yaw: 36, pitch: 30), turn: -30...60, trackSide: 1, still: 0.7, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            let a = radians(mix(14, 89, u)), plane = radians(20)
                            let up = V3(sin(a) * cos(plane), -cos(a), sin(a) * sin(plane) + mix(0.05, 0, u))
                            p.aim(upperArm: up, forearm: normalize(up) + V3(0, mix(0, -0.06, u), 0.38))
                            p.squareWrists(to: 6)
                        },
                        targets: [.wrists(within: 10), .shoulder(at: [0], 8...24), .shoulder(at: [1], 80...95), .elbow(at: Target.always, 10...30), .lean(at: Target.always, 2...12), .flatBack(-4...4),
                                  .init("hand not above the shoulder (m)", at: [1], -0.12...0.02) { $0[.grip(.left)].y - $0[.shoulder(.left)].y }],
                        equipment: { c in
            .bench(from: -0.80, to: 0.16, top: 0.45, halfWidth: 0.14, holds: .seat)
                + .dumbbell(in: .left, of: c.pose, radius: 0.056) + .dumbbell(in: .right, of: c.pose, radius: 0.056)
        })
    }()
}
