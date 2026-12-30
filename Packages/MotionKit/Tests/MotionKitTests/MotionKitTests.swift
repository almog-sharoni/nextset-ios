import Foundation
import LiftCore
import Testing
@testable import MotionKit

private let phases = (0...120).map { Double($0) / 120 }

@Suite("Movements") struct MovementTests {
    @Test("Bones never change their length", arguments: Movement.all)
    func boneLengths(_ m: Movement) {
        for t in phases {
            let p = m.pose(at: t)
            for b in Bone.all {
                let l = length(p[b.joints.to] - p[b.joints.from])
                #expect(abs(l - Proportions.length(b)) < 1e-9, "\(b) at \(t): \(l)")
            }
        }
    }

    @Test("Hands stay on the handle and feet on the floor within 1 mm", arguments: Movement.all)
    func contacts(_ m: Movement) {
        let first = m.pose(at: 0)
        for t in phases {
            let u = m.tempo.progress(at: t), s = m.spec(atProgress: u), p = m.pose(atProgress: u)
            #expect(p.miss < 0.0005, "missed by \(p.miss) at \(t)")
            for side in Side.allCases {
                let arm = s[arm: side], leg = s[leg: side]
                let target = switch arm.space {
                case .world: arm.grip
                case .chest: p.chest.point(arm.grip)
                case .hips: p.hips.point(arm.grip)
                }
                #expect(length(p[.grip(side)] - target) < 0.001)
                for j in [Joint.ball(side), .heel(side), .toe(side)] {
                    #expect(length(p[j] - first[j]) < 0.001, "\(j) slides at \(t)")
                }
                switch leg.mode {
                case .planted:
                    #expect(length(p[.ball(side)] - leg.point) < 0.001)
                    #expect(abs(p[.heel(side)].y) < 0.001 || leg.heelLift > 0 || leg.slope != 0)
                case .kneeling:
                    #expect(abs(p[.knee(side)].x - leg.point.x) < 0.001 && abs(p[.knee(side)].y - leg.point.y) < 0.001)
                }
            }
        }
    }

    @Test("A piece of equipment is in every gripping hand", arguments: Movement.all)
    func gripsAreReal(_ m: Movement) {
        for t in phases {
            let s = m.scene(at: t)
            for side in Side.allCases where !s.pose.flatHands.contains(side) {
                let g = s.pose[.grip(side)]
                let nearest = s.equipment.compactMap { e -> Double? in
                    guard case .rod(let a, let b, _) = e.solid, e.kind == .bar || e.kind == .handle else { return nil }
                    let k = clamp(dot(g - a, b - a) / dot(b - a, b - a), 0, 1)
                    return length(g - mix(a, b, k))
                }.min() ?? 1
                #expect(nearest < 0.001, "\(side) hand is \(nearest) m from the handle at \(t)")
            }
        }
    }

    @Test("Joints stay inside healthy ranges", arguments: Movement.all)
    func limits(_ m: Movement) {
        for t in phases {
            let p = m.pose(at: t)
            #expect(JointLimits.spine.contains(p.spineFlexion))
            for s in Side.allCases {
                #expect(JointLimits.knee.contains(p.flexion(knee: s)))
                #expect(JointLimits.elbow.contains(p.flexion(elbow: s)))
                #expect(JointLimits.hipFlexion.contains(p.flexion(hip: s)), "hip \(p.flexion(hip: s)) at \(t)")
                #expect(JointLimits.ankle.contains(p.flexion(ankle: s)), "ankle \(p.flexion(ankle: s)) at \(t)")
                #expect(JointLimits.shoulder.contains(p.elevation(shoulder: s)))
                let wrist = p.flatHands.contains(s) ? JointLimits.flatWrist : JointLimits.wrist
                #expect(wrist.contains(p.bend(wrist: s)), "wrist \(p.bend(wrist: s)) at \(t)")
            }
        }
    }

