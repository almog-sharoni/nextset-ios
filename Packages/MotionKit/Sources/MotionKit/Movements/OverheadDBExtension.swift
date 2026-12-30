import Foundation

extension Movement {
    /// Cue: elbows point up beside the head and stay there, lower the dumbbell behind the head into a deep stretch, then straighten the arms overhead without arching the lower back. Both hands cup one dumbbell.
    public static let overheadDBExtension: Movement = {
        /// The fists, side by side under the upper head of the dumbbell, on a circle behind the head.
        @Sendable func grip(_ u: Double, _ s: Double) -> V3 {
            let a = radians(mix(12, 124, u))
            return V3(0.024 * s, 1.74 + 0.25 * cos(a), -0.27 * sin(a))
        }
        let start = PoseSpec(hips: V3(0, 0.925, 0), lean: 0, spine: 0, head: 8,
                             arms: ArmSpec(grip: grip(0, 1), handle: V3(0, 1, 0), elbow: V3(0.5, 0.2, 1)),
                             legs: LegSpec(at: V3(0.14, 0, 0.11), toeOut: 12))
        let targets: [Target] = [
            .elbow(at: [0], 5...35), .elbow(at: [1], 110...148), .shoulder(at: Target.always, 145...180),
            .lean(at: Target.always, -4...4), .flatBack(-4...3),
            .init("elbows stay close to the head (m from the middle)", at: Target.always, 0.12...0.25) { p in p.chest.local(p[.elbow(.left)]).x },
            .init("dumbbell behind the head at the bottom (m behind the chest)", at: [1], 0.15...0.35) { p in -p.chest.local(p[.grip(.left)]).z },
        ]
        return Movement("overhead-db-extension", "Overhead DB Extension", tempo: .lowerFirst, view: Camera(yaw: 57, pitch: 10), turn: 40...125, trackSide: -1, still: 0.65, small: .fromHips, keys: [(0, start)],
                        adjust: { p, u in p.leftArm.grip = grip(u, 1); p.rightArm.grip = grip(u, -1) },
                        targets: targets,
                        equipment: { c in
            let l: V3 = c.pose[.grip(.left)], r: V3 = c.pose[.grip(.right)], mid = (l + r) / 2, up = V3(0, 1, 0)
            func at(_ y: Double) -> V3 { mid + up * y }
            // The grip of the dumbbell, one short piece through each fist, and on both ends a head in two steps with a
            // visible piece of handle before it: two plain blocks would not read as a dumbbell.
            let grips = [l, r].map { g in Equipment(.handle, .rod(g - up * 0.092, g + up * 0.092, radius: 0.018)) }
            return grips + [-1.0, 1].flatMap { s in [
                    Equipment(.weight, .disc(at(0.094 * s), at(0.150 * s), radius: 0.078)),
                    Equipment(.weight, .disc(at(0.152 * s), at(0.180 * s), radius: 0.048))] }
        })
    }()
}
