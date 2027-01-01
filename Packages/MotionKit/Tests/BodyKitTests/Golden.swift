import BodyKit
import Foundation
import MotionKit

/// The numbers of `scripts/body-golden.mjs`: what the JavaScript base computes.
struct Golden {
    struct Head: Decodable {
        struct Gear: Decodable { var kind, type: String; var holds: [String]; var n: Int }
        struct Person: Decodable { var shift: [[Double]?]; var shots: [[Double]] }
        struct Exercise: Decodable {
            var id: String
            var flat, turned: [String]
            var gear: [Gear]
            var bodies: [String: Person]
        }
        var step: Int
        var places: [Double]
        var bones: [String]
        var exercises: [Exercise]
    }
    struct Picture {
        var skeleton: BodySkeleton
        var equipment: [Equipment]
        /// Which points of the body the samples are: `start`, then every `step`-th.
        var start: Int
        var positions: [SIMD3<Float>]
        var normals: [SIMD3<Float>]
    }
    struct Exercise {
        var head: Head.Exercise
        var hands: BodyHands
        /// By body, then by place on the path.
        var pictures: [BodyMesh.Kind: [Picture]]
    }

    let step: Int
    let places: [Double]
    let exercises: [Exercise]

    static func fixture(_ name: String) -> URL { Bundle.module.resourceURL!.appendingPathComponent("Fixtures/\(name)") }
    static func mesh(_ kind: BodyMesh.Kind) throws -> BodyMesh {
        try BodyMesh(contentsOf: fixture(kind == .man ? "body-man.nsbody" : "body-woman.nsbody"))
    }

    /// The samples in the repository, or a larger file named by `BODYKIT_GOLDEN`.
    init(vertexCounts: [BodyMesh.Kind: Int]) throws {
        let url = ProcessInfo.processInfo.environment["BODYKIT_GOLDEN"].map(URL.init(fileURLWithPath:)) ?? Self.fixture("golden.bin")
        let data = [UInt8](try Data(contentsOf: url))
        var at = 4
        let length = Int(data[0]) | Int(data[1]) << 8 | Int(data[2]) << 16 | Int(data[3]) << 24
        let head = try JSONDecoder().decode(Head.self, from: Data(data[at..<at + length]))
        at += (length + 3) / 4 * 4
        func floats(_ n: Int) -> [Float] {
            let out = data.withUnsafeBytes { raw in (0..<n).map { raw.loadUnaligned(fromByteOffset: at + $0 * 4, as: Float.self) } }
            at += n * 4
            return out
        }
        var picture = 0, list: [Exercise] = []
        for e in head.exercises {
            let moments = head.places.map { _ -> (BodySkeleton, [Equipment]) in
                let f = floats(19 * 9 + 6).map(Double.init)
                func v(_ i: Int) -> SIMD3<Double> { SIMD3(f[i], f[i + 1], f[i + 2]) }
                let skeleton = BodySkeleton(bones: (0..<19).map { .init(origin: v($0 * 9), up: v($0 * 9 + 3), front: v($0 * 9 + 6)) },
                                            toeLeft: v(171), toeRight: v(174))
                return (skeleton, e.gear.map { Self.equipment($0, floats($0.n).map(Double.init)) })
            }
            var pictures: [BodyMesh.Kind: [Picture]] = [:]
            for kind in [BodyMesh.Kind.man, .woman] {
                let count = vertexCounts[kind]!
                pictures[kind] = head.places.indices.map { i in
                    let start = ((picture + i) * 7) % head.step
                    let n = (count - start + head.step - 1) / head.step
                    let positions = data.withUnsafeBytes { raw in
                        (0..<n).map { p -> SIMD3<Float> in
                            let s = { (c: Int) in Float(raw.loadUnaligned(fromByteOffset: at + p * 6 + c * 2, as: Int16.self)) / 12000 }
                            return SIMD3(s(0), s(1), s(2))
                        }
                    }
                    let base = at + n * 6
                    let normals = (0..<n).map { p in
                        SIMD3<Float>(Float(Int8(bitPattern: data[base + p * 3])), Float(Int8(bitPattern: data[base + p * 3 + 1])),
                                     Float(Int8(bitPattern: data[base + p * 3 + 2]))) / 127
                    }
                    at = (base + n * 3 + 3) / 4 * 4
                    return Picture(skeleton: moments[i].0, equipment: moments[i].1, start: start, positions: positions, normals: normals)
                }
            }
            picture += head.places.count
            let hands = BodyHands(flatLeft: e.flat.contains("L"), flatRight: e.flat.contains("R"),
                                  turnedLeft: e.turned.contains("L"), turnedRight: e.turned.contains("R"))
            list.append(Exercise(head: e, hands: hands, pictures: pictures))
        }
        precondition(at == data.count, "the golden file has another layout")
        step = head.step; places = head.places; exercises = list
    }

    private static func equipment(_ g: Head.Gear, _ v: [Double]) -> Equipment {
        func at(_ i: Int) -> V3 { V3(v[i], v[i + 1], v[i + 2]) }
        let solid: Solid = switch g.type {
        case "rod": .rod(at(0), at(3), radius: v[6])
        case "disc": .disc(at(0), at(3), radius: v[6])
        default: .box(Frame(origin: at(0), side: at(3), up: at(6), front: at(9)), half: at(12), round: v[15])
        }
        let holds = g.holds.map { name in BodyPart.all.first { Self.name($0) == name }! }
        return Equipment(Equipment.Kind(rawValue: g.kind)!, solid, holds: holds)
    }

    /// `glute(.left)` is written `gluteL`.
    private static func name(_ part: BodyPart) -> String {
        let words = String(describing: part).split { "().".contains($0) }.map(String.init)
        return words.count > 1 ? words[0] + (words.last == "left" ? "L" : "R") : words[0]
    }
}

/// The largest difference seen, and where.
struct Worst: CustomStringConvertible {
    var value = 0.0
    var place = "nowhere"
    mutating func add(_ v: Double, _ p: @autoclosure () -> String) {
        // A NaN counts as the worst there is.
        if !(v <= value) { value = v.isNaN ? .infinity : v; place = p() }
    }
    /// Numbers compared as whole units: how many, how many differ, and by how much at most.
    var numbers = 0, changed = 0, units = 0
    mutating func add(units n: Int) { numbers += 1; if n > 0 { changed += 1; units = max(units, n) } }
    var description: String { "\(value) at \(place)" }
}
