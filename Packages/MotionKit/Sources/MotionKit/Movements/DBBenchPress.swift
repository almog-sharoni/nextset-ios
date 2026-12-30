import Foundation

extension Movement {
    /// Lying on a flat bench, feet flat on the floor. Forearms stay upright, the elbows go down at about 60 degrees from the
    /// trunk until the upper arms are just below level, then the dumbbells go up above the shoulders.
    public static let dbBenchPress: Movement = {
        let top = 0.43
        let start = PoseSpec(hips: V3(0, top + 0.115, 0), lean: -90, spine: 0, head: -14,
                             arms: ArmSpec(grip: V3(0.2, 1.1, -0.45), handle: V3(-1, 0, 0), elbow: V3(1, 0, 0.4), reach: 4),
                             legs: LegSpec(at: V3(0.24, 0, 0.44), toeOut: 14))
        let end = start.with { for s in Side.allCases { $0[arm: s].reach = -12; $0[arm: s].handle = V3(-s.sign, 0, 0.25) } }
        return Movement("db-bench-press", "DB Bench Press", primary: [.chest], secondary: [.frontDelts, .triceps],
                        tempo: .lowerFirst, view: Camera(yaw: 160, pitch: 24), turn: 15...185, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            let a = radians(mix(6, 98, u))
                            p.aim(upperArm: V3(sin(a) * 0.84, cos(a), sin(a) * 0.5), forearm: V3(mix(-0.08, 0.02, u), 1, 0.0))
                        },
                        targets: [.forearmVertical(within: 8), .elbow(at: [0], 5...20), .elbow(at: [1], 85...110), .shoulder(at: [1], 45...75), .flatBack(-6...3)],
                        equipment: { c in
            .bench(from: -0.94, to: 0.10, top: top, holds: [.trunk, .head] + .seat) + .dumbbell(in: .left, of: c.pose) + .dumbbell(in: .right, of: c.pose)
        })
    }()
}
