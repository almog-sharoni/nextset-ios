import Foundation

extension Movement {
    /// Knees on the pad of the machine, wide overhand grip. From long arms the chest goes up towards the handles, elbows down
    /// beside the ribs, until the chin is above the hands.
    public static let assistedPullUp: Movement = {
        let grip = V3(0.38, 2.02, 0.06), slope = V3(-1, 0.25, 0.1), low = 0.885, high = 1.43
        let start = PoseSpec(hips: V3(0, low, 0.0), lean: 2, spine: -4, head: -4,
                             arms: ArmSpec(grip: grip, handle: slope, elbow: V3(0.8, -0.5, -0.2), shrug: 5),
                             legs: LegSpec(.kneeling, at: V3(0.11, low - 0.432, 0), toeOut: 0))
        let end = start.with {
            $0.hips.y = high; $0.lean = 0; $0.spine = -9; $0.head = -6
            for s in Side.allCases {
                $0[leg: s].point.y = high - 0.432; $0[arm: s].shrug = -6; $0[arm: s].reach = -12; $0[arm: s].elbow = V3(0.3 * s.sign, -1, -0.3)
            }
        }
        return Movement("assisted-pull-up", "Assisted Pull-up", primary: [.lats], secondary: [.midBack, .biceps, .rearDelts],
                        tempo: .liftFirst, view: Camera(yaw: 150, pitch: 6), turn: 90...210, track: .body, trackSide: 1, keys: [(0, start), (1, end)],
                        targets: [
                            .elbow(at: [0], 4...25), .elbow(at: [1], 95...140), .flatBack(-12...0),
                            .init("chin above the hands (m)", at: [1], 0.0...0.12) { p in p[.skull].y - p[.grip(.left)].y },
                        ],
                        equipment: { c in
            let top = c.pose[.knee(.left)].y - 0.053, pad = V3(0, top - 0.03, -0.16)
            var parts: [Equipment] = .pad(Frame(origin: pad), half: V3(0.21, 0.03, 0.24), holds: [.shin(.left), .shin(.right)])
            parts += [.beam(pad + V3(0, -0.05, 0.0), V3(0, top - 0.08, 0.60)), .beam(V3(0, 0.026, -0.30), V3(0, 0.026, 0.72)),
                      .beam(V3(-0.42, 0.026, -0.30), V3(0.42, 0.026, -0.30))]
            for s in Side.allCases {
                let g = c.pose[.grip(s)], h = c.pose.handle[s] ?? slope, x = V3(0.42 * s.sign, 0, 0)
                let out = g - h * 0.12
                parts += [.handle(out, g + h * 0.07), .beam(V3(out.x, out.y, out.z), V3(out.x, out.y, 0.60)), .beam(x + V3(0, 0.026, 0.60), x + V3(0, 2.02, 0.60))]
            }
            parts.append(.beam(V3(0, 0.026, 0.60), V3(0, 2.0, 0.60)))
            parts += [.beam(V3(-0.54, 2.0, 0.60), V3(0.54, 2.0, 0.60)), .beam(V3(-0.46, 0.026, 0.60), V3(0.46, 0.026, 0.60))]
            return parts + .weightStack(at: V3(0, 0, 0.74), lift: 0.55 * (1 - c.progress), height: 1.98)
        })
    }()
}
