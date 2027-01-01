import Foundation

extension Movement {
    /// Cue: elbows point up beside the head and stay there, lower the dumbbell behind the head into a deep stretch, then straighten the arms overhead without arching the lower back. Both palms carry one dumbbell from under its upper head.
    public static let overheadDBExtension: Movement = {
        /// Middle of the dumbbell, on a circle behind the head.
        @Sendable func middle(_ u: Double) -> V3 {
            let a = radians(mix(12, 124, u))
            // A little higher at the start, where the arms are straight.
            return V3(0, 1.705 + mix(0.266, 0.25, u * (2 - u)) * cos(a), -0.27 * sin(a))
        }
        /// The palms, side by side under the upper head. The handle runs between thumbs and fingers.
        @Sendable func grip(_ u: Double, _ s: Double) -> V3 { middle(u) + V3(0.067 * s, 0.080, 0) }
        /// The fingers wrap inwards: up and back with the arms straight, level and back at the bottom.
        @Sendable func fingers(_ u: Double, _ s: Double) -> V3 { mix(V3(-0.5 * s, 0.6, -0.6), V3(-0.5 * s, 0.1, -0.85), u) }
        let start = PoseSpec(hips: V3(0, 0.925, 0), lean: 0, spine: 0, head: 8,
                             arms: ArmSpec(grip: grip(0, 1), handle: V3(0, 1, 0), elbow: V3(0.5, 0.2, 1), fingers: fingers(0, 1), palm: V3(0, 1, 0)),
                             legs: LegSpec(at: V3(0.14, 0, 0.11), toeOut: 12))
        let targets: [Target] = [
            .elbow(at: [0], 5...20), .elbow(at: [1], 110...148), .shoulder(at: Target.always, 145...180),
            .lean(at: Target.always, -4...4), .flatBack(-4...3),
            .init("elbows stay close to the head (m from the middle)", at: Target.always, 0.12...0.25) { p in p.chest.local(p[.elbow(.left)]).x },
            .init("dumbbell behind the head at the bottom (m behind the chest)", at: [1], 0.15...0.35) { p in -p.chest.local(p[.grip(.left)]).z },
            .init("wrist bent back under the weight (degrees)", at: Target.always, 0...80) { max($0.bend(wrist: .left), $0.bend(wrist: .right)) },
        ]
        return Movement("overhead-db-extension", "Overhead DB Extension", tempo: .lowerFirst, view: Camera(yaw: 57, pitch: 10), turn: 40...125, trackSide: -1, still: 0.65, keys: [(0, start)],
                        adjust: { p, u in
                            for s in Side.allCases { p[arm: s].grip = grip(u, s.sign); p[arm: s].fingers = fingers(u, s.sign) }
                        },
                        targets: targets,
                        equipment: { c in
            let mid = (c.pose[.grip(.left)] + c.pose[.grip(.right)]) / 2 - V3(0, 0.080, 0), up = V3(0, 1, 0)
            func at(_ y: Double) -> V3 { mid + up * y }
            // One dumbbell hanging upright: its handle between the hands, on both ends a head in two steps with a
            // visible piece of handle before it: two plain blocks would not read as a dumbbell.
            var parts = [Equipment(.handle, .rod(at(-0.092), at(0.092), radius: 0.018))]
            for s in [-1.0, 1] {
                parts.append(Equipment(.weight, .disc(at(0.094 * s), at(0.150 * s), radius: 0.078), holds: s > 0 ? [.hand(.left), .hand(.right)] : []))
                parts.append(Equipment(.weight, .disc(at(0.152 * s), at(0.180 * s), radius: 0.048)))
            }
            return parts
        })
    }()
}
