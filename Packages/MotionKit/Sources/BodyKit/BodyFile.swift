import Foundation

// The binary body file. docs/BODY_LAYOUT.md describes it; a compute step can bind the same bytes.

/// The sections of a body file. The raw value is the four-letter tag.
public enum BodySection: String, CaseIterable, Sendable {
    case restPosition = "RPOS", triangle = "TRIS", bone = "BONE", weight = "WGHT", zone = "ZONE", muscle = "MUSC"
    case openIndex = "OPIX", openPosition = "OPPS", restJoint = "BIND"
    case correctionTable = "CTAB", correctionIndex = "CIDX", correctionShape = "CSHP", correctionMap = "CMAP"
    case neighbourStart = "NBST", neighbour = "NBTO", faceStart = "VFST", face = "VFTR"
    case swellTable = "SWEL", swellIndex = "SWIX", swellDirection = "SWDR"
    case tautTable = "TAUT", tautIndex = "TTIX", tautStrength = "TTKS"

    /// Bytes of one element, as the shader sees it.
    public var stride: Int {
        switch self {
        case .restPosition, .openPosition: 6
        case .triangle, .bone, .weight, .zone: 6
        case .muscle: 16
        case .openIndex, .correctionIndex, .neighbour, .face, .swellIndex, .tautIndex: 2
        case .restJoint: 48
        case .correctionTable: 32
        case .correctionShape: 1
        case .correctionMap, .neighbourStart, .faceStart, .tautStrength: 4
        case .swellTable, .tautTable: 16
        case .swellDirection: 12
        }
    }
    var tag: UInt32 { rawValue.utf8.reversed().reduce(0) { $0 << 8 | UInt32($1) } }
}

public struct BodyFileError: Error, CustomStringConvertible, Sendable {
    public let description: String
    init(_ d: String) { description = d }
}

enum BodyFileLayout {
    static let magic: [UInt8] = Array("NSBD".utf8)
    static let version: UInt32 = 1
    static let headerBytes = 32
    static let entryBytes = 16
    static let alignment = 16

    static func write(_ sections: [(BodySection, Data)], kind: UInt32, vertices: Int, triangles: Int, scale: Int, distance: Float) -> Data {
        var head = Data(magic)
        func put(_ v: UInt32, into d: inout Data) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        for v in [version, kind, UInt32(vertices), UInt32(triangles), UInt32(scale), distance.bitPattern, UInt32(sections.count)] {
            put(v, into: &head)
        }
        func aligned(_ n: Int) -> Int { (n + alignment - 1) / alignment * alignment }
        var offset = aligned(headerBytes + entryBytes * sections.count), body = Data()
        let first = offset
        for (section, data) in sections {
            precondition(data.count % section.stride == 0, "\(section.rawValue) is not a whole number of elements")
            for v in [section.tag, UInt32(offset), UInt32(data.count), UInt32(section.stride)] { put(v, into: &head) }
            body.append(data)
            body.append(Data(count: aligned(data.count) - data.count))
            offset += aligned(data.count)
        }
        head.append(Data(count: first - head.count))
        return head + body
    }
}
