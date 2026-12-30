import Foundation

extension Movement {
    /// Wide overhand grip, thighs under the roller, slight lean back. The bar comes down to the upper chest, the elbows go
    /// down beside the ribs.
    public static let wideGripLatPulldown: Movement = {
        let slope = V3(-1, 0.22, 0)
        let start = PoseSpec(hips: V3(0, 0.56, 0), lean: -5, spine: 0, head: -8,
                             arms: ArmSpec(grip: V3(0.42, 1.635, 0.13), handle: slope, elbow: V3(0.8, -0.5, -0.1), shrug: 4),
                             legs: LegSpec(at: V3(0.17, 0, 0.47), toeOut: 10))
        let end = start.with {
            $0.lean = -11; $0.spine = -5; $0.head = 0
            for s in Side.allCases {
                $0[arm: s].grip.y = 0.985; $0[arm: s].grip.z = 0.06; $0[arm: s].shrug = -6; $0[arm: s].reach = -12
                $0[arm: s].elbow = V3(0.25 * s.sign, -1, -0.35)
            }
        }
        return Movement("wide-grip-lat-pulldown", "Wide Grip Lat Pulldown", primary: [.lats], secondary: [.midBack, .biceps, .rearDelts],
                        tempo: .liftFirst, view: Camera(yaw: 148, pitch: 8), turn: 80...205, trackSide: 1, keys: [(0, start), (1, end)],
                        targets: [
                            .elbow(at: [0], 4...25), .lean(at: [1], -20 ... -9), .shoulder(at: [1], 15...55), .flatBack(-8...1),
                            .init("bar in front of the upper chest (m up the trunk)", at: [1], 0.10...0.20) { p in p.chest.local(p[.grip(.left)]).y },
                            .init("bar close to the chest (m)", at: [1], 0.10...0.17) { p in p.chest.local((p[.grip(.left)] + p[.grip(.right)]) / 2).z },
                        ],
                        equipment: { c in
            let l = c.pose[.grip(.left)], r = c.pose[.grip(.right)], dir = normalize(slope), wheel = 0.13
            let li = l + dir * 0.12, ri = r + V3(-dir.x, dir.y, 0) * 0.12, mid = (li + ri) / 2, hook = mid + V3(0, 0.06, 0)
            var parts: [Equipment] = [.init(.bar, .rod(l - dir * 0.13, li, radius: 0.014)), .init(.bar, .rod(r - V3(-dir.x, dir.y, 0) * 0.13, ri, radius: 0.014)),
                                      .init(.bar, .rod(li, ri, radius: 0.014)), .init(.bar, .rod(mid, hook, radius: 0.012)),
                                      .cable(hook, V3(0, 1.84, wheel + 0.05))]
            parts += .hangingPulley(under: V3(0, 1.92, wheel)) + .pad(Frame(origin: V3(0, 0.425, 0.04)), half: V3(0.17, 0.035, 0.17), holds: .seat)
            parts += [.init(.pad, .disc(V3(-0.24, 0.664, 0.27), V3(0.24, 0.664, 0.27), radius: 0.055), holds: [.thigh(.left), .thigh(.right)]),
                      .beam(V3(0, 0.664, 0.33), V3(0, 0.664, 0.58)), .beam(V3(0, 0.026, 0.58), V3(0, 1.94, 0.58)),
                      .beam(V3(0, 1.94, 0.74), V3(0, 1.94, 0.06)), .beam(V3(0, 0.026, -0.12), V3(0, 0.026, 0.72)),
                      .beam(V3(0, 0.05, 0.04), V3(0, 0.39, 0.04)), .beam(V3(-0.24, 0.026, -0.12), V3(0.24, 0.026, -0.12))]
            return parts + .weightStack(at: V3(0, 0, 0.74), lift: 1.635 - l.y, height: 1.92)
        })
    }()
}
