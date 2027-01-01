import Foundation

extension Movement {
    /// Cue: stand tall, elbows stay at your sides, palms forward; only the forearms move, up to the shoulders.
    /// At the bottom the arms hang slightly outward, so the dumbbells pass beside the legs.
    public static let dbBicepsCurl: Movement = {
        let start = PoseSpec(hips: V3(0, 0.93, 0), lean: 0, spine: 0, head: 2,
                             arms: ArmSpec(grip: V3(0.29, 0.83, 0.1), handle: V3(1, 0, 0), elbow: V3(0.1, 0, -1)),
                             legs: LegSpec(at: V3(0.11, 0, 0.1), toeOut: 10))
        return Movement("db-biceps-curl", "DB Biceps Curl", tempo: .liftFirst, view: Camera(yaw: 36, pitch: 8), turn: 36...116, still: 0.6, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            let a = radians(mix(20, 142, u)), y = mix(0.11, 0.17, u)
                            for s in Side.allCases { p[arm: s].handle = V3(s.sign, 0.15, 0) }
                            p.aim(upperArm: V3(0.26, -1, y), forearm: V3(mix(0.27, 0.15, u), -cos(a), sin(a)))
                        },
                        targets: [.elbow(at: [0], 5...18), .elbow(at: [1], 125...145), .shoulder(at: Target.always, 0...18), .lean(at: Target.always, -3...4), .flatBack(-4...4),
                                  .init("palm forward (thumb out, x of the handle)", at: Target.always, 0.95...1) { $0.handle[.left]?.x ?? 0 }],
                        equipment: { c in .dumbbell(in: .left, of: c.pose, radius: 0.056) + .dumbbell(in: .right, of: c.pose, radius: 0.056) })
    }()
}
