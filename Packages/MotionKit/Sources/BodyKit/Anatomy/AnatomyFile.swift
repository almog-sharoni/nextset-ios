import Foundation
import MotionKit

/// One muscle of the drawing.
public struct AnatomyMuscle: Sendable, Equatable {
    public var name: String
    /// The muscle of MuscleKit that lights it, or none (bone, serratus and the like).
    public var group: Muscle?
    public var bone: Bool
    /// Metres across and along.
    public var width, length: Float
    /// How far the tendon reaches in from the start and from the end, as a share of the way along.
    public var ends: SIMD2<Float>
}

/// A picture as a Metal texture takes it: rows from the top, never through a colour space.
public struct AnatomyPicture: Sendable, Equatable {
    public enum Format: Sendable, Equatable {
        /// `r8Unorm`.
        case grey
        /// `rgba8Unorm`.
        case rgba
    }
    public var format: Format
    public var width, height: Int
    public var bytes: Data
    /// Smaller copies (mipmaps) are to be made from it; false for the map that is read texel by texel.
    public var smaller: Bool
}

/// The drawing of the muscles of one body (`anatomy-man.nsanat`): the unrolled mesh, what every point of the body
/// knows about its muscle, and the four pictures. It goes with the body file that has the muscle bellies
/// (`anatomy-man.nsbody`).
public struct AnatomyFile: Sendable {
    public let kind: BodyMesh.Kind
    /// Points of the body file it goes with.
    public let bodyPoints: Int
    public let muscles: [AnatomyMuscle]
    /// For every drawn point the point of the body; a point on a seam of the unrolled skin is drawn twice or more.
    public let vertex: [UInt16]
    /// Corners of the drawn triangles, all of them (the head is not cut off yet).
    public let triangles: [UInt16]
    /// Two per drawn point, 0...65535 for 0...1.
    public let uv: [UInt16]
    /// Per point of the body: 1 + the muscle on top there (0 none), the way along it, the way to its edge (255 = 3 cm).
    public let strap, along, edge: [UInt8]
    /// Texels of one side of the three relief maps, and of the fibre map.
    public let reliefSize, mapSize: Int
    private let file: AnatomyContainer

    public init(contentsOf url: URL) throws { try self.init(data: Data(contentsOf: url)) }

    public init(data: Data) throws {
        let file = try AnatomyContainer(data, magic: "NSAN")
        let n = file.numbers.map(Int.init)
        guard let kind = BodyMesh.Kind(rawValue: file.numbers[0]), n[1] > 0, n[1] <= 65536, n[2] > 0, n[2] <= 65536,
              n[3] > 0, n[3] <= 1 << 18, n[4] > 0, n[4] <= 4096, n[5] > 0, n[5] <= 4096, n[6] <= 63
        else { throw BodyFileError("impossible sizes") }
        self.kind = kind; bodyPoints = n[1]; reliefSize = n[4]; mapSize = n[5]
        vertex = try file.array("VERT", of: UInt16.self, count: n[2])
        triangles = try file.array("INDX", of: UInt16.self, count: n[3] * 3)
        uv = try file.array("UVCO", of: UInt16.self, count: n[2] * 2)
        strap = try file.array("STRP", of: UInt8.self, count: n[1])
        along = try file.array("ALNG", of: UInt8.self, count: n[1])
        edge = try file.array("EDGE", of: UInt8.self, count: n[1])
        let names = try file.text("NAME").split(separator: "\n").map(String.init)
        let table = try file.array("MUST", of: UInt32.self, count: n[6] * 5)
        guard names.count == n[6] else { throw BodyFileError("the muscle names do not fit") }
        muscles = (0..<n[6]).map { i in
            let first = table[i * 5], group = Int(first & 0xff)
            return AnatomyMuscle(name: names[i], group: group < Muscle.allCases.count ? Muscle.allCases[group] : nil,
                                 bone: first >> 8 & 0xff != 0, width: Float(bitPattern: table[i * 5 + 1]),
                                 length: Float(bitPattern: table[i * 5 + 2]),
                                 ends: SIMD2(Float(bitPattern: table[i * 5 + 3]), Float(bitPattern: table[i * 5 + 4])))
        }
        guard vertex.allSatisfy({ Int($0) < n[1] }), triangles.allSatisfy({ Int($0) < n[2] }), strap.allSatisfy({ Int($0) <= n[6] })
        else { throw BodyFileError("the drawing points outside") }
        self.file = file
    }

    /// Slope across, slope down, distance to the next groove (255 = 12 mm): `r8Unorm` with mipmaps. Unpacked on every
    /// call, so load it once, away from the main thread, and let go of the bytes when the textures are made.
    public func relief() throws -> [AnatomyPicture] {
        try (0..<3).map { i in
            let bytes = try file.planes("RLF\(i)", planes: 1, width: reliefSize, height: reliefSize)
            return AnatomyPicture(format: .grey, width: reliefSize, height: reliefSize, bytes: Data(bytes), smaller: true)
        }
    }

    /// The fibre map, `rgba8Unorm`, without mipmaps and **read texel by texel** (`texture.read`), never sampled: red is
    /// 1 + the muscle, green the way along it (0...255 for -0.2...1.2), blue and alpha the way across it as one 16-bit
    /// number (high byte first, 0...65535 for -0.25...1.25). A blend of two muscle numbers would be a third muscle.
    public func fibres() throws -> AnatomyPicture {
        let planes = try file.planes("FIBR", planes: 4, width: mapSize, height: mapSize)
        return AnatomyPicture(format: .rgba, width: mapSize, height: mapSize,
                              bytes: AnatomyContainer.interleave(planes, count: 4, channels: 4), smaller: false)
    }
}
