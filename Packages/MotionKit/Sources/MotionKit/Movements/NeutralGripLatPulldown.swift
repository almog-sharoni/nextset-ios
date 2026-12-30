import Foundation

extension Movement {
    /// Cue: close parallel grip, chest up with a slight lean back, drive the elbows down to the sides until the handle
    /// reaches the upper chest.
    public static let neutralGripLatPulldown: Movement = {
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -6, spine: 0, head: -10,
                             arms: ArmSpec(grip: V3(0.075, 1.685, 0.12), handle: V3(0, 0, -1), elbow: V3(0.55, 0, 1), shrug: 4),
                             legs: LegSpec(at: V3(0.17, 0, 0.47), toeOut: 10))
        let end = start.with {
            $0.lean = -15; $0.spine = -5; $0.head = -2
            for s in Side.allCases {
                $0[arm: s].grip = V3(0.075 * s.sign, 0.99, 0.11); $0[arm: s].shrug = -6; $0[arm: s].reach = -10
                $0[arm: s].handle = V3(0, 0.25, -1); $0[arm: s].elbow = V3(0.55 * s.sign, -0.7, -0.6)
            }
        }
        let targets: [Target] = [
            .elbow(at: [0], 5...28), .elbow(at: [1], 95...148), .lean(at: [1], -24 ... -10), .shoulder(at: [1], 0...45), .flatBack(-8...1),
            .init("hands close together (m)", at: Target.always, 0.11...0.19) { p in length(p[.grip(.left)] - p[.grip(.right)]) },
            .init("handle at the upper chest (m up the trunk)", at: [1], 0.08...0.22) { p in p.chest.local(p[.grip(.left)]).y },
            .init("handle close to the chest (m)", at: [1], 0.13...0.24) { p in p.chest.local((p[.grip(.left)] + p[.grip(.right)]) / 2).z },
        ]
        return Movement("neutral-grip-lat-pulldown", "Neutral Grip Lat Pulldown", tempo: .liftFirst, view: Camera(yaw: 118, pitch: 8), turn: 65...205, trackSide: 1, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            // Halfway the elbows are still in front of the body, not out to the sides.
                            let forward = sin(u * .pi) * 0.7
                            for s in Side.allCases { p[arm: s].elbow.z += forward }
                        },
                        targets: targets,
                        equipment: { c in
            let l: V3 = c.pose[.grip(.left)], r: V3 = c.pose[.grip(.right)], wheel = 0.13
            let hook: V3 = (l + r) / 2 + V3(0, 0.15, 0)
            var parts: [Equipment] = []
            // The close-grip handle: two parallel grips, their front ends joined up to one eye.
            for (s, g) in [(Side.left, l), (Side.right, r)] {
                let h: V3 = c.pose.handle[s] ?? V3(0, 0, -1)
                let back: V3 = g + h * 0.075, front: V3 = g - h * 0.085
                parts.append(.handle(back, front, radius: 0.015))
                parts.append(.handle(front, hook, radius: 0.012))
            }
            parts.append(.cable(hook, V3(0, 1.93, wheel + 0.05)))
            parts += .hangingPulley(under: V3(0, 2.01, wheel))
            parts += .pad(Frame(origin: V3(0, 0.425, 0.04)), half: V3(0.17, 0.035, 0.17), holds: .seat)
            parts.append(Equipment(.pad, .disc(V3(-0.24, 0.664, 0.27), V3(0.24, 0.664, 0.27), radius: 0.055), holds: [.thigh(.left), .thigh(.right)]))
            parts.append(.beam(V3(0, 0.664, 0.33), V3(0, 0.664, 0.60)))
            parts.append(.beam(V3(0, 0.026, 0.60), V3(0, 2.03, 0.60)))
            parts.append(.beam(V3(0, 2.03, 0.60), V3(0, 2.03, 0.06)))
            parts.append(.beam(V3(0, 0.026, -0.12), V3(0, 0.026, 0.62)))
            parts.append(.beam(V3(0, 0.05, 0.04), V3(0, 0.39, 0.04)))
            parts.append(.beam(V3(-0.26, 0.026, -0.12), V3(0.26, 0.026, -0.12)))
            parts.append(.beam(V3(-0.26, 0.026, 0.60), V3(0.26, 0.026, 0.60)))
            parts += .weightStack(at: V3(0, 0, 0.77), lift: 1.685 - l.y, height: 2.01)
            return parts
        })
    }()
}
