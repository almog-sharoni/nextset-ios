import Foundation

extension Movement {
    /// Cue: elbows pinned beside the ribs, only the forearms move; push the straight bar down until the arms are straight and let it come back up to about chest height, without leaning on it.
    public static let tricepsPushdownBar: Movement = {
        let start = PoseSpec(hips: V3(0, 0.915, -0.06), lean: 14, spine: -2, head: 2,
                             arms: ArmSpec(grip: V3(0.16, 1.2, 0.3), handle: V3(-1, 0, 0), elbow: V3(0.1, -1, -0.4), shrug: -3),
                             legs: LegSpec(at: V3(0.14, 0, 0.07), toeOut: 10))
        let targets: [Target] = [
            .clearOfThighs(at: Target.always, seenFromTheSide: true, atLeast: 0.115),
            .elbow(at: [0], 95...120), .elbow(at: [1], 0...12), .shoulder(at: Target.always, 0...25), .flatBack(-5...2), .lean(at: Target.always, 5...16),
            .init("elbows stay by the ribs (m out from the shoulder)", at: Target.always, -0.04...0.08) { p in
                p.chest.local(p[.elbow(.left)]).x - p.chest.local(p[.shoulder(.left)]).x },
        ]
        return Movement("triceps-pushdown-bar", "Triceps Pushdown (bar)", tempo: .liftFirst, view: Camera(yaw: 138, pitch: 12), turn: 60...175, trackSide: 1, still: 0.75, keys: [(0, start)],
                        adjust: { p, u in
                            let a = radians(mix(110, 9, u))
                            p.aim(upperArm: V3(0.10, -1, 0.09), forearm: V3(-0.05, -cos(a), sin(a)))
                        },
                        targets: targets,
                        equipment: { c in
            let l: V3 = c.pose[.grip(.left)], r: V3 = c.pose[.grip(.right)], mid = (l + r) / 2, wheel = V3(0, 1.98, 0.36)
            var parts: [Equipment] = []
            let out = V3(0.21, 0, 0)
            parts.append(Equipment(.bar, .rod(l + out, r - out, radius: 0.015)))
            let eye: V3 = mid + V3(0, 0.07, 0.015)
            parts.append(.handle(mid + V3(0, 0.016, 0), eye, radius: 0.016))
            parts.append(.cable(eye, wheel + V3(0, -0.03, -0.045)))
            parts += .hangingPulley(under: wheel + V3(0, 0.08, 0))
            // A two-post station: the pulley hangs from an arm in the middle of the crossbar.
            parts.append(.beam(V3(0, 2.08, 0.30), V3(0, 2.08, 0.66)))
            parts.append(.beam(V3(-0.55, 2.08, 0.66), V3(0.55, 2.08, 0.66)))
            for x: Double in [-0.55, 0.55] {
                parts.append(.beam(V3(x, 0.026, 0.66), V3(x, 2.06, 0.66), half: 0.028))
                parts.append(.beam(V3(x, 0.026, 0.42), V3(x, 0.026, 0.95)))
            }
            parts += .weightStack(at: V3(0, 0, 0.80), lift: 0.45 * c.progress, height: 2.06)
            return parts
        })
    }()
}
