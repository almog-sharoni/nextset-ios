import Foundation

extension Movement {
    /// Cue: chest stays on the incline pad, arms hang straight, drive the elbows back and up towards the hips until they pass the trunk; the forearms keep hanging and the shoulder blades come together.
    public static let chestSupportedDBRow: Movement = {
        let start = PoseSpec(hips: V3(0, 0.76, 0), lean: 52, spine: 0, head: -8,
                             arms: ArmSpec(grip: V3(0.24, 0.42, 0.4), handle: V3(0, 0, 1), elbow: V3(0.2, 0.2, -1), reach: 10),
                             legs: LegSpec(at: V3(0.20, 0, -0.42), toeOut: 10, heelLift: 30))
        let end = start.with { for s in Side.allCases { $0[arm: s].reach = -14 } }
        let targets: [Target] = [
            .clearOfThighs(at: Target.always, atLeast: 0.19),
            .lean(at: Target.always, 45...60), .forearmVertical(within: 10), .elbow(at: [0], 0...15), .elbow(at: [1], 80...115),
            .shoulder(at: [1], 20...60), .flatBack(-4...4),
            .init("elbows past the trunk at the end (m behind the chest)", at: [1], 0.08...0.30) { p in -p.chest.local(p[.elbow(.left)]).z },
        ]
        return Movement("chest-supported-db-row", "Chest-Supported DB Row", tempo: .liftFirst, view: Camera(yaw: 112, pitch: 18), turn: 60...200, still: 0.75, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            let upper: V3 = mix(V3(0.12, -1, 0.02), V3(0.36, 0.05, -0.95), u)
                            p.aim(upperArm: upper, forearm: V3(0, -1, mix(0.04, 0.02, u)))
                        },
                        targets: targets,
                        equipment: { c in
            let hips = c.pose.hips
            var parts: [Equipment] = .pad(hips.moved(V3(0, 0.30, 0.150)), half: V3(0.13, 0.22, 0.035), holds: .back)
            let low: V3 = hips.point(V3(0, 0.14, 0.20)), high: V3 = hips.point(V3(0, 0.46, 0.20))
            parts.append(.beam(low, V3(0, 0.028, low.z)))
            parts.append(.beam(high, V3(0, 0.028, high.z + 0.16)))
            parts.append(.beam(V3(0, 0.028, low.z - 0.10), V3(0, 0.028, high.z + 0.16)))
            parts.append(.beam(V3(-0.19, 0.028, low.z - 0.10), V3(0.19, 0.028, low.z - 0.10)))
            parts.append(.beam(V3(-0.19, 0.028, high.z + 0.16), V3(0.19, 0.028, high.z + 0.16)))
            parts += .dumbbell(in: .left, of: c.pose)
            parts += .dumbbell(in: .right, of: c.pose)
            return parts
        })
    }()
}
