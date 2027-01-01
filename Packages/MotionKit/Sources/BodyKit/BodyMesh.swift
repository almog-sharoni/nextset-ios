import Foundation

/// One body as read from its binary file. Immutable; ``BodyPoser`` moves it.
public struct BodyMesh: Sendable {
    public enum Kind: UInt32, CaseIterable, Sendable { case man = 0, woman = 1 }
    public static let influences = 6
    public static let muscleCount = 16
    public static let zoneCount = 6

    /// The whole file: a compute step binds it and uses ``ranges`` as offsets.
    public let data: Data
    public let ranges: [BodySection: Range<Int>]
    public let kind: Kind
    public let vertexCount, triangleCount: Int
    /// Integer units of the positions per metre.
    public let scale: Float
    /// Metres that 127 steps of a zone or muscle byte stand for.
    public let distance: Float

    /// Rest pose with closed hands, metres.
    public let rest: [SIMD3<Float>]
    public let triangles: [UInt16]
    /// ``influences`` per vertex.
    public let bones, weights: [UInt8]
    /// ``zoneCount`` and ``muscleCount`` signed distances per vertex, 128 = on the border.
    public let zones, muscles: [UInt8]

    let openIndex: [UInt16]
    let openPosition: [SIMD3<Float>]
    let restJoints: [RestJoint]
    struct Correction: Sendable { var joint, shapes, count, indexStart, shapeStart, mapStart, lowStart, highStart: Int }
    let corrections: [Correction]
    let correctionIndex: [UInt16]
    let correctionShape: [Int8]
    let correctionMap: [Float]
    let neighbourStart: [UInt32]
    let neighbour: [UInt16]
    let faceStart: [UInt32]
    let face: [UInt16]
    struct Run: Sendable { var kind, start, count: Int }
    let swells: [Run]
    let swellIndex: [UInt16]
    let swellDirection: [SIMD3<Float>]
    let tauts: [Run]
    let tautIndex: [UInt16]
    let tautStrength: [Float]

    /// A file that comes with the package: `Bodies/<name>-man.<type>`.
    static func file(_ name: String, _ kind: Kind, _ type: String) throws -> URL {
        let who = kind == .man ? "man" : "woman"
        guard let url = Bundle.module.url(forResource: "\(name)-\(who)", withExtension: type, subdirectory: "Bodies") else {
            throw BodyFileError("\(name)-\(who).\(type) is missing in the app")
        }
        return url
    }

    /// The plain body that comes with the package.
    public init(_ kind: Kind) throws {
        try self.init(contentsOf: Self.file("body", kind, "nsbody"))
    }

    public init(contentsOf url: URL) throws { try self.init(data: Data(contentsOf: url)) }

