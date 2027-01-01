@testable import BodyKit
import Foundation
import MotionKit

/// The numbers of `scripts/anatomy-golden.mjs`: what the JavaScript of the Anatomy look computes, with its own stage,
/// life and view, for all exercises, both bodies, five moments of a repetition.
struct AnatomyGolden {
    struct Head: Decodable {
        struct Tone: Decodable {
            var tones, gear: [String: [Float]]
            var key, sky, ground, rim, floor: [Float]
            var shine, edge, shade, night, floorDark: Float
        }
        struct Person: Decodable {
            var points, corners, indices, headPoints, size: Int
            var fibres: UInt32
            var muscles: [String]
        }
        struct Moment: Decodable {
            var u, uRight, chest, load, short, share, yaw: Double
            /// A 4 x 4 matrix, column by column.
            var lean: [Double]?
            var bar: [Double]?
        }
        struct Exercise: Decodable {
            var id: String
            var main, helping, sides, flat, turned: [String]
            var moments: [Moment]
            var shift: [String: [[Double]?]]
        }
        var step: Int
        var at: [Int]
        var dt: Double
        var lying: [String]
        /// Yaw and pitch per exercise.
        var cameras: [String: [Double]]
        /// Width of the picture, relief, fine, lines.
        var details: [[Double]]
        var themes: [String: Tone]
        var people: [String: Person]
        var exercises: [Exercise]
    }
    struct Picture {
        var start, headStart: Int
        var positions, normals, headPositions, headNormals, headSides: [SIMD3<Float>]
        var capsules: [AnatomyCapsule]
        var muscles, ends: [SIMD4<Float>]
        var relief, fine, tense, size, lines: Float
        var sides: SIMD2<Float>
        var lamps: [SIMD3<Double>]
    }
    struct Person {
        /// Nine bytes per drawn point: zoneA, zoneB, right.
        var corners: [UInt8]
        var indices: [UInt16]
        /// By exercise, then by moment.
        var pictures: [[Picture]]
    }

    let head: Head
    /// By exercise, by moment: the movement's skeleton at `u` and at `uRight`, before life changes it.
    let skeletons: [[(BodySkeleton, BodySkeleton)]]
    let people: [BodyMesh.Kind: Person]

    static func fixture(_ name: String) -> URL { Bundle.module.resourceURL!.appendingPathComponent("Fixtures/\(name)") }
    static func who(_ kind: BodyMesh.Kind) -> String { kind == .man ? "man" : "woman" }

    static func files(_ kind: BodyMesh.Kind) throws -> (body: BodyMesh, drawing: AnatomyFile, head: AnatomyHead) {
        let body = try BodyMesh(contentsOf: fixture("anatomy-\(who(kind)).nsbody"))
        return (body, try AnatomyFile(contentsOf: fixture("anatomy-\(who(kind)).nsanat")),
                try AnatomyHead(contentsOf: fixture("head-\(who(kind)).nshead"), body: body))
    }

    /// The samples in the repository, or a larger file named by `BODYKIT_ANATOMY_GOLDEN`.
    init() throws {
        let url = ProcessInfo.processInfo.environment["BODYKIT_ANATOMY_GOLDEN"].map(URL.init(fileURLWithPath:))
            ?? Self.fixture("anatomy-golden.bin")
        let data = [UInt8](try Data(contentsOf: url))
        let length = Int(data[0]) | Int(data[1]) << 8 | Int(data[2]) << 16 | Int(data[3]) << 24
        let head = try JSONDecoder().decode(Head.self, from: Data(data[4..<4 + length]))
        var at = 4 + length
        func read<T: BitwiseCopyable>(_: T.Type, _ n: Int) -> [T] {
            let out = data.withUnsafeBytes { raw in (0..<n).map { raw.loadUnaligned(fromByteOffset: at + $0 * MemoryLayout<T>.stride, as: T.self) } }
            at = (at + n * MemoryLayout<T>.stride + 3) / 4 * 4
            return out
        }
        func skeleton() -> BodySkeleton {
            let f = read(Float.self, 19 * 9 + 6).map(Double.init)
            func v(_ i: Int) -> SIMD3<Double> { SIMD3(f[i], f[i + 1], f[i + 2]) }
            return BodySkeleton(bones: (0..<19).map { .init(origin: v($0 * 9), up: v($0 * 9 + 3), front: v($0 * 9 + 6)) },
                                toeLeft: v(171), toeRight: v(174))
        }
        skeletons = head.exercises.map { e in e.moments.map { _ in (skeleton(), skeleton()) } }
        var people: [BodyMesh.Kind: Person] = [:]
        var picture = 0
        for kind in [BodyMesh.Kind.man, .woman] {
            let person = head.people[Self.who(kind)]!
            let corners = read(UInt8.self, person.corners * 9), indices = read(UInt16.self, person.indices)
            let pictures = head.exercises.map { e in
                e.moments.map { _ -> Picture in
                    let step = head.step
                    let start = (picture * 7) % step, headStart = (picture * 11) % (step * 2) % person.headPoints
                    picture += 1
                    let n = (person.points - start + step - 1) / step, m = (person.headPoints - headStart + step * 2 - 1) / (step * 2)
                    func vectors(_ a: [Float]) -> [SIMD3<Float>] { stride(from: 0, to: a.count, by: 3).map { SIMD3(a[$0], a[$0 + 1], a[$0 + 2]) } }
                    let p = vectors(read(Int16.self, n * 3).map { Float($0) / 12000 })
                    let q = vectors(read(Int8.self, n * 3).map { Float($0) / 127 })
                    let hp = vectors(read(Int16.self, m * 3).map { Float($0) / 12000 })
                    let hq = read(Int8.self, m * 6).map { Float($0) / 127 }
                    let u = read(Float.self, 640)
                    let capsules = (0..<16).map { i in
                        AnatomyCapsule(a: SIMD3(Double(u[i * 4]), Double(u[i * 4 + 1]), Double(u[i * 4 + 2])),
                                       b: SIMD3(Double(u[64 + i * 3]), Double(u[65 + i * 3]), Double(u[66 + i * 3])), radius: Double(u[i * 4 + 3]))
                    }
                    let muscles = (0..<64).map { SIMD4(u[112 + $0 * 4], u[113 + $0 * 4], u[114 + $0 * 4], u[115 + $0 * 4]) }
                    let ends = (0..<64).map { SIMD4(u[368 + $0 * 4], u[369 + $0 * 4], u[370 + $0 * 4], u[371 + $0 * 4]) }
                    let lamps = (0..<3).map { SIMD3(Double(u[631 + $0 * 3]), Double(u[632 + $0 * 3]), Double(u[633 + $0 * 3])) }
                    return Picture(start: start, headStart: headStart, positions: p, normals: q, headPositions: hp,
                                   headNormals: (0..<m).map { SIMD3(hq[$0 * 6], hq[$0 * 6 + 2], hq[$0 * 6 + 4]) },
                                   headSides: (0..<m).map { SIMD3(hq[$0 * 6 + 1], hq[$0 * 6 + 3], hq[$0 * 6 + 5]) },
                                   capsules: capsules, muscles: muscles, ends: ends, relief: u[624], fine: u[625], tense: u[626],
                                   size: u[627], lines: u[630], sides: SIMD2(u[628], u[629]), lamps: lamps)
                }
            }
            people[kind] = Person(corners: corners, indices: indices, pictures: pictures)
        }
        precondition(at == data.count, "the golden file has another layout")
        self.head = head
        self.people = people
    }
}
