import Foundation

extension Movement {
    /// Cue: thumbs up the whole way, as if holding a hammer; elbows stay at your sides, no swinging.
    public static let hammerCurl: Movement = {
        let start = PoseSpec(hips: V3(0, 0.93, 0), lean: 0, spine: 0, head: 2,
                             arms: ArmSpec(grip: V3(0.27, 0.83, 0.08), handle: V3(0, 0, 1), elbow: V3(0.1, 0, -1)),
                             legs: LegSpec(at: V3(0.11, 0, 0.1), toeOut: 10))
        return Movement("hammer-curl", "Hammer Curl", tempo: .liftFirst, view: Camera(yaw: 68, pitch: 8), turn: 40...106, still: 0.55, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            let a = radians(mix(10, 138, u)), y = mix(0.02, 0.14, u)
                            for s in Side.allCases { p[arm: s].handle = V3(0, sin(a), cos(a)) }
                            p.aim(upperArm: V3(0.12, -1, y), forearm: V3(0.08, -cos(a), sin(a)))
                        },
                        targets: [.elbow(at: [0], 5...18), .elbow(at: [1], 120...140), .shoulder(at: Target.always, 0...18), .lean(at: Target.always, -3...4), .flatBack(-4...4),
                                  .init("thumb leads (handle stays in the plane of the curl)", at: Target.always, 0...0.05) { abs($0.handle[.left]?.x ?? 1) }],
                        equipment: { c in .dumbbell(in: .left, of: c.pose, radius: 0.068) + .dumbbell(in: .right, of: c.pose, radius: 0.068) })
    }()
}
