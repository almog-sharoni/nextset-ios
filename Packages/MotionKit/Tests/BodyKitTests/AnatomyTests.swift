@testable import BodyKit
import Foundation
import MotionKit
import Testing

private let people: [BodyMesh.Kind] = [.man, .woman]

private func muscles(_ names: [String]) -> [Muscle] { names.map { Muscle(rawValue: $0)! } }
private func sides(_ names: [String]) -> [Side] { names.map { $0 == "L" ? .left : .right } }

private func length(_ v: SIMD3<Float>) -> Double { Double((v * v).sum().squareRoot()) }
private func length(_ v: SIMD3<Double>) -> Double { (v * v).sum().squareRoot() }

private func crc32(_ bytes: some Sequence<UInt8>) -> UInt32 {
    let table: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xedb88320 ^ c >> 1 : c >> 1 } }
    return ~bytes.reduce(~UInt32(0)) { table[Int(($0 ^ UInt32($1)) & 0xff)] ^ $0 >> 8 }
}

/// Everything one moment of an exercise needs, as the app would make it.
private struct Moved {
    var inputs: BodyInputs
    var shapes: [(shape: AnatomyShape, value: Float)]
    var moment: AnatomyLife.Moment
}

/// Life, ribs, bellies, tension, swelling, head, capsules and every uniform against the JavaScript: all 37 exercises,
/// five moments, both bodies. `live`: with MotionKit's poses instead of the stored ones.
private func everyPicture(_ kind: BodyMesh.Kind, live: Bool) throws {
    let golden = try AnatomyGolden()
    let (body, drawing, head) = try AnatomyGolden.files(kind)
    let person = golden.people[kind]!
    #expect(golden.head.exercises.count == 37)
    #expect(golden.head.at.count == 5)
    let ribs = AnatomyShapes.ribs(body)
    var poser = BodyPoser(body)
    var points = Worst(), normals = Worst(), headPoints = Worst(), headTurns = Worst(), state = Worst(), uniforms = Worst(), rods = Worst()
    let step = golden.head.step
    var poses = Worst(), within = Worst(), beyond = Worst()
    // Points whose triangles have no area: their normal is rounding noise.
    var area = [Float](repeating: 0, count: body.vertexCount)
    for t in 0..<body.triangleCount {
        let c = (0..<3).map { Int(body.triangles[t * 3 + $0]) }
        let u = body.rest[c[1]] - body.rest[c[0]], w = body.rest[c[2]] - body.rest[c[0]]
        let n = SIMD3<Float>(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
        for v in c { area[v] = max(area[v], (n * n).sum().squareRoot()) }
    }

    for (number, e) in golden.head.exercises.enumerated() {
        let movement = try #require(Movement.withID(e.id))
        let hands = live ? BodyHands(movement)
            : BodyHands(flatLeft: e.flat.contains("L"), flatRight: e.flat.contains("R"),
                        turnedLeft: e.turned.contains("L"), turnedRight: e.turned.contains("R"))
        let main = muscles(e.main), helping = muscles(e.helping), working = sides(e.sides)
        #expect(movement.primary == main && movement.secondary == helping && movement.sides == working, "\(e.id)")
        let bulge = AnatomyShapes.bulge(body, drawing, main: main, helping: helping, sides: working)
        var table = AnatomyUniforms(drawing, main: main, helping: helping, sides: working)
        var life = AnatomyLife(movement), done = 0
        for (i, count) in golden.head.at.enumerated() {
            while done < count { life.step(golden.head.dt); done += 1 }
            let want = e.moments[i], picture = person.pictures[number][i], place = "\(e.id) \(i)"
            let stored = golden.skeletons[number][i]
            var calls = 0
            let moment = life.moment { u in
                calls += 1
                if live { return BodySkeleton(movement.pose(atProgress: u)) }
                return calls == 1 ? stored.0 : stored.1
            }
            for (a, b) in [(moment.progress, want.u), (moment.rightProgress, want.uRight), (life.chest, want.chest), (life.load, want.load),
                           (life.short, want.short), (life.share, want.share)] { state.add(abs(a - b), place) }
            #expect((moment.lean == nil) == (want.lean == nil), "\(place)")
            if let lean = moment.lean, let m = want.lean {
                for (p, column) in [(SIMD3<Double>(1, 0, 0), 0), (SIMD3(0, 1, 0), 4), (SIMD3(0, 0, 1), 8)] {
                    state.add(length(lean.apply(p) - lean.offset - SIMD3(m[column], m[column + 1], m[column + 2])), place)
                }
                state.add(length(lean.offset - SIMD3(m[12], m[13], m[14])), place)
            }
            table.effort(short: life.short, tense: life.load)
            poser.shapes = [(bulge, AnatomyShapes.bulgeValue(short: life.short)), (ribs, Float(life.chest))]
            let bar = want.bar.map { BodyPoser.BackBar(y: Float($0[1]), z: Float($0[2]), radius: Float($0[6])) }
            var inputs = body.inputs(moment.skeleton, hands: hands, bar: bar)
            inputs.restSwelling(of: AnatomyShapes.resting(main: main, helping: helping), in: body)
            poser.pose(inputs)

            if live {
                var off = 0.0
                for (u, table) in [(want.u, stored.0), (want.uRight, stored.1)] {
                    let now = BodySkeleton(movement.pose(atProgress: u))
                    for b in 0..<19 { off = max(off, length(now.bones[b].origin - table.bones[b].origin) * 1000) }
                }
                poses.add(off, "\(place) u \(want.u)")
            }
            for (k, p) in picture.positions.enumerated() {
                let v = picture.start + k * step
                if live {
                    let d = length(poser.positions[v] - p) * 1000
                    if want.u >= 0 && want.u <= 1 && want.uRight >= 0 && want.uRight <= 1 { within.add(d, place) } else { beyond.add(d, place) }
                }
                points.add(length(poser.positions[v] - p) * 1000, "\(place) point \(v)")
                let stored = picture.normals[k], l = (stored * stored).sum().squareRoot()
                if area[v] < 2e-7 || l < 0.5 { continue }
                let cosine = Double((poser.normals[v] * (stored / l)).sum())
                normals.add(acos(min(max(cosine, -1), 1)) * 180 / .pi, "\(place) point \(v)")
            }
            let moved = head.pose(positions: poser.positions, normals: poser.normals, knotUp: AnatomyLook.lyingMovements.contains(e.id))
            for (k, p) in picture.headPositions.enumerated() {
                let v = picture.headStart + k * step * 2
                headPoints.add(length(moved.positions[v] - p) * 1000, "\(place) head \(v)")
                // Stored as one byte per axis; at the neck a direction of the head runs out to nothing.
                headTurns.add(length(moved.normals[v] - picture.headNormals[k]), "\(place) head \(v)")
                headTurns.add(length(moved.sides[v] - picture.headSides[k]), "\(place) head \(v)")
            }

            let capsules = AnatomyCapsule.all(moment.skeleton, body: body, hands: hands)
            #expect(capsules.count == AnatomyCapsule.count)
            for (k, c) in capsules.enumerated() {
                let w = picture.capsules[k]
                rods.add(max(length(c.a - w.a), length(c.b - w.b), abs(c.radius - w.radius)) * 1000, "\(place) rod \(k)")
            }
            let numbers = table.numbers(night: 0, bodyCorners: drawing.vertex.count)
            #expect(numbers.count == 3 + 2 * AnatomyUniforms.rows)
            for (k, row) in (picture.muscles + picture.ends).enumerated() {
                let d = numbers[k + 3] - row
                uniforms.add(Double((d * d).sum().squareRoot()), "\(place) muscle or end \(k)")
            }
            uniforms.add(Double(abs(numbers[2].x - picture.lines)), place)
            uniforms.add(Double(abs(numbers[0].x - picture.relief) + abs(numbers[0].y - picture.fine) + abs(numbers[0].z - picture.tense)), place)
            uniforms.add(Double(abs(numbers[1].x - picture.size) + abs(numbers[1].y - picture.sides.x) + abs(numbers[1].z - picture.sides.y)), place)
            let lamps = AnatomyTheme.lamps(yaw: want.yaw)
            for (a, b) in zip([lamps.key, lamps.back, lamps.side], picture.lamps) { uniforms.add(length(a - b), "\(place) lamp") }
        }
    }
    let name = live ? "with live poses" : "with the stored poses"
    print("Anatomy \(kind) \(name): points \(points.value) mm (\(points.place)), normals \(normals.value) degrees, "
        + "head \(headPoints.value) mm (\(headPoints.place)), head directions \(headTurns.value), rods \(rods.value) mm, "
        + "uniforms \(uniforms.value) (\(uniforms.place)), life \(state.value)")
    if live {
        print("Anatomy \(kind) live: on the path \(within.value) mm (\(within.place)), past an end \(beyond.value) mm (\(beyond.place)); "
            + "the joints of the stored poses are off MotionKit's by up to \(poses.value) mm (\(poses.place))")
    }
    // Live, the difference is that of the stored table, which the page reads between 17 steps.
    let limit = live ? 2.0 : 0.5
    #expect(points.value < limit, "\(points)")
    #expect(headPoints.value < limit, "\(headPoints)")
    #expect(rods.value < limit, "\(rods)")
    #expect(state.value < (live ? 1e-6 : 1e-9), "\(state)")
    #expect(uniforms.value < 1e-5, "\(uniforms)")
    if !live {
        #expect(normals.value < 1.5, "\(normals)")
        #expect(headTurns.value < 0.03, "\(headTurns)")
    }
}

@Test(arguments: people) func anatomyMatchesTheReference(_ kind: BodyMesh.Kind) throws { try everyPicture(kind, live: false) }

/// The app has no stored poses: MotionKit computes them live.
@Test(arguments: people) func anatomyWithLivePoses(_ kind: BodyMesh.Kind) throws { try everyPicture(kind, live: true) }

/// The drawn mesh, its cut at the neck, its tables and its pictures.
@Test(arguments: people)
func anatomyDrawingMatchesTheReference(_ kind: BodyMesh.Kind) throws {
    let golden = try AnatomyGolden()
    let (body, file, head) = try AnatomyGolden.files(kind)
    let person = golden.head.people[AnatomyGolden.who(kind)]!, want = golden.people[kind]!
    let drawing = try AnatomyDrawing(body: body, file: file, head: head)
    #expect(file.muscles.map(\.name) == person.muscles)
    #expect(file.mapSize == person.size)
    #expect(head.corners.count == person.headPoints)
    #expect(drawing.corners.count == person.corners && body.vertexCount == person.points)
    #expect(MemoryLayout<AnatomyDrawing.Corner>.stride == 16)
    #expect(MemoryLayout<AnatomyHead.Corner>.stride == 80)
    var different = 0, off = 0
    for (i, c) in drawing.corners.enumerated() {
        let got = [c.zoneA.x, c.zoneA.y, c.zoneA.z, c.zoneA.w, c.zoneB.x, c.zoneB.y, c.zoneB.z, c.zoneB.w, UInt8(c.right)]
        let stored = Array(want.corners[i * 9..<i * 9 + 9])
        for k in 0..<8 where got[k] != stored[k] { different += 1; off = max(off, abs(Int(got[k]) - Int(stored[k]))) }
        // On the middle line the reference's two roundings leave a hair to one side or the other; nothing hangs on it.
        if got[8] != stored[8], abs(body.rest[Int(c.point)].x) > 1e-6 { different += 1; off = 255 }
    }
    // The way to the seam is a fraction cut to a byte: one step where the last bit of a height differs.
    #expect(off <= 1, "\(different) numbers differ, by up to \(off)")
    #expect(drawing.bodyIndexCount == want.indices.count)
    #expect(drawing.triangles.prefix(drawing.bodyIndexCount).elementsEqual(want.indices.lazy.map { UInt32($0) }))
    #expect(drawing.triangles.count == drawing.bodyIndexCount + head.triangles.count)
    #expect(drawing.triangles.allSatisfy { Int($0) < drawing.corners.count + head.corners.count })

    let relief = try file.relief(), fibres = try file.fibres(), map = try head.map()
    #expect(relief.count == 3 && relief.allSatisfy { $0.format == .grey && $0.bytes.count == file.reliefSize * file.reliefSize && $0.smaller })
    #expect(fibres.format == .rgba && fibres.bytes.count == file.mapSize * file.mapSize * 4 && !fibres.smaller)
    // The same fibre map as the page builds (FNV-1a of its pixels).
    #expect(fibres.bytes.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 } == person.fibres)
    // Every picture unpacks to what the tool packed.
    let drawingSums = try AnatomyContainer(Data(contentsOf: AnatomyGolden.fixture("anatomy-\(AnatomyGolden.who(kind)).nsanat")), magic: "NSAN")
        .array("SUMS", of: UInt32.self, count: 4)
    let planes = (0..<4).flatMap { c in stride(from: c, to: fibres.bytes.count, by: 4).map { fibres.bytes[$0] } }
    #expect(relief.map { crc32($0.bytes) } + [crc32(planes)] == drawingSums)
    let headSum = try AnatomyContainer(Data(contentsOf: AnatomyGolden.fixture("head-\(AnatomyGolden.who(kind)).nshead")), magic: "NSHD")
        .array("SUMS", of: UInt32.self, count: 1)
    #expect([crc32((0..<3).flatMap { c in stride(from: c, to: map.bytes.count, by: 4).map { map.bytes[$0] } })] == headSum)
    #expect(map.bytes.count == head.mapWidth * head.mapHeight * 4)
}

/// Cameras, the lying exercises and how much is drawn in small pictures.
@Test(arguments: people)
func anatomyCamerasAndDetail(_ kind: BodyMesh.Kind) throws {
    let golden = try AnatomyGolden()
    #expect(golden.head.cameras == AnatomyLook.angles.mapValues { [$0.x, $0.y] })
    #expect(golden.head.lying == AnatomyLook.lyingMovements.sorted())
    let (_, drawing, _) = try AnatomyGolden.files(kind)
    var table = AnatomyUniforms(drawing, main: [.chest], helping: [], sides: [.left, .right])
    for row in golden.head.details {
        table.detail(points: row[0])
        for (a, b) in zip([table.relief, table.fine, table.lines], row.dropFirst()) { #expect(abs(Double(a) - b) < 1e-6, "\(row[0])") }
    }
    let numbers = table.numbers(night: 0, bodyCorners: 1)
    #expect(numbers[2].y < 0)
    table.glow = SIMD3(0.5, 0.25, 0)
    #expect(table.numbers(night: 0, bodyCorners: 1)[2] == SIMD4(Float(0.35 + 0.65 * 1.0), 0.5, 0.25, 0))
}

/// Pads meet the body with its bellies as they do on the page.
@Test(arguments: people)
func anatomyPadsMatchTheReference(_ kind: BodyMesh.Kind) throws {
    let golden = try AnatomyGolden()
    let (body, drawing, _) = try AnatomyGolden.files(kind)
    var poser = BodyPoser(body), worst = Worst()
    for e in golden.head.exercises {
        let movement = try #require(Movement.withID(e.id))
        let main = muscles(e.main), helping = muscles(e.helping), hands = BodyHands(movement)
        poser.shapes = [(AnatomyShapes.bulge(body, drawing, main: main, helping: helping, sides: sides(e.sides)), AnatomyShapes.bulgeValue(short: 0.5))]
        let shift = BodyPads.meet([0, 0.5, 1].map { u in
            let scene = movement.scene(atProgress: u)
            var inputs = body.inputs(BodySkeleton(scene.pose), hands: hands)
            inputs.restSwelling(of: main + helping, in: body)
            poser.pose(inputs)
            return (poser.positions, scene.equipment)
        })
        for (i, s) in e.shift[AnatomyGolden.who(kind)]!.enumerated() {
            let w = s.map { SIMD3($0[0], $0[1], $0[2]) } ?? .zero
            worst.add(length((shift[i] ?? .zero) - w) * 1000, "\(e.id) part \(i)")
        }
    }
    print("Anatomy \(kind): pads \(worst.value) mm (\(worst.place))")
    #expect(worst.value < 0.5, "\(worst)")
}

@Test func anatomyTonesAreThePages() throws {
    let golden = try AnatomyGolden()
    for (name, theme) in [("light", AnatomyTheme.light), ("dark", AnatomyTheme.dark)] {
        let want = golden.head.themes[name]!
        var worst = Worst()
        func check(_ got: SIMD3<Float>, _ w: [Float], _ what: String) { worst.add(length(got - SIMD3(w[0], w[1], w[2])), what) }
        let tones = ["body": theme.body, "deep": theme.deep, "cloth": theme.cloth, "hair": theme.hair, "sock": theme.sock,
                     "shoe": theme.shoe, "sole": theme.sole]
        for (key, colour) in tones { check(AnatomyTheme.linear(colour), want.tones[key]!, key) }
        let kinds = ["bar", "handle", "plate", "weight", "pad", "frame", "cable", "pulley", "stack"]
        for (key, colour) in zip(kinds, theme.gear) { check(AnatomyTheme.linear(colour), want.gear[key]!, key) }
        check(AnatomyTheme.linear(theme.key), want.key, "key")
        check(AnatomyTheme.linear(theme.sky), want.sky, "sky")
        check(AnatomyTheme.linear(theme.ground), want.ground, "ground")
        check(AnatomyTheme.linear(theme.rim), want.rim, "rim")
        check(AnatomyTheme.linear(theme.floor), want.floor, "floor")
        #expect(worst.value < 1e-6, "\(name) \(worst)")
        #expect([theme.shine, theme.edge, theme.shade, theme.night, theme.floorDark] == [want.shine, want.edge, want.shade, want.night, want.floorDark], "\(name)")
    }
}

/// The unpacker against the streams it can meet, and against broken ones.
@Test func anatomyInflate() throws {
    func inflate(_ bytes: [UInt8], _ count: Int) throws -> [UInt8] {
        try bytes.withUnsafeBytes { try AnatomyInflate.inflate($0, count: count) }
    }
    // Stored, fixed codes, and a repeat that overlaps itself.
    #expect(try inflate([0x01, 0x03, 0x00, 0xfc, 0xff, 0x61, 0x62, 0x63], 3) == [0x61, 0x62, 0x63])
    #expect(try inflate([0x4b, 0x4c, 0x84, 0x01, 0x00], 10) == [UInt8](repeating: 0x61, count: 10))
    for broken: [UInt8] in [[], [0x07], [0x4b], [0x4b, 0x4c, 0x84], [0x01, 0x03, 0x00, 0x00, 0x00]] {
        #expect(throws: BodyFileError.self) { try inflate(broken, 10) }
    }
    #expect(throws: BodyFileError.self) { try inflate([0x4b, 0x4c, 0x84, 0x01, 0x00], 9) }
    #expect(throws: BodyFileError.self) { try inflate([0x4b, 0x4c, 0x84, 0x01, 0x00], 11) }
}

@Test(arguments: people)
func brokenAnatomyFilesAreRefused(_ kind: BodyMesh.Kind) throws {
    let who = AnatomyGolden.who(kind)
    let (body, _, _) = try AnatomyGolden.files(kind)
    let drawing = try Data(contentsOf: AnatomyGolden.fixture("anatomy-\(who).nsanat"))
    let head = try Data(contentsOf: AnatomyGolden.fixture("head-\(who).nshead"))
    for length in [0, 3, 51, 100, 1000, 100_000] {
        #expect(throws: BodyFileError.self) { try AnatomyFile(data: drawing.prefix(length)).fibres() }
        #expect(throws: BodyFileError.self) { try AnatomyHead(data: head.prefix(length), body: body).map() }
    }
    // Cut in the last picture.
    #expect(throws: BodyFileError.self) { try AnatomyFile(data: drawing.prefix(drawing.count - 200)).fibres() }
    #expect(throws: BodyFileError.self) { try AnatomyHead(data: head.prefix(head.count - 200), body: body).map() }
    // Every byte of the header and the section table, turned over, one at a time: refused or still readable.
    for i in 4..<244 {
        var a = drawing, b = head
        a[i] ^= 0xff
        b[i] ^= 0xff
        _ = try? AnatomyFile(data: a)
        _ = try? AnatomyHead(data: b, body: body)
    }
    // The head of one body does not go on the other.
    let other = try AnatomyGolden.files(kind == .man ? .woman : .man).body
    #expect(throws: BodyFileError.self) { try AnatomyHead(data: head, body: other) }
}
