import Foundation

extension Movement {
    /// Cue: "Only the balls of the feet on the lower edge of the plate, legs straight but not locked, let the toes come back
    /// for a full stretch, then push the plate away as far as the ankles go." The 45 degree sled.
    public static let calfRaisesOnLegPress: Movement = {
        let hip = V3(0, 0.40, 0), rail = normalize(V3(0, 1, 1)), up = normalize(V3(0, 1, -1))
        /// Height of the balls of the feet on the plate, and the leg with the knee a few degrees short of straight.
        let height = 0.21, leg = 0.8635
        let start = PoseSpec(hips: hip, lean: -63, spine: 0, head: 6,
                             arms: ArmSpec(grip: V3(0.29, 0.02, 0.06), handle: V3(0, 0, 1), elbow: V3(0.6, 0, -1), in: .hips),
                             legs: LegSpec(at: V3(0.10, 0, 0), toeOut: 3, heelLift: -30, slope: 135))
        let end = start.with { for s in Side.allCases { $0[leg: s].heelLift = 23 } }
        return Movement("calf-raises-on-the-leg-press", "Calf Raises on the leg press", tempo: .liftFirst,
                        view: Camera(yaw: 62, pitch: 7), turn: 55...165, track: .feet, keys: [(0, start), (1, end)],
                        adjust: { p, _ in
            // The ball stays at its height on the plate; the plate goes where the straight leg lets it.
            for s in Side.allCases {
                var zero = p[leg: s]
                zero.point = .zero
                let root = hip + V3(s.sign * Proportions.hipHalfWidth, 0, 0)
                let w: V3 = V3(p[leg: s].point.x - root.x, 0, 0) + up * height + ankle(of: zero, s)
                let along = dot(rail, w), t = -along + (along * along - dot(w, w) + leg * leg).squareRoot()
                let ball: V3 = root + rail * t + up * height
                p[leg: s].point = V3(p[leg: s].point.x, ball.y, ball.z)
            }
            p.squareWrists(to: 8)
        }, targets: [.wrists(within: 12), .knee(at: Target.always, 3...15), .flatBack(-3...3),
                     .init("toes towards the shin at the bottom (degrees)", at: [0], 10...30) { $0.flexion(ankle: .left) },
                     .init("toes pointed at the top (degrees)", at: [1], -50 ... -25) { $0.flexion(ankle: .left) }],
                        equipment: { c in
            let ball = (c.pose[.ball(.left)] + c.pose[.ball(.right)]) / 2
            // The plate's face runs through the balls; their lower edge is 4 cm under them, so the heels hang free.
            return inclineSled(c, hip: hip, plate: ball + up * 0.185, braces: [0.43, 0.63], pegs: 0.62)
        })
    }()
}
