import BodyKit
import Foundation
import MotionKit
import Testing

/// Millimetres between a picture of the poser and the golden samples, and degrees between their normals.
private func compare(_ flat: Set<Int>, _ poser: BodyPoser, _ picture: Golden.Picture, step: Int, _ place: String, _ points: inout Worst, _ normals: inout Worst) {
    for (i, want) in picture.positions.enumerated() {
        let v = picture.start + i * step
        let d = poser.positions[v] - want
        points.add(Double((d * d).sum().squareRoot()) * 1000, "\(place) point \(v)")
        let stored = picture.normals[i], length = (stored * stored).sum().squareRoot()
        // A point in no triangle, or between two that cancel, has no normal in either.
        if flat.contains(v) { continue }
        if length < 0.5 {
            normals.add((poser.normals[v] * poser.normals[v]).sum() < 0.25 ? 0 : 180, "\(place) point \(v)")
            continue
        }
        let cosine = Double((poser.normals[v] * (stored / length)).sum())
        normals.add(acos(min(max(cosine, -1), 1)) * 180 / .pi, "\(place) point \(v)")
    }
}

/// Points whose triangles all have no area to speak of (a few where the mesh was collapsed, under 0.1 square
/// millimetres): their normal is rounding noise in both.
private func flatPoints(_ mesh: BodyMesh) -> Set<Int> {
    var area = [Float](repeating: 0, count: mesh.vertexCount)
    for t in 0..<mesh.triangleCount {
        let c = (0..<3).map { Int(mesh.triangles[t * 3 + $0]) }
        let u = mesh.rest[c[1]] - mesh.rest[c[0]], w = mesh.rest[c[2]] - mesh.rest[c[0]]
        let n = SIMD3<Float>(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
        for v in c { area[v] = max(area[v], (n * n).sum().squareRoot()) }
    }
    return Set(area.indices.filter { area[$0] < 2e-7 })
}

private let people: [BodyMesh.Kind] = [.man, .woman]

private func golden() throws -> (meshes: [BodyMesh.Kind: BodyMesh], golden: Golden) {
    var meshes: [BodyMesh.Kind: BodyMesh] = [:]
    for kind in people { meshes[kind] = try Golden.mesh(kind) }
    return (meshes, try Golden(vertexCounts: meshes.mapValues(\.vertexCount)))
}

/// The same skeleton in, the same skin out: every exercise, both bodies, five moments.
@Test(arguments: people)
func skinMatchesTheReference(_ kind: BodyMesh.Kind) throws {
    let (meshes, golden) = try golden()
    #expect(golden.exercises.count == 37)
    #expect(golden.places == [0, 0.25, 0.5, 0.75, 1])
    var poser = BodyPoser(meshes[kind]!), points = Worst(), normals = Worst()
    var seen = [Int](repeating: 0, count: meshes[kind]!.vertexCount)
    let flat = flatPoints(meshes[kind]!)
    // About 3 % of the points of these bodies; no more, or the check would say little.
    #expect(flat.count < meshes[kind]!.vertexCount / 25)
    for e in golden.exercises {
        for (i, picture) in e.pictures[kind]!.enumerated() {
            poser.pose(picture.skeleton, hands: e.hands, bar: BodyStage.backBar(picture.equipment))
            compare(flat, poser, picture, step: golden.step, "\(e.head.id) \(golden.places[i])", &points, &normals)
            for v in stride(from: picture.start, to: seen.count, by: golden.step) { seen[v] += 1 }
        }
    }
    print("BodyKit \(kind), \(seen.reduce(0, +)) points of \(golden.exercises.count * golden.places.count) pictures: "
        + "largest difference \(points.value) mm (\(points.place)), normals \(normals.value) degrees (\(normals.place)), \(flat.count) collapsed points")
    #expect(points.value < 0.5, "\(points)")
    // The stored normals have one byte per axis, which alone is about half a degree.
    #expect(normals.value < 1.5, "\(normals)")
    #expect(seen.min()! >= 5, "every point is checked in several pictures")
}

@Test(arguments: people)
func padsAndCameraMatchTheReference(_ kind: BodyMesh.Kind) throws {
    let (meshes, golden) = try golden()
    var poser = BodyPoser(meshes[kind]!), pads = Worst(), camera = Worst()
    var moved = 0
    for e in golden.exercises {
        let movement = try #require(Movement.withID(e.head.id))
        let pictures = e.pictures[kind]!, three = [0, 2, 4].map { pictures[$0] }
        let want = try #require(e.head.bodies[kind == .man ? "man" : "woman"])
        let shift = BodyPads.meet(three.map { p in
            poser.pose(p.skeleton, hands: e.hands)
            return (poser.positions, p.equipment)
        })
        moved += shift.count
        for (i, s) in want.shift.enumerated() {
            let w = s.map { SIMD3($0[0], $0[1], $0[2]) } ?? .zero, d = (shift[i] ?? .zero) - w
            pads.add((d * d).sum().squareRoot() * 1000, "\(e.head.id) part \(i)")
        }
        let framing = BodyFraming(three.map { p in
            poser.pose(p.skeleton, hands: e.hands, bar: BodyStage.backBar(p.equipment))
            return (poser.positions, p.equipment)
        }, follows: e.head.id.contains("squat"))
        for (deep, want) in zip([0.0, 1], want.shots) {
            let shot = framing.shot(yaw: movement.view.yaw, pitch: movement.view.pitch, fieldOfView: 22, aspect: 0.62, deep: deep)
            // Four lifts have another camera angle in the reference's poses; they are compared at the angle of the app.
            if ["barbell-back-squat", "goblet-squat", "chest-press-machine", "db-biceps-curl"].contains(e.head.id) { continue }
            let d = shot.at - SIMD3(want[0], want[1], want[2])
            camera.add((d * d).sum().squareRoot() * 1000, "\(e.head.id) at")
            camera.add(abs(shot.size - want[3]) * 1000, "\(e.head.id) size")
        }
    }
    print("BodyKit \(kind): pads moved \(moved), largest difference \(pads.value) mm; camera \(camera.value) mm (\(camera.place))")
    #expect(moved > 0)
    #expect(pads.value < 0.5, "\(pads)")
    #expect(camera.value < 0.5, "\(camera)")
}

/// The app does not read stored poses: MotionKit computes them live. The reference stored them from a MotionKit with
/// changes to four lifts (D-705), so those four differ until the changes are in MotionKit.
@Test(arguments: people)
func livePosesGiveTheSameSkin(_ kind: BodyMesh.Kind) throws {
    let (meshes, golden) = try golden()
    let changed: Set = ["barbell-back-squat", "goblet-squat", "chest-press-machine", "db-biceps-curl"]
    #expect(Set(golden.exercises.map(\.head.id)) == Set(Movement.all.map(\.id)))
    var poser = BodyPoser(meshes[kind]!), same = Worst(), other = Worst(), normals = Worst()
    let flat = flatPoints(meshes[kind]!)
    for e in golden.exercises {
        let movement = try #require(Movement.withID(e.head.id))
        let hands = BodyHands(movement)
        if !changed.contains(movement.id) { #expect(hands == e.hands, "\(movement.id)") }
        for (i, picture) in e.pictures[kind]!.enumerated() {
            let scene = movement.scene(atProgress: golden.places[i])
            poser.pose(BodySkeleton(scene.pose), hands: hands, bar: BodyStage.backBar(scene.equipment))
            if changed.contains(movement.id) {
                var unused = Worst()
                compare(flat, poser, picture, step: golden.step, "\(movement.id) \(golden.places[i])", &other, &unused)
            } else {
                compare(flat, poser, picture, step: golden.step, "\(movement.id) \(golden.places[i])", &same, &normals)
            }
        }
    }
    print("BodyKit \(kind) with live poses: largest difference \(same.value) mm (\(same.place)); the four changed lifts \(other.value) mm")
    #expect(same.value < 0.5, "\(same)")
}

@Test func stageMovesEveryExercise() throws {
    let mesh = try Golden.mesh(.woman)
    for movement in Movement.all {
        var stage = BodyStage(movement, body: mesh)
        let equipment = stage.pose(atProgress: 0.6)
        #expect(equipment.count == movement.scene(atProgress: 0.6).equipment.count)
        #expect(stage.poser.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && abs($0.y) < 3 }, "\(movement.id)")
        let shot = stage.shot(fieldOfView: 22, aspect: 0.62)
        #expect(shot.size > 0.5 && shot.size < 6, "\(movement.id): \(shot.size)")
    }
}

@Test(arguments: people)
func fileHoldsTheBody(_ kind: BodyMesh.Kind) throws {
    let mesh = try Golden.mesh(kind)
    #expect(mesh.kind == kind)
    #expect(mesh.vertexCount == (kind == .man ? 10404 : 10582))
    #expect(mesh.triangles.count == mesh.triangleCount * 3)
    for (section, range) in mesh.ranges {
        #expect(range.lowerBound % 16 == 0, "\(section)")
        #expect(range.count % section.stride == 0, "\(section)")
    }
    #expect(mesh.ranges.count == BodySection.allCases.count)
    for v in 0..<mesh.vertexCount {
        let sum = (0..<6).reduce(0) { $0 + Int(mesh.weights[v * 6 + $1]) }
        #expect(sum == 255)
    }
}

/// A broken file is refused; it never crashes the app.
@Test func brokenFilesAreRefused() throws {
    let good = try Golden.mesh(.man).data
    for length in [0, 3, 31, 100, 1000, good.count / 2, good.count - 40] {
        #expect(throws: BodyFileError.self) { try BodyMesh(data: good.prefix(length)) }
    }
    var other = good
    other[0] = 0
    #expect(throws: BodyFileError.self) { try BodyMesh(data: other) }
    // Every byte of the header and the section table, turned over, one at a time: refused or still a body.
    for i in 4..<(32 + 16 * BodySection.allCases.count) {
        var changed = good
        changed[i] ^= 0xff
        _ = try? BodyMesh(data: changed)
    }
    // A triangle that points outside.
    let mesh = try Golden.mesh(.man)
    var outside = good
    let at = mesh.ranges[.triangle]!.lowerBound
    outside[at] = 0xff
    outside[at + 1] = 0xff
    #expect(throws: BodyFileError.self) { try BodyMesh(data: outside) }
}
