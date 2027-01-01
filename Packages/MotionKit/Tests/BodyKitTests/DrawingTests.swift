@testable import BodyKit
import Foundation
import MotionKit
import MuscleKit
import Testing

/// What the drawing step gets from BodyKit: equipment as triangles, cameras, the list of passes, colours.
@Suite struct DrawingTests {
    @Test func equipmentIsClosedAndLooksOutwards() throws {
        for movement in Movement.all {
            let equipment = movement.scene(atProgress: 0.4).equipment
            let mesh = GearMesh(equipment), parts = GearMesh.parts(equipment)
            #expect(mesh.partCount == equipment.count && parts.count == equipment.count)
            #expect(mesh.triangles.allSatisfy { Int($0) < mesh.vertices.count })
            #expect(MemoryLayout<GearMesh.Vertex>.stride == 32 && MemoryLayout<GearMesh.Part>.stride == 64)
            func world(_ v: GearMesh.Vertex) -> (at: SIMD3<Float>, normal: SIMD3<Float>) {
                let g = parts[Int(v.normal.w)], a = SIMD4(v.place.x, v.place.y + v.place.w * g.more.x, v.place.z, 1), n = SIMD4(v.normal.x, v.normal.y, v.normal.z, 0)
                func turned(_ q: SIMD4<Float>) -> SIMD3<Float> { SIMD3((g.r0 * q).sum(), (g.r1 * q).sum(), (g.r2 * q).sum()) }
                return (turned(a), turned(n))
            }
            let points = mesh.vertices.map(world)
            #expect(points.allSatisfy { abs(($0.normal * $0.normal).sum() - 1) < 1e-3 }, "\(movement.id)")
            var inwards = Set<Float>()
            for t in stride(from: 0, to: mesh.triangles.count, by: 3) {
                let a = points[Int(mesh.triangles[t])], b = points[Int(mesh.triangles[t + 1])], c = points[Int(mesh.triangles[t + 2])]
                let face = RigMath.cross(SIMD3<Double>(b.at - a.at), SIMD3<Double>(c.at - a.at)), size = RigMath.length(face)
                guard size > 1e-9 else { continue }
                let normal = SIMD3<Double>(a.normal + b.normal + c.normal)
                if (face * normal).sum() <= 0 { inwards.insert(mesh.vertices[Int(mesh.triangles[t])].normal.w) }
            }
            #expect(inwards.isEmpty, "\(movement.id): triangles of these parts look inwards")
        }
    }

    /// The ends of a cable stay where they are when it gets longer.
    @Test func equipmentReachesItsEnds() throws {
        let movement = try #require(Movement.withID("wide-grip-lat-pulldown"))
        for u in [0.0, 0.5, 1] {
            let equipment = movement.scene(atProgress: u).equipment, parts = GearMesh.parts(equipment)
            let mesh = GearMesh(movement.scene(atProgress: 0).equipment)
            for (i, part) in equipment.enumerated() {
                guard case let .rod(a, b, r) = part.solid else { continue }
                let along = RigMath.norm(b - a), g = parts[i]
                // The axis of the piece; the round parts lie sideways of it.
                var heights: [Double] = []
                for v in mesh.vertices where Int(v.normal.w) == i {
                    let y: Float = v.place.y + v.place.w * g.more.x
                    let p = SIMD3<Float>(g.r0.y * y + g.r0.w, g.r1.y * y + g.r1.w, g.r2.y * y + g.r2.w)
                    let gap: SIMD3<Double> = SIMD3<Double>(p) - a
                    heights.append((gap * along).sum())
                }
                #expect(abs((heights.min() ?? 9) + r) < 1e-4 && abs((heights.max() ?? 9) - RigMath.length(b - a) - r) < 1e-4, "\(part.kind) at \(u)")
            }
        }
    }

    @Test(arguments: [0.5, 1.0, 1.8])
    func cameraHoldsEverything(aspect: Double) throws {
        let body = try BodyMesh(.man)
        for movement in Movement.all {
            let scene = BodyScene(movement, body: body), yaw = movement.view.yaw + 20, pitch = movement.view.pitch
            let fits = scene.stage.framing.fits(yaw: yaw, pitch: pitch, fieldOfView: 22, aspect: aspect)
            #expect(scene.stage.framing.shot(fits, deep: 0.3) == scene.stage.framing.shot(yaw: yaw, pitch: pitch, fieldOfView: 22, aspect: aspect, deep: 0.3))
            let eye = BodyEye(scene.stage.framing.shot(fits), yaw: yaw, pitch: pitch, fieldOfView: 22, aspect: aspect)
            let moment = scene.stage.moment(atProgress: 0)
            let studio = scene.studio(eye: eye, yaw: yaw, moment: moment, light: NeutralLook().light(dark: false), colours: colours, floor: true)
            // As many rows as `Studio` in the shader, and no more rods than it has room for.
            #expect(studio.numbers.count == 70 && moment.capsules.count <= BodyCapsule.count)
            for p in scene.stage.framing.all {
                let v = SIMD4(Float(p.x), Float(p.y), Float(p.z), 1), q = eye.view * v, s = studio.sun * v
                #expect(abs(q.x) <= q.w * 1.001 && abs(q.y) <= q.w * 1.001 && q.z > 0 && q.z < q.w, "\(movement.id) \(q)")
                #expect(s.z > 0 && s.z < 1, "\(movement.id): behind or in front of the lamp \(s)")
            }
        }
    }

