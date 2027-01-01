import Foundation

/// What is drawn for one body, fixed for all exercises: one list of triangles over the unrolled body (without its head)
/// and the head. A corner number below `corners.count` is ``corners``, the others are the head's points.
public struct AnatomyDrawing: Sendable {
    /// One drawn point of the body: 16 bytes (`AnatomyCorner` in the Metal draft).
    public struct Corner: Sendable, Equatable {
        /// shorts, top, hair, sock: signed distance, 128 = on the border.
        public var zoneA: SIMD4<UInt8>
        /// sole, shoe, 255 where the face or hair is, how far the skin calms down towards the seam of the head.
        public var zoneB: SIMD4<UInt8>
        /// Place in the relief and fibre maps, 0...65535.
        public var uv: SIMD2<UInt16>
        /// The point of the body whose place and normal it has.
        public var point: UInt16
        /// 1 on the right side of the body, 0 on the left.
        public var right: UInt16
    }

    public let corners: [Corner]
    public let triangles: [UInt32]
    /// How many of ``triangles`` (numbers, not triples) are the body; the head's follow.
    public let bodyIndexCount: Int

    public init(body: BodyMesh, file: AnatomyFile, head: AnatomyHead) throws {
        guard body.kind == file.kind, head.kind == file.kind, body.vertexCount == file.bodyPoints else {
            throw BodyFileError("body, drawing and head do not belong together")
        }
        let seam = head.seam
        corners = file.vertex.indices.map { i in
            let v = Int(file.vertex[i]), rest = body.rest[v], z = v * BodyMesh.zoneCount
            let y = Double(rest.y), face = (y > 0.612 && Double(rest.z) > 0.03) || y > 0.67 || body.zones[z + 2] > 100
            let calm = min(max((y - seam + 0.03) / 0.03, 0), 1)
            return Corner(zoneA: SIMD4(body.zones[z], body.zones[z + 1], body.zones[z + 2], body.zones[z + 3]),
                          zoneB: SIMD4(body.zones[z + 4], body.zones[z + 5], face ? 255 : 0, UInt8(255 * calm)),
                          uv: SIMD2(file.uv[i * 2], file.uv[i * 2 + 1]), point: file.vertex[i], right: rest.x < 0 ? 1 : 0)
        }
        var list: [UInt32] = []
        for t in stride(from: 0, to: file.triangles.count, by: 3) {
            let three = file.triangles[t..<t + 3]
            if three.contains(where: { Double(body.rest[Int(file.vertex[Int($0)])].y) < seam }) { list += three.map { UInt32($0) } }
        }
        bodyIndexCount = list.count
        let first = UInt32(file.vertex.count)
        list += head.triangles.map { first + UInt32($0) }
        triangles = list
    }
}
