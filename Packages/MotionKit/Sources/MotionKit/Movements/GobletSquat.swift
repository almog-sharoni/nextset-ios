import Foundation

extension Movement {
    /// Cue: "Hold the dumbbell upright against your chest with both palms under the top head, sit down between your heels so the
    /// elbows pass inside the knees, chest tall, heels down, knees out over the toes."
    public static let gobletSquat: Movement = {
        /// Middle of the dumbbell in the chest frame.
        let bell = V3(0, 0.19, 0.206)
        let arms = ArmSpec(grip: V3(0.066, 0.244, 0.197), handle: V3(-1, 0, 0), elbow: V3(0.12, -1, -0.1), in: .chest,
                           fingers: V3(-0.45, 0.35, 0.8), palm: V3(0, 1, 0))
        let legs = LegSpec(at: V3(0.225, 0, 0.09), toeOut: 28, kneeOut: 0)
        let top = PoseSpec(hips: V3(0, 0.939, -0.02), lean: 3, spine: -3, head: 0, arms: arms, legs: legs)
        let bottom = top.with { $0.hips.y = 0.37; $0.hips.z = -0.20; $0.lean = 24; $0.spine = 0; $0.head = -16 }
        let middle = top.with { $0.hips.y = 0.64; $0.hips.z = -0.17; $0.lean = 21; $0.head = -9 }
        return Movement("goblet-squat", "Goblet Squat", tempo: .lowerFirst, view: Camera(yaw: 38, pitch: 8), turn: -90...120, track: .body,
                        keys: [(0, top), (0.5, middle), (1, bottom)],
                        targets: [
                            .init("hip crease below the top of the knee (m)", at: [1], 0.0...0.09) { p in (p[.knee(.left)].y + 0.05) - (p[.hip(.left)].y + 0.075) },
                            .init("elbow inside the knee (m)", at: [1], 0.04...0.30) { p in p[.knee(.left)].x - p[.elbow(.left)].x },
                            .init("weight over the middle of the foot (m)", at: Target.always, -0.02...0.20) { $0.chest.point(bell).z - ($0[.heel(.left)].z + $0[.toe(.left)].z) / 2 },
                            .kneeOverFoot(at: [0.5, 1]),
                            .init("hands close to the chest (m in front of it)", at: Target.always, 0.15...0.21) { p in p.chest.local(p[.grip(.left)]).z }, .flatBack(-8...1), .knee(at: [0], 0...15), .lean(at: [1], 10...35),
                        ],
                        equipment: { c in
            let chest = c.pose.chest
            func p(_ y: Double) -> V3 { chest.point(bell + V3(0, y, 0)) }
            return [.init(.handle, .rod(p(-0.07), p(0.07), radius: 0.018)),
                    .init(.weight, .disc(p(0.072), p(0.15), radius: 0.078), holds: [.hand(.left), .hand(.right)]),
                    .init(.weight, .disc(p(-0.15), p(-0.072), radius: 0.078))]
        })
    }()
}