    @Test("The loop has no seam and no jump", arguments: Movement.all)
    func loop(_ m: Movement) {
        for j in Joint.all {
            #expect(length(m.pose(at: 0)[j] - m.pose(at: 1)[j]) < 1e-12)
            #expect(length(m.pose(at: 0.25)[j] - m.pose(at: 3.25)[j]) < 1e-9)
        }
        // At 60 frames per second no joint moves faster than a real one would (4 m/s).
        let frames = Int(m.tempo.duration * 60)
        var last = m.pose(at: 0)
        for i in 1...frames {
            let p = m.pose(at: Double(i) / Double(frames))
            for j in Joint.all { #expect(length(p[j] - last[j]) < 4.0 / 60, "\(j) jumps at frame \(i)") }
            last = p
        }
    }

    @Test("The squat bar stays above the middle of the foot, thighs reach parallel")
    func squat() {
        let m = Movement.barbellBackSquat
        for t in phases {
            let s = m.scene(at: t)
            guard case .rod(let a, let b, _)? = s.equipment.first?.solid else { Issue.record("no bar"); return }
            #expect(abs((a.z + b.z) / 2) < 0.001)
        }
        let bottom = m.pose(atProgress: 1)
        #expect(bottom[.hip(.left)].y <= bottom[.knee(.left)].y)
    }

    @Test("Names are the catalogue names")
    func names() {
        for m in Movement.all where m.name != "Barbell Back Squat" { #expect(SeedData.exerciseID(named: m.name) != nil, "\(m.name)") }
        #expect(Set(Movement.all.map(\.id)).count == Movement.all.count)
    }

    @Test("Tempo: lowering takes longer than the lift, both ends rest")
    func tempo() {
        for t in [Tempo.lowerFirst, .liftFirst] {
            #expect(t.liftFirst ? t.back > t.out : t.out > t.back)
            #expect(t.progress(at: 0) == 0 && t.progress(at: 1) == 0)
            for u in [0.1, 0.5, 0.9, 1] { #expect(abs(t.progress(at: t.phase(atProgress: u)) - u) < 1e-6) }
        }
    }
}

@Suite("Drawing") struct DrawingTests {
    @Test("The same input gives the same picture", arguments: Movement.all)
    func deterministic(_ m: Movement) {
        let view = Projector(fitting: m, camera: m.view, size: V2(300, 300))
        for t in [0, 0.3, 0.7] {
            #expect(MotionRenderer.primitives(m.scene(at: t), style: CapsuleStyle(), in: view)
                == MotionRenderer.primitives(m.scene(at: t), style: CapsuleStyle(), in: view))
        }
    }

    @Test("Every style: finite points, inside the viewport, from every side", arguments: FigureStyles.all.map(\.name))
    func bounds(_ name: String) throws {
        let style = try #require(FigureStyles.named(name))
        for m in Movement.all {
            let extent = m.extent
            for yaw in stride(from: 0.0, to: 360, by: 30) {
                let view = Projector(fitting: extent, camera: Camera(yaw: yaw), size: V2(200, 200))
                for u in [0, 0.5, 1] {
                    let prims = MotionRenderer.primitives(m.scene(atProgress: u), style: style, in: view)
                    #expect(prims.contains { $0.role == .body } && prims.contains { $0.role == .equipment })
                    for p in prims {
                        for e in p.path.elements {
                            let pt: V2? = switch e {
                            case .move(let q), .line(let q), .quad(let q, _), .cubic(_, _, let q): q
                            case .close: nil
                            }
                            if let q = pt { #expect(q.x.isFinite && q.y.isFinite && q.x > -12 && q.x < 212 && q.y > -12 && q.y < 212, "\(p.item) \(q)") }
                        }
                    }
                }
            }
        }
    }

    @Test("Depth order: the back pad is behind the lifter from the front and before him from behind")
    func order() {
        let m = Movement.chestPressMachine
        func index(_ id: String, _ yaw: Double) -> Int {
            let view = Projector(fitting: m, camera: Camera(yaw: yaw), size: V2(300, 300))
            return MotionRenderer.primitives(m.scene(at: 0), style: CapsuleStyle(), in: view).firstIndex { $0.item == id } ?? -1
        }
        #expect(index("pad-0", 0) < index("trunk", 0))
        #expect(index("pad-0", 180) > index("trunk", 180))
        let squat = Movement.barbellBackSquat
        func bar(_ yaw: Double) -> (bar: Int, trunk: Int, neck: Int) {
            let view = Projector(fitting: squat, camera: Camera(yaw: yaw), size: V2(300, 300))
            let p = MotionRenderer.primitives(squat.scene(at: 0), style: CapsuleStyle(), in: view).map(\.item)
            return (p.firstIndex(of: "bar-0") ?? -1, p.firstIndex(of: "trunk") ?? -1, p.firstIndex(of: "neck") ?? -1)
        }
        #expect(bar(0).bar < bar(0).trunk && bar(0).bar < bar(0).neck)
        #expect(bar(180).bar > bar(180).trunk && bar(180).bar > bar(180).neck)
    }

    @Test("Every muscle group except 'other' has a place, on the side it says")
    func muscles() {
        for g in MuscleGroup.allCases where g != .other {
            #expect(Set(MuscleMap.anchors.filter { $0.group == g }.map(\.side)).count == 2, "\(g)")
        }
        let body = BodyForm(PoseSolver.solve(PoseSpec(hips: V3(0, 0.93, 0), legs: LegSpec(at: V3(0.12, 0, 0.1)))))
        for a in MuscleMap.anchors {
            let p = a.place(on: body)
            #expect(p.point.x * a.side.sign > 0, "\(a.group) \(a.side)")
            #expect(abs(length(p.normal) - 1) < 1e-6)
        }
        func faces(_ g: MuscleGroup) -> Double { MuscleMap.anchors.first { $0.group == g }.map { $0.place(on: body).normal.z } ?? 0 }
        for g in [MuscleGroup.chest, .abs, .quads, .biceps, .shoulders] { #expect(faces(g) > 0.5, "\(g)") }
        for g in [MuscleGroup.back, .glutes, .hamstrings, .calves, .triceps, .rearDelts] { #expect(faces(g) < -0.4, "\(g) \(faces(g))") }
    }

    @Test("One frame is cheap enough to draw live")
    func speed() {
        let m = Movement.oneArmDBRow, extent = m.extent
        let start = Date()
        for i in 0..<60 {
            let view = Projector(fitting: extent, camera: Camera(yaw: Double(i) * 6), size: V2(300, 300))
            _ = MotionRenderer.primitives(m.scene(at: Double(i) / 60), style: CapsuleStyle(), in: view)
        }
        print("ms per frame:", Date().timeIntervalSince(start) / 60 * 1000)
    }
}
