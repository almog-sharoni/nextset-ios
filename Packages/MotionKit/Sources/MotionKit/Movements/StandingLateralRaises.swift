import Foundation

extension Movement {
    /// Cue: lean in a little, soft elbows, lead with the elbows out and slightly forward, stop at shoulder height.
    public static let standingLateralRaises: Movement = {
        let start = PoseSpec(hips: V3(0, 0.928, -0.02), lean: 7, spine: 0, head: -2,
                             arms: ArmSpec(grip: V3(0.33, 0.85, 0.1), handle: V3(0, 0, 1), elbow: V3(0.3, 0, -1)),
                             legs: LegSpec(at: V3(0.11, 0, 0.1), toeOut: 10))
        return Movement("standing-lateral-raises", "Standing Lateral Raises", tempo: .liftFirst, view: Camera(yaw: 32, pitch: 30), turn: -30...60, trackSide: 1, still: 0.7, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            let a = radians(mix(13, 89, u)), plane = radians(20)
                            let up = V3(sin(a) * cos(plane), -cos(a), sin(a) * sin(plane) + mix(0.08, 0, u))
                            p.aim(upperArm: up, forearm: normalize(up) + V3(0, mix(0, -0.06, u), 0.36))
                            p.squareWrists(to: 6)
                        },
                        targets: [.wrists(within: 10), .shoulder(at: [0], 8...22), .shoulder(at: [1], 80...95), .elbow(at: Target.always, 10...30), .lean(at: Target.always, 3...12), .flatBack(-4...4),
                                  .init("hand not above the shoulder (m)", at: [1], -0.12...0.02) { $0[.grip(.left)].y - $0[.shoulder(.left)].y }],
                        equipment: { c in .dumbbell(in: .left, of: c.pose, radius: 0.056) + .dumbbell(in: .right, of: c.pose, radius: 0.056) })
    }()
}