    public init(data: Data) throws {
        let data = Data(data)  // offsets from 0
        self.data = data
        func u32(_ at: Int) throws -> UInt32 {
            guard at >= 0, at + 4 <= data.count else { throw BodyFileError("the file ends early") }
            return data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self)) }
        }
        guard data.count >= BodyFileLayout.headerBytes, Array(data.prefix(4)) == BodyFileLayout.magic else {
            throw BodyFileError("not a body file")
        }
        guard try u32(4) == BodyFileLayout.version else { throw BodyFileError("unknown version") }
        guard let kind = Kind(rawValue: try u32(8)) else { throw BodyFileError("unknown body") }
        self.kind = kind
        vertexCount = Int(try u32(12)); triangleCount = Int(try u32(16))
        scale = Float(try u32(20)); distance = Float(bitPattern: try u32(24))
        let count = Int(try u32(28))
        guard vertexCount > 0, vertexCount <= 65536, triangleCount > 0, triangleCount <= 65536, scale > 0, count <= 64 else {
            throw BodyFileError("impossible sizes")
        }
        var found: [BodySection: Range<Int>] = [:]
        for i in 0..<count {
            let at = BodyFileLayout.headerBytes + i * BodyFileLayout.entryBytes
            let tag = try u32(at), offset = Int(try u32(at + 4)), length = Int(try u32(at + 8)), stride = Int(try u32(at + 12))
            guard let s = BodySection.allCases.first(where: { $0.tag == tag }) else { continue }
            guard stride == s.stride, length % stride == 0, offset % BodyFileLayout.alignment == 0, offset + length <= data.count else {
                throw BodyFileError("section \(s.rawValue) is broken")
            }
            found[s] = offset..<offset + length
        }
        ranges = found

        func array<T: BitwiseCopyable>(_ s: BodySection, of: T.Type, count expected: Int? = nil) throws -> [T] {
            guard let r = found[s] else { throw BodyFileError("section \(s.rawValue) is missing") }
            let n = r.count / MemoryLayout<T>.stride
            guard n * MemoryLayout<T>.stride == r.count, expected == nil || n == expected else {
                throw BodyFileError("section \(s.rawValue) has the wrong length")
            }
            return [T](unsafeUninitializedCapacity: n) { buffer, filled in
                data.withUnsafeBytes { raw in
                    UnsafeMutableRawBufferPointer(buffer).copyMemory(from: UnsafeRawBufferPointer(rebasing: raw[r]))
                }
                filled = n
            }
        }
        func below(_ a: [UInt16], _ n: Int, _ s: BodySection) throws {
            guard a.allSatisfy({ Int($0) < n }) else { throw BodyFileError("section \(s.rawValue) points outside") }
        }
        let v = vertexCount, unit = scale
        func points(_ s: BodySection, count expected: Int?) throws -> [SIMD3<Float>] {
            let raw: [Int16] = try array(s, of: Int16.self, count: expected.map { $0 * 3 })
            return (0..<raw.count / 3).map { (i: Int) -> SIMD3<Float> in
                let k = i * 3
                return SIMD3<Float>(Float(raw[k]), Float(raw[k + 1]), Float(raw[k + 2])) / unit
            }
        }
        rest = try points(.restPosition, count: v)
        triangles = try array(.triangle, of: UInt16.self, count: triangleCount * 3)
        try below(triangles, v, .triangle)
        bones = try array(.bone, of: UInt8.self, count: v * Self.influences)
        weights = try array(.weight, of: UInt8.self, count: v * Self.influences)
        guard bones.allSatisfy({ $0 < BodyRig.boneCount }) else { throw BodyFileError("unknown bone") }
        zones = try array(.zone, of: UInt8.self, count: v * Self.zoneCount)
        muscles = try array(.muscle, of: UInt8.self, count: v * Self.muscleCount)
        openIndex = try array(.openIndex, of: UInt16.self)
        try below(openIndex, v, .openIndex)
        openPosition = try points(.openPosition, count: openIndex.count)

        let joints: [Float] = try array(.restJoint, of: Float.self, count: BodyRig.bindNames.count * 12)
        restJoints = (0..<BodyRig.bindNames.count).map { i in
            let f = (0..<12).map { Double(joints[i * 12 + $0]) }
            return RestJoint(origin: SIMD3(f[0], f[1], f[2]),
                             turn: Mat3(rows: SIMD3(f[3], f[4], f[5]), SIMD3(f[6], f[7], f[8]), SIMD3(f[9], f[10], f[11])))
        }

        correctionIndex = try array(.correctionIndex, of: UInt16.self)
        try below(correctionIndex, v, .correctionIndex)
        correctionShape = try array(.correctionShape, of: Int8.self)
        correctionMap = try array(.correctionMap, of: Float.self)
        let table: [UInt32] = try array(.correctionTable, of: UInt32.self)
        var list: [Correction] = []
        for i in stride(from: 0, to: table.count, by: 8) {
            let f = (0..<8).map { Int(table[i + $0]) }
            let c = Correction(joint: f[0], shapes: f[1], count: f[2], indexStart: f[3], shapeStart: f[4], mapStart: f[5], lowStart: f[6], highStart: f[7])
            guard c.joint < BodyShape.joints.count, c.shapes <= 64, c.count <= v,
                  c.indexStart + c.count <= correctionIndex.count, c.shapeStart + c.count * c.shapes * 3 <= correctionShape.count,
                  c.mapStart + c.shapes * BodyShape.featureCounts[c.joint] <= correctionMap.count,
                  c.lowStart + c.shapes <= correctionMap.count, c.highStart + c.shapes <= correctionMap.count
            else { throw BodyFileError("a correction table is broken") }
            list.append(c)
        }
        corrections = list

        func lists(_ startSection: BodySection, _ itemSection: BodySection, limit: Int) throws -> ([UInt32], [UInt16]) {
            let start: [UInt32] = try array(startSection, of: UInt32.self, count: v + 1)
            let items: [UInt16] = try array(itemSection, of: UInt16.self)
            guard start[0] == 0, Int(start[v]) == items.count, zip(start, start.dropFirst()).allSatisfy({ $0 <= $1 }) else {
                throw BodyFileError("section \(startSection.rawValue) is broken")
            }
            try below(items, limit, itemSection)
            return (start, items)
        }
        (neighbourStart, neighbour) = try lists(.neighbourStart, .neighbour, limit: v)
        (faceStart, face) = try lists(.faceStart, .face, limit: triangleCount)

        func runs(_ s: BodySection, items: Int) throws -> [Run] {
            let raw: [UInt32] = try array(s, of: UInt32.self)
            return try stride(from: 0, to: raw.count, by: 4).map { i in
                let r = Run(kind: Int(raw[i]), start: Int(raw[i + 1]), count: Int(raw[i + 2]))
                guard r.start + r.count <= items else { throw BodyFileError("section \(s.rawValue) is broken") }
                return r
            }
        }
        swellIndex = try array(.swellIndex, of: UInt16.self)
        try below(swellIndex, v, .swellIndex)
        let directions: [Float] = try array(.swellDirection, of: Float.self, count: swellIndex.count * 3)
        swellDirection = (0..<swellIndex.count).map { (i: Int) -> SIMD3<Float> in
            SIMD3<Float>(directions[i * 3], directions[i * 3 + 1], directions[i * 3 + 2])
        }
        swells = try runs(.swellTable, items: swellIndex.count)
        guard swells.allSatisfy({ $0.kind < BodyShape.swelling.count }) else { throw BodyFileError("unknown swelling muscle") }
        tautIndex = try array(.tautIndex, of: UInt16.self)
        try below(tautIndex, v, .tautIndex)
        tautStrength = try array(.tautStrength, of: Float.self, count: tautIndex.count)
        tauts = try runs(.tautTable, items: tautIndex.count)
        let starts = neighbourStart
        guard tauts.allSatisfy({ $0.kind <= 32 }), tautIndex.allSatisfy({ starts[Int($0)] < starts[Int($0) + 1] }) else {
            throw BodyFileError("the taut places are broken")
        }
    }
}