    private var colours: BodyColours {
        BodyColours(body: 0xEEEEEE, shade: 0xAAAAAA, shorts: 1, top: 1, hair: 1, sock: 1, shoe: 1, sole: 1, main: 0xFF0000, helping: 0xFFAAAA, gear: Array(repeating: 0x888888, count: 9))
    }

    @Test func passesAreThoseOfTheProcessor() throws {
        for kind in BodyMesh.Kind.allCases {
            let body = try BodyMesh(kind), plain = body.passes(bar: false), barred = body.passes(bar: true)
            #expect(barred.count == plain.count + 1 && barred.contains { $0.kernel == .press } && !plain.contains { $0.kernel == .press })
            #expect(plain.first?.kernel == .copy && plain.suffix(2).map(\.kernel) == [.face, .normal])
            #expect(plain.filter { $0.kernel == .correct }.count == body.corrections.count && plain.filter { $0.kernel == .pull }.count == body.tauts.reduce(0) { $0 + Int($1.kind) })
            let weights = plain.filter { $0.kernel == .correct }.reduce(0) { $0 + $1.c }
            let movement = Movement.all[0], stage = BodyStage(movement, body: body)
            #expect(stage.inputs(atProgress: 0.3).body.shapes.count == weights)
            // The lists of a look come after the muscles, and before the bones.
            let grown = body.passes(bar: false, growth: [10, 20])
            let own = grown.filter { $0.kernel == .grow }
            #expect(own.map(\.a) == [0, 10] && own.map(\.b) == [body.swells.count, body.swells.count + 1])
            #expect(grown.firstIndex { $0.kernel == .grow }! < grown.firstIndex { $0.kernel == .skin }!)
        }
    }

    @Test func onlyTheWorkingSideIsMarked() throws {
        let body = try BodyMesh(.woman)
        let both = body.work(main: [.biceps], helping: [.forearms], sides: [.left, .right]), left = body.work(main: [.biceps], helping: [], sides: [.left])
        #expect(both.count == body.vertexCount * 2)
        for v in 0..<body.vertexCount {
            #expect(both[v * 2] == body.muscles[v * 16 + Muscle.allCases.firstIndex(of: .biceps)!])
            #expect(left[v * 2] == (body.rest[v].x >= 0 ? both[v * 2] : 0) && left[v * 2 + 1] == 0)
        }
        #expect(both.contains { $0 > 128 })
    }

    @Test func coloursAreTheExactCurve() {
        #expect(BodyColours.linear(0x000000) == .zero && BodyColours.linear(0xFFFFFF) == SIMD3(1, 1, 1))
        for c in 0...255 {
            let x = Double(BodyColours.linear(UInt32(c)).z), back = x <= 0.0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - 0.055
            #expect(Int((back * 255).rounded()) == c)
        }
    }

    /// Every kernel and every function the app asks for is in the text.
    @Test func shaderHasItsFunctions() {
        let looks: [any BodyLook] = [NeutralLook(), AnatomyLook()]
        for look in looks {
            let text = BodyShaders.source(for: look)
            for k in BodyPass.Kernel.allCases { #expect(text.contains("kernel void \(k.rawValue)("), "\(k)") }
            for name in [look.vertex, look.shadow, look.fragment, look.gear, look.floor, "gearVertex", "gearShadow", "floorVertex"] {
                #expect(text.contains(" \(name)("), "\(look.name): \(name)")
            }
        }
    }

    /// The plain body is drawn as it is.
    @Test func plainLookAddsNothing() throws {
        let look = NeutralLook(), dress = try look.dress(.man), movement = Movement.all[0]
        let scene = BodyScene(movement, look: look, dress: dress), plain = BodyScene(movement, body: try BodyMesh(.man))
        #expect(scene.stage.padShift == plain.stage.padShift && scene.stage.growth.isEmpty && dress.triangles == nil)
        let picture = Body3DPicture(progress: 0.4, deep: 0.4, yaw: 20, pitch: 8, colours: colours)
        #expect(scene.numbers(picture) == [.zero] && look.colours(colours, dark: true) == colours)
        #expect(look.view(of: movement).yaw == movement.view.yaw)
    }
}
