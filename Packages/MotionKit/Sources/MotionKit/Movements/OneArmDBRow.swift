import Foundation

extension Movement {
    /// Left knee and hand on the bench, back flat and nearly level. The right elbow leads up and back close to the body, the
    /// forearm hangs from it, the dumbbell ends beside the hip.
    public static let oneArmDBRow: Movement = {
        let top = 0.43
        let start = PoseSpec(hips: V3(0, 0.885, 0), lean: 78, twist: 3, head: 2,
                             leftArm: ArmSpec(grip: V3(0.17, top + 0.016, 0.60), handle: V3(-1, 0, 0), elbow: V3(0.5, 0, -1), fingers: V3(0, 0, 1)),
                             rightArm: ArmSpec(grip: V3(-0.20, 0.318, 0.49), handle: V3(0, 0, 1), elbow: V3(-0.2, 0.2, -1), reach: 10),
                             leftLeg: LegSpec(.kneeling, at: V3(0.10, top + 0.053, 0), toeOut: 0),
                             rightLeg: LegSpec(at: V3(-0.25, 0, -0.10), toeOut: 12))
        let end = start.with { $0.twist = -4; $0.rightArm.reach = -12 }
        return Movement("one-arm-db-row", "One-Arm DB Row", primary: [.lats, .midBack], secondary: [.biceps, .rearDelts], sides: [.right],
                        tempo: .liftFirst, view: Camera(yaw: 242, pitch: 16), turn: 190...300, still: 0.5, keys: [(0, start), (1, end)],
                        adjust: { p, u in
                            let a = radians(mix(4, 96, u)), out = mix(-0.06, -0.30, u)
                            p.aim(.right, upperArm: V3(out, -cos(a), -sin(a)), forearm: V3(-0.07 * u, -1, mix(0.02, 0.03, u)))
                        },
                        targets: [.forearmVertical(.right, within: 10), .flatBack(-4...4), .lean(at: Target.always, 70...84),
                                  .elbow(.right, at: [0], 0...12), .elbow(.right, at: [1], 75...110)],
                        equipment: {
            .bench(x: 0.13, from: -0.36, to: 0.84, top: top, holds: [.shin(.left), .hand(.left)]) + .dumbbell(in: .right, of: $0.pose)
        })
    }()
}
