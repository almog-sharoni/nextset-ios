import Foundation

extension Movement {
    /// Cue: lower back down, palms pressing the floor; curl the hips off the floor and bring the knees to the chest, no swing.
    public static let reverseCrunch: Movement = {
        let start = PoseSpec(hips: V3(0, 0.138, 0), lean: -90, spine: 0, head: -12,
                             arms: ArmSpec(grip: V3(0.27, 0.052, 0.12), handle: V3(-1, 0, 0), elbow: V3(1, 0.3, 0), fingers: V3(0, 0, 1)),
                             legs: LegSpec(at: V3(0.11, 0.6, 0.58), toeOut: 6, heelLift: 55, slope: 100))
        let end = start.with {
            $0.lean = -126; $0.spine = 36
            for s in Side.allCases { $0[leg: s].point = V3(0.11 * s.sign, 0.91, 0.10); $0[leg: s].slope = 130 }
        }
        return Movement("reverse-crunch", "Reverse Crunch", tempo: .liftFirst, view: Camera(yaw: 118, pitch: 12), turn: 55...140, track: .feet, trackSide: -1, still: 0.85, keys: [(0, start), (1, end)],
                        adjust: { p, _ in
                            // The upper back stays where it is on the floor; the pelvis curls up around it.
                            var flat = p; flat.lean = -90; flat.spine = 0
                            p.hips += PoseSolver.solve(flat)[.ribs] - PoseSolver.solve(p)[.ribs]
                        },
                        targets: [.lean(at: Target.always, -93 ... -87), .knee(at: Target.always, 70...115),
                                  .init("hips curl off the floor (m)", at: [1], 0.22...0.34) { $0.hips.origin.y },
                                  .init("knees come to the chest (m)", at: [1], 0.20...0.42) { length($0[.knee(.left)] - $0.chest.point(V3($0[.knee(.left)].x, 0.1, 0.1))) },
                                  .init("thighs up at the start", at: [0], 80...100) { $0.flexion(hip: .left) }],
                        equipment: { _ in
            .pad(Frame(origin: V3(0, 0.015, -0.34)), half: V3(0.40, 0.015, 0.62), holds: [.trunk, .head, .hand(.left), .hand(.right)])
        })
    }()
}
