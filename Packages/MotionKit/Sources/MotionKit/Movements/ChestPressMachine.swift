import Foundation

extension Movement {
    /// Back and seat on the pads during the whole repetition, handles level with the middle of the chest, elbows below the
    /// shoulders, arms almost straight at the end. The levers stand outside the lifter.
    public static let chestPressMachine: Movement = {
        let path = Arc(pivot: V3(0.40, 0.16, 0.36), start: V3(0.36, 0.935, 0.17), degrees: 27.2, axis: V3(1, 0, 0.12))
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -10, spine: 0, head: 8,
                             arms: ArmSpec(grip: path.start, handle: V3(-1, 0, 0), elbow: V3(0.75, -0.7, -0.8), reach: -12),
                             legs: LegSpec(at: V3(0.17, 0, 0.58), toeOut: 10))
        let end = start.with {
            for s in Side.allCases { $0[arm: s].elbow = V3(0.8 * s.sign, -0.8, -0.2); $0[arm: s].reach = 5 }
        }
        return Movement("chest-press-machine", "Chest Press Machine", primary: [.chest], secondary: [.frontDelts, .triceps],
                        tempo: .liftFirst, view: Camera(yaw: 34, pitch: 9), turn: -10...105, trackSide: 1, keys: [(0, start), (1, end)],
                        adjust: { p, u in p.leftArm.grip = path.point(u); p.rightArm.grip = path.mirrored.point(u) },
                        targets: [.elbow(at: [0], 75...115), .elbow(at: [1], 6...20), .shoulder(at: [0], 35...75), .flatBack(-3...3)],
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.35, -0.145)), half: V3(0.15, 0.27, 0.035), holds: .back)
            parts += .pad(Frame(origin: V3(0, 0.425, 0.10)), half: V3(0.17, 0.035, 0.20), holds: .seat)
            let back = hips.point(V3(0, 0.58, -0.21))
            parts += [.beam(V3(0, 0.026, -0.32), back), .beam(V3(0, 0.026, -0.55), V3(0, 0.026, 0.36)), .beam(V3(0, 0.05, 0.10), V3(0, 0.39, 0.10)),
                      .beam(V3(-0.44, 0.026, 0.36), V3(0.44, 0.026, 0.36))]
            parts += .weightStack(at: V3(0, 0, -0.56), lift: c.progress * 0.28)
            for (arc, s) in [(path, 1.0), (path.mirrored, -1.0)] {
                let h = arc.point(c.progress), outer = h + V3(0.085 * s, 0, 0), foot = arc.pivot + V3(0.04 * s, 0, 0)
                parts += [.beam(V3(foot.x, 0.03, foot.z), foot, half: 0.017), .init(.frame, .rod(foot, outer, radius: 0.017)),
                          .handle(outer, h - V3(0.06 * s, 0, 0))]
            }
            return parts
        })
    }()
}
