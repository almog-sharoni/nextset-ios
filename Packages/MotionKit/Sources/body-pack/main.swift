import BodyKit
import Foundation
import MotionKit

// body-pack <body.json> <out.nsbody>    writes a body file of the JSON tables
// body-pack <body.json> <out.nsbody> <anatomy.json>    the same with the muscle bellies of the Anatomy look
// body-pack bench <body.nsbody>...      times the processor work of one picture, every movement at many places
// body-pack shader                       prints the Metal source of both looks
// body-pack scene ...                    writes one picture for scripts/body-shader-check.sh (Scene.swift)
// body-pack pictures <list> <folder>     writes the pictures of scripts/anatomy-pictures.py
// body-pack strip ...                    writes one repetition for scripts/anatomy-strip.py

struct JSONBody: Decodable {
    struct Open: Decodable { var index, position: String }
    struct Joint: Decodable { var o, r: [Double] }
    struct Bind: Decodable { var bones: [String: Joint] }
    struct Table: Decodable { var joint: String; var k: Int; var map, low, high: [Float]; var index, shape: String }
    var kind: String
    var scale, influences: Int
    var distance: Float
    var rig, muscles, zones: [String]
    var position, index, bone, weight, zone, muscle: String
    var openHand: Open
    var bind: Bind
    var corrections: [Table]
}

struct Failure: Error, CustomStringConvertible { let description: String }

func bytes(_ base64: String) throws -> [UInt8] {
    guard let d = Data(base64Encoded: base64) else { throw Failure(description: "bad base64") }
    return [UInt8](d)
}
func shorts(_ base64: String) throws -> [UInt16] {
    let b = try bytes(base64)
    guard b.count % 2 == 0 else { throw Failure(description: "odd number of bytes") }
    return stride(from: 0, to: b.count, by: 2).map { UInt16(b[$0]) | UInt16(b[$0 + 1]) << 8 }
}

/// `bellies`: anatomy-*.json, whose `shift` moves every point of the rest pose (int8, the same units).
func convert(_ json: Data, bellies: Data? = nil) throws -> Data {
    let j = try JSONDecoder().decode(JSONBody.self, from: json)
    guard j.rig == BodyRig.names, j.influences == BodyMesh.influences, j.zones == ["shorts", "top", "hair", "sock", "sole", "shoe"],
          j.muscles == Muscle.allCases.map(\.rawValue), let kind = ["man": BodyMesh.Kind.man, "woman": .woman][j.kind]
    else { throw Failure(description: "the file has another rig, another muscle list or another body") }
    let bind = try BodyRig.bindNames.flatMap { name -> [Float] in
        guard let b = j.bind.bones[name], b.o.count == 3, b.r.count == 9 else { throw Failure(description: "no rest joint \(name)") }
        return (b.o + b.r).map { Float($0) }
    }
    let corrections = try j.corrections.map { c in
        BodySource.Correction(joint: c.joint, shapes: c.k, map: c.map, low: c.low, high: c.high, index: try shorts(c.index),
                              shape: try bytes(c.shape).map { Int8(bitPattern: $0) })
    }
    var position = try shorts(j.position).map { Int16(bitPattern: $0) }
    if let bellies {
        struct Bellies: Decodable { var kind, shift: String }
        let a = try JSONDecoder().decode(Bellies.self, from: bellies)
        let shift = try bytes(a.shift).map { Int16(Int8(bitPattern: $0)) }
        guard a.kind == j.kind, shift.count == position.count else { throw Failure(description: "the bellies are of another body") }
        for i in position.indices {
            let (sum, overflow) = position[i].addingReportingOverflow(shift[i])
            guard !overflow else { throw Failure(description: "a point leaves the body") }
            position[i] = sum
        }
    }
    return try BodySource(
        kind: kind, scale: j.scale, distance: j.distance, muscleNames: j.muscles,
        position: position, index: try shorts(j.index),
        bone: try bytes(j.bone), weight: try bytes(j.weight), zone: try bytes(j.zone), muscle: try bytes(j.muscle),
        openIndex: try shorts(j.openHand.index), openPosition: try shorts(j.openHand.position).map { Int16(bitPattern: $0) },
        bind: bind, corrections: corrections).encoded()
}

func bench(_ path: String) throws {
    let mesh = try BodyMesh(contentsOf: URL(fileURLWithPath: path))
    let clock = ContinuousClock()
    var setUp: [Double] = [], skeleton: [Double] = [], picture: [Double] = []
    func milliseconds(_ d: Duration) -> Double { Double(d.components.seconds) * 1e3 + Double(d.components.attoseconds) * 1e-15 }
    var sink: Float = 0
    for movement in Movement.all {
        var stage: BodyStage?
        setUp.append(milliseconds(clock.measure { stage = BodyStage(movement, body: mesh) }))
        guard var stage else { continue }
        for i in 0..<60 {
            let u = Double(i) / 59
            skeleton.append(milliseconds(clock.measure { sink += Float(BodySkeleton(movement.scene(atProgress: u).pose).toeLeft.y) }))
            picture.append(milliseconds(clock.measure { _ = stage.pose(atProgress: u) }))
            sink += stage.poser.positions[0].y
        }
    }
    func report(_ name: String, _ t: [Double]) {
        let s = t.sorted()
        print(String(format: "  %@: mean %.3f ms, median %.3f, 99th %.3f, worst %.3f (%d times)", name,
                     s.reduce(0, +) / Double(s.count), s[s.count / 2], s[s.count * 99 / 100], s.last!, s.count))
    }
    print("\(path): \(mesh.vertexCount) points, \(Movement.all.count) movements, check \(sink)")
    report("set up one exercise (pads, camera)", setUp)
    report("MotionKit pose and equipment alone", skeleton)
    report("one picture (MotionKit + rig + skin + normals)", picture)
}

do {
    let a = Array(CommandLine.arguments.dropFirst())
    if a.first == "bench" {
        for path in a.dropFirst() { try bench(path) }
    } else if a.first == "shader" {
        print(BodyShaders.source(for: NeutralLook()) + AnatomyLook().shader)
    } else if a.first == "scene" {
        try scene(Array(a.dropFirst()))
    } else if a.first == "pictures" {
        try pictures(Array(a.dropFirst()))
    } else if a.first == "strip" {
        try strip(Array(a.dropFirst()))
    } else if a.count == 2 || a.count == 3 {
        let bellies = a.count == 3 ? try Data(contentsOf: URL(fileURLWithPath: a[2])) : nil
        let out = try convert(Data(contentsOf: URL(fileURLWithPath: a[0])), bellies: bellies)
        _ = try BodyMesh(data: out)  // never write a file the reader refuses
        try out.write(to: URL(fileURLWithPath: a[1]))
        print("\(a[1]): \(out.count) bytes")
    } else {
        print("usage: body-pack <body.json> <out.nsbody> [anatomy.json] | body-pack bench <body.nsbody>...")
        exit(2)
    }
} catch {
    print("body-pack: \(error)")
    exit(1)
}
