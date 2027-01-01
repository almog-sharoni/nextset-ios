import Foundation

extension Movement {
    /// Bar on the traps, feet about shoulder width or a little wider with the toes turned out, knees in line with the toes,
    /// down to about parallel (hip crease just below the top of the knee), heels down, back straight. The bar stays above the
    /// middle of the foot, so the trunk leans as far as it has to. Hands about 80 cm apart, elbows down and a
    /// little out, so the hands do not tip sideways on the bar.
    public static let barbellBackSquat: Movement = {
        let bar = V3(0, 0.205, -0.11), midFoot = 0.0
        let arms = ArmSpec(grip: V3(0.40, 0.205, -0.11), handle: V3(-1, 0, 0), elbow: V3(0.9, -1, -0.35), in: .chest)
        let legs = LegSpec(at: V3(0.226, 0, 0.078), toeOut: 30, kneeOut: 0)
        let top = PoseSpec(hips: V3(0, 0.936, -0.02), lean: 10, spine: -5, head: 0, arms: arms, legs: legs)
        let bottom = top.with { $0.hips.y = 0.37; $0.lean = 33.5; $0.spine = 0.5; $0.head = -18 }
        // On the way the hips lead: a little more lean than a straight blend, so the knees do not shoot forward.
        let middle = top.with { $0.hips.y = 0.64; $0.lean = 35; $0.spine = -2; $0.head = -14 }
        return Movement("barbell-back-squat", "Barbell Back Squat", tempo: .lowerFirst, view: Camera(yaw: 52, pitch: 8), turn: 28...170,
                        keys: [(0, top), (0.55, middle), (1, bottom)],
                        adjust: { p, _ in p.balance(bar, overZ: midFoot) },
                        targets: [
                            .init("hip crease below the top of the knee (m)", at: [1], 0.015...0.06) { p in
                                (p[.knee(.left)].y + 0.05) - (p[.hip(.left)].y + 0.075)
                            },
                            .init("bar over the middle of the foot (m)", at: Target.always, -0.035...0.035) { $0.chest.point(bar).z - ($0[.heel(.left)].z + $0[.toe(.left)].z) / 2 },
                            .init("hand bent against the forearm", at: Target.always, 0...36) { $0.bend(wrist: .left) },
                            .kneeOverFoot(at: [0.5, 1]), .flatBack(-8...1), .knee(at: [0], 0...15), .lean(at: [1], 28...42),
                        ],
                        equipment: { .barbell(at: $0.pose.chest.point(bar), holds: .back) })
    }()
}
