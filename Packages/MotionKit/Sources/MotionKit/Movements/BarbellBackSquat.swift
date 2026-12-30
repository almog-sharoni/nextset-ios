import Foundation

extension Movement {
    /// Bar on the traps, feet a little wider than the hips, knees over the toes, hip crease a little below the top of the
    /// knee, back straight. The bar stays above the middle of the foot, so the trunk leans as far as it has to.
    public static let barbellBackSquat: Movement = {
        let bar = V3(0, 0.226, -0.090), midFoot = 0.0
        let arms = ArmSpec(grip: V3(0.40, 0.226, -0.090), handle: V3(-1, 0, 0), elbow: V3(0.15, -1, -0.45), in: .chest)
        let legs = LegSpec(at: V3(0.20, 0, 0.06), toeOut: 22, kneeOut: 5)
        let top = PoseSpec(hips: V3(0, 0.936, -0.02), lean: 10, spine: -5, head: 0, arms: arms, legs: legs)
        let bottom = top.with { $0.hips.y = 0.385; $0.lean = 36; $0.spine = -3; $0.head = -18 }
        // On the way the hips lead: a little more lean than a straight blend, so the knees do not shoot forward.
        let middle = top.with { $0.hips.y = 0.64; $0.lean = 32; $0.spine = -4; $0.head = -14 }
        return Movement("barbell-back-squat", "Barbell Back Squat", primary: [.quads, .glutes], secondary: [.hamstrings, .lowerBack],
                        tempo: .lowerFirst, view: Camera(yaw: 56, pitch: 8), turn: 10...170,
                        keys: [(0, top), (0.55, middle), (1, bottom)],
                        adjust: { p, _ in p.balance(bar, overZ: midFoot) },
                        targets: [
                            .init("hip crease below the top of the knee (m)", at: [1], 0.02...0.06) { p in
                                (p[.knee(.left)].y + 0.05) - (p[.hip(.left)].y + 0.075)
                            },
                            .init("bar over the middle of the foot (m)", at: Target.always, -0.002...0.002) { $0.chest.point(bar).z },
                            .flatBack(-8...1), .knee(at: [0], 0...15), .lean(at: [1], 28...42),
                        ],
                        equipment: { .barbell(at: $0.pose.chest.point(bar), holds: .back) })
    }()
}
