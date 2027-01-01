import Foundation

extension Movement {
    /// Cue: one arm at a time, hold the post, the cable passes in front; lead with the elbow out to shoulder height.
    public static let cableLateralRaises: Movement = {
        let post = V3(0.50, 1.17, 0.02)
        let start = PoseSpec(hips: V3(0, 0.928, -0.02), lean: 5, spine: 0, head: -2,
                             leftArm: ArmSpec(grip: post, handle: V3(0, 1, 0), elbow: V3(0, -0.3, -1)),
                             rightArm: ArmSpec(grip: V3(-0.2, 0.84, 0.2), handle: V3(0, 0, 1), elbow: V3(-0.3, 0, -1)),
                             leftLeg: LegSpec(at: V3(0.11, 0, 0.1), toeOut: 10), rightLeg: LegSpec(at: V3(-0.11, 0, 0.1), toeOut: 10))
        return Movement("cable-lateral-raises", "Cable Lateral Raises", sides: [.right], tempo: .liftFirst, view: Camera(yaw: -28, pitch: 30), turn: -40...30, still: 0.7, keys: [(0, start), (1, start)],
                        adjust: { p, u in
                            let a = radians(mix(4, 89, u)), plane = radians(20)
                            let up = V3(-sin(a) * cos(plane), -cos(a), sin(a) * sin(plane) + mix(0.22, 0, u))
                            p.aim(.right, upperArm: up, forearm: normalize(up) + V3(mix(0.14, 0, u), mix(0, -0.06, u), 0.36))
                            p.squareWrists([.right], to: 8)
                        },
                        targets: [.wrists(within: 20), .shoulder(.right, at: [0], 5...24), .shoulder(.right, at: [1], 80...95), .elbow(.right, at: Target.always, 10...32), .lean(at: Target.always, 0...10), .flatBack(-4...4),
                                  .init("hand not above the shoulder (m)", at: [1], -0.12...0.02) { $0[.grip(.right)].y - $0[.shoulder(.right)].y }],
                        equipment: { c in
            let g = c.pose[.grip(.right)], h = c.pose.handle[.right] ?? V3(0, 0, 1), wheel = V3(0.50, 0.16, 0.26)
            let way = normalize(wheel - g), hook = g + way * 0.13
            var parts: [Equipment] = [.handle(g - h * 0.065, g + h * 0.065, radius: 0.015), .handle(g + h * 0.065, hook, radius: 0.008),
                                      .handle(g - h * 0.065, hook, radius: 0.008), .cable(hook, wheel + V3(-0.035, 0.04, 0)),
                                      .pulley(at: wheel, axis: V3(0, 0, 1), radius: 0.05)]
            parts += [.handle(post - V3(0, 0.14, 0), post + V3(0, 0.14, 0), radius: 0.018),
                      .beam(post + V3(0.012, -0.16, 0), V3(0.66, post.y - 0.16, 0.02), half: 0.015), .beam(post + V3(0.012, 0.16, 0), V3(0.66, post.y + 0.16, 0.02), half: 0.015),
                      .beam(V3(0.69, 0.026, 0.02), V3(0.69, 1.45, 0.02)), .beam(V3(0.66, 0.026, -0.18), V3(0.66, 0.026, 0.40)),
                      .beam(V3(0.53, 0.16, 0.30), V3(0.64, 0.16, 0.30), half: 0.012)]
            return parts + .weightStack(at: V3(0.88, 0, 0.02), lift: 0.4 * c.progress, height: 1.45)
        })
    }()
}
