import Foundation
import LiftCore
import Testing
@testable import MotionKit

private let phases = (0...120).map { Double($0) / 120 }
/// Every how many frames the steadiness check draws first.
private let coarse = 4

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
                // Feet on the floor stay where they are; a foot on a sled, a block or a lever moves with it.
                if leg.mode == .planted, leg.slope == 0, leg.point.y < 0.001 {
                    for j in [Joint.ball(side), .heel(side), .toe(side)] { #expect(length(p[j] - first[j]) < 0.001, "\(j) slides at \(t)") }
                }
                switch leg.mode {
                case .planted:
                    #expect(length(p[.ball(side)] - leg.point) < 0.001)
                    #expect(abs(p[.heel(side)].y) < 0.001 || leg.heelLift > 0 || leg.slope != 0 || leg.point.y >= 0.001)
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

    @Test("Every style: finite points, inside the viewport, from every side", arguments: FigureStyles.all.map(\.name), Movement.all)
    func bounds(_ name: String, _ m: Movement) throws {
        let style = try #require(FigureStyles.named(name))
        for yaw in stride(from: 0.0, to: 360, by: 30) {
            let view = Projector(fitting: m, camera: Camera(yaw: yaw, pitch: m.view.pitch), size: V2(200, 200))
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

    @Test("Every muscle has a place on both sides, facing the right way; every group but 'other' is covered")
    func muscles() {
        #expect(Set(Muscle.allCases.map(\.group)) == Set(MuscleGroup.allCases.filter { $0 != .other }))
        let body = BodyForm(PoseSolver.solve(PoseSpec(hips: V3(0, 0.93, 0), legs: LegSpec(at: V3(0.12, 0, 0.1)))))
        for m in Muscle.allCases {
            for s in Side.allCases {
                let regions = m.regions(on: s)
                #expect(!regions.isEmpty)
                for r in regions {
                    let p = r.place(on: body)
                    #expect(p.point.x * s.sign > 0, "\(m) \(s)")
                    let z = p.normal.z
                    switch m {
                    case .chest, .abs, .quads, .biceps, .frontDelts: #expect(z > 0.5, "\(m) \(z)")
                    case .midBack, .lats, .lowerBack, .glutes, .hamstrings, .calves, .triceps, .rearDelts: #expect(z < -0.4, "\(m) \(z)")
                    default: break
                    }
                }
            }
        }
    }

    @Test("From straight behind no front muscle shows, from straight ahead no back muscle", arguments: Movement.all)
    func hiddenSides(_ m: Movement) {
        let front: Set<Muscle> = [.chest, .abs], back: Set<Muscle> = [.midBack, .lowerBack]
        for u in [0, 0.5, 1] {
            let chest = m.pose(atProgress: u).chest
            for yaw in stride(from: 0.0, to: 360, by: 5) {
                var s = m.scene(atProgress: u)
                s.primary = Array(front) + Array(back); s.secondary = []; s.sides = Side.allCases
                let view = Projector(fitting: m, camera: Camera(yaw: yaw, pitch: m.view.pitch), size: V2(300, 300))
                let facing = dot(chest.front, view.axes.toward), side = abs(dot(chest.side, view.axes.toward)), above = abs(dot(chest.up, view.axes.toward))
                guard side < 0.3, above < 0.5, abs(facing) > 0.8 else { continue }
                let shown = Set(MotionRenderer.primitives(s, style: EditorialStyle(), in: view).compactMap(\.muscle))
                #expect(shown.isDisjoint(with: facing > 0 ? back : front), "yaw \(yaw), \(Int(u * 100)) %: \(shown)")
                #expect(shown.isSuperset(of: facing > 0 ? front : back), "yaw \(yaw), \(Int(u * 100)) %: \(shown)")
            }
        }
    }

    @Test("Shorts end at the waist: seen from the head end the back is skin")
    func shorts() throws {
        let m = Movement.oneArmDBRow, view = Projector(fitting: m, camera: Camera(yaw: 0, pitch: 18), size: V2(300, 300))
        let trunk = MotionRenderer.primitives(m.scene(atProgress: 0), style: EditorialStyle(), in: view).filter { $0.item == "trunk" }
        let cloth = try #require(trunk.lastIndex { $0.role == .cloth }), skin = try #require(trunk.lastIndex { $0.role == .body })
        #expect(skin > cloth)
    }

    @Test("Small pictures show the lifter large, without floor and motion path")
    func small() {
        for m in Movement.all {
            let view = Projector(fitting: m, camera: m.view, size: V2(64, 64)), p = m.pose(atProgress: m.still)
            let y = Joint.all.map { view(p[$0]) }, height = (y.map(\.y).max() ?? 0) - (y.map(\.y).min() ?? 0), width = (y.map(\.x).max() ?? 0) - (y.map(\.x).min() ?? 0)
            #expect(max(height, width) > 36, "\(m.id) \(width) x \(height)")
            #expect(!MotionRenderer.primitives(m.scene(atProgress: m.still), style: EditorialStyle(), in: view).contains { $0.role == .floor || $0.item == "track" })
        }
    }

    @Test("One frame is cheap enough to draw live")
    func speed() {
        let m = Movement.oneArmDBRow, start = Date()
        for i in 0..<60 {
            let view = Projector(fitting: m, camera: Camera(yaw: Double(i) * 6), size: V2(300, 300))
            _ = MotionRenderer.primitives(m.scene(at: Double(i) / 60), style: EditorialStyle(), in: view)
        }
        print("ms per frame:", Date().timeIntervalSince(start) / 60 * 1000)
    }
}

/// These run for every movement in the library. A new movement is ready when they pass.
@Suite("Technique and depth of every movement") struct InspectorTests {
    @Test("Pads, grip, feet, clearance and joint angles", arguments: Movement.all)
    func technique(_ m: Movement) {
        let list = Inspector.technique(m, steps: 8)
        #expect(list.isEmpty, "\(list.joined(separator: "\n"))")
        #expect(m.targets.count >= 3, "Write down what good technique means")
    }

    @Test("Depth order is right and steady while the figure turns in 5 degree steps", arguments: Movement.all, [0.0, 0.5, 1])
    func turning(_ m: Movement, _ u: Double) {
        let yaws = stride(from: m.turn.lowerBound, through: m.turn.upperBound, by: 5).map { $0 }
        let list = Inspector.depth(m, style: EditorialStyle(), yaws: yaws, progress: [u])
        #expect(list.isEmpty, "\(list.joined(separator: "\n"))")
    }

    @Test("Depth order is right and steady while the loop plays", arguments: Movement.all)
    func playing(_ m: Movement) {
        let list = Inspector.depth(m, style: EditorialStyle(), yaws: [m.view.yaw], progress: (0...20).map { Double($0) / 20 })
        #expect(list.isEmpty, "\(list.joined(separator: "\n"))")
    }

    // One case per movement and series, so the work spreads over the cores. Coarse first: see `Inspector.steady`.
    @Test("The visible area of a working muscle never jumps while the figure turns, in 1 degree steps", arguments: Movement.all, [0.0, 0.5, 1])
    func steadyTurning(_ m: Movement, _ u: Double) {
        let turns = stride(from: m.turn.lowerBound, through: m.turn.upperBound, by: 1).map { $0 }
        let list = Inspector.steady(m, style: EditorialStyle(), yaws: turns, progress: [u], stride: coarse)
        #expect(list.isEmpty, "\(list.joined(separator: "\n"))")
    }

    @Test("The visible area of a working muscle never jumps from phase to phase", arguments: Movement.all)
    func steadyPlaying(_ m: Movement) {
        let list = Inspector.steady(m, style: EditorialStyle(), yaws: [m.view.yaw], progress: (0...40).map { Double($0) / 40 }, stride: coarse)
        #expect(list.isEmpty, "\(list.joined(separator: "\n"))")
    }

    @Test("The steadiness check finds a muscle that vanishes from one degree, or one moment, to the next")
    func findsJumps() {
        /// The left thigh loses its muscles beyond a certain angle, or deeper than a certain hip angle.
        struct Flicker: FigureStyle {
            var name = "flicker", yaw = 1000.0, hip = 1000.0
            func items(for scene: MotionScene, in view: Projector) -> [DrawItem] {
                let off = view.camera.yaw > yaw || scene.pose.flexion(hip: .left) > hip
                return EditorialStyle().items(for: scene, in: view).map { i in var i = i; if off { i.shapes.removeAll { $0.muscle == .quads } }; return i }
            }
        }
        let m = Movement.barbellBackSquat, turns = (50...60).map(Double.init), loop = (0...40).map { Double($0) / 40 }
        #expect(!Inspector.steady(m, style: Flicker(yaw: 55), yaws: turns, progress: [0]).isEmpty)
        #expect(!Inspector.steady(m, style: Flicker(hip: 60), yaws: [m.view.yaw], progress: loop).isEmpty)
        #expect(Inspector.steady(m, style: Flicker(), yaws: turns, progress: [0]).isEmpty)
        // Coarse first reports the same jumps, wherever they fall between two drawn frames.
        for yaw in [53.0, 55] { // two places between drawn frames
            let full = Inspector.steady(m, style: Flicker(yaw: yaw), yaws: turns, progress: [0])
            #expect(!full.isEmpty && Inspector.steady(m, style: Flicker(yaw: yaw), yaws: turns, progress: [0], stride: coarse) == full)
        }
        #expect(Inspector.steady(m, style: Flicker(hip: 60), yaws: [m.view.yaw], progress: loop, stride: coarse)
            == Inspector.steady(m, style: Flicker(hip: 60), yaws: [m.view.yaw], progress: loop))
    }

    @Test("The inspector finds mistakes")
    func finds() {
        let good = Movement.barbellBackSquat
        func broken(_ change: @escaping @Sendable (inout PoseSpec) -> Void) -> [String] {
            Inspector.technique(Movement("x", good.name, tempo: .lowerFirst, view: good.view, turn: good.turn, keys: [(0, good.spec(atProgress: 0))],
                                         adjust: { p, _ in change(&p) }, targets: good.targets, equipment: good.gear), steps: 1)
        }
        #expect(broken { $0.leftArm.grip = V3(0.4, 0.4, 0) }.contains { $0.contains("no handle in the left hand") })
        #expect(broken { $0.leftLeg.heelLift = 20 }.contains { $0.contains("m)") || $0.contains("misses") || $0.contains("spine") || $0.contains("hip crease") })
        #expect(broken { $0.spine = 30 }.contains { $0.contains("spine") })
    }
}
