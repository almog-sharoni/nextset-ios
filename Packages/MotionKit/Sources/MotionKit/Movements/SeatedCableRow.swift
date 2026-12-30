import Foundation

extension Movement {
    /// Cue: tall chest, knees soft, feet on the plate; pull the handle to the lower ribs with the elbows close, past the
    /// trunk, and do not rock the trunk.
    public static let seatedCableRow: Movement = {
        let start = PoseSpec(hips: V3(0, 0.57, 0), lean: 8, spine: 2, head: 0,
                             arms: ArmSpec(grip: V3(0.07, 0.86, 0.695), handle: V3(0, 1, 0), elbow: V3(0.6, -1, 0), reach: 12),
                             legs: LegSpec(at: V3(0.14, 0.34, 0.84), toeOut: 6, slope: 70))
        let end = start.with {
            $0.lean = -3; $0.spine = -5
            for s in Side.allCases {
                $0[arm: s].grip = V3(0.07 * s.sign, 0.75, 0.17); $0[arm: s].reach = -14; $0[arm: s].elbow = V3(0.3 * s.sign, -0.2, -1)
            }
        }
        let targets: [Target] = [
            .elbow(at: [0], 5...28), .elbow(at: [1], 90...140), .lean(at: Target.always, -10...10), .flatBack(-8...4),
            .shoulder(at: [1], 0...40), .knee(at: Target.always, 20...55),
            .init("elbows past the trunk at the end (m behind the chest)", at: [1], 0.08...0.30) { p in -p.chest.local(p[.elbow(.left)]).z },
            .init("handle at the lower ribs (m up the trunk from the ribs)", at: [1], -0.13...0.06) { p in p.chest.local(p[.grip(.left)]).y },
        ]
        return Movement("seated-cable-row", "Seated Cable Row", tempo: .liftFirst, view: Camera(yaw: 124, pitch: 12), turn: 50...170, trackSide: 1, still: 0.3, keys: [(0, start), (1, end)],
                        targets: targets,
                        equipment: { c in
            let l: V3 = c.pose[.grip(.left)], r: V3 = c.pose[.grip(.right)]
            let hook: V3 = (l + r) / 2 + V3(0, 0, 0.15), wheel = V3(0, 0.64, 1.16)
            var parts: [Equipment] = []
            for (s, g) in [(Side.left, l), (Side.right, r)] {
                let h: V3 = c.pose.handle[s] ?? V3(0, 1, 0)
                let bottom: V3 = g - h * 0.075, top: V3 = g + h * 0.085
                parts.append(.handle(bottom, top, radius: 0.015))
                parts.append(.handle(top, hook, radius: 0.012))
                parts.append(.handle(bottom, hook, radius: 0.012))
            }
            parts.append(.cable(hook, wheel + V3(0, 0.05, 0)))
            parts.append(.pulley(at: wheel))
            parts.append(.beam(V3(0, 0.026, 1.16), V3(0, 0.58, 1.16)))
            // The foot plate, its face under the soles.
            let along = V3(0, sin(radians(70)), cos(radians(70))), face = V3(0, cos(radians(70)), -sin(radians(70)))
            let ball: V3 = V3(0, 0.34, 0.84)
            let board = Frame(origin: ball - face * 0.017 - along * 0.035, side: V3(1, 0, 0), up: along, front: face)
            parts.append(Equipment(.stack, .box(board, half: V3(0.26, 0.15, 0.016), round: 0.01), holds: .feet))
            for x: Double in [-0.20, 0.20] { parts.append(.beam(V3(x, 0.026, 0.93), V3(x, 0.29, 0.90))) }
            // The long low seat.
            parts += .pad(Frame(origin: V3(0, 0.43, -0.02)), half: V3(0.15, 0.035, 0.21), holds: .seat)
            parts.append(.beam(V3(0, 0.05, -0.10), V3(0, 0.395, -0.10)))
            parts.append(.beam(V3(0, 0.026, -0.24), V3(0, 0.026, 1.50)))
            parts.append(.beam(V3(-0.28, 0.026, -0.24), V3(0.28, 0.026, -0.24)))
            parts.append(.beam(V3(-0.28, 0.026, 0.93), V3(0.28, 0.026, 0.93)))
            parts.append(.cable(wheel + V3(0, -0.05, 0), V3(0, 0.06, 1.24)))
            parts += .weightStack(at: V3(0, 0, 1.42), lift: (0.695 - l.z) * 0.65, height: 1.15)
            return parts
        })
    }()
}
