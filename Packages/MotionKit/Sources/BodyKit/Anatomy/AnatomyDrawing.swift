import Foundation
import MotionKit

/// Choices of the look that hang on the movement (`cameras.js`).
public enum AnatomyLook {
    /// The head lies on a pad or on the floor: the woman's knot of hair sits higher.
    public static let lyingMovements: Set<String> = [
        "db-bench-press", "incline-db-press", "reverse-crunch", "45-incline-leg-press", "calf-raises-on-the-leg-press", "hack-squat",
    ]
    /// The page's first view of each exercise (cameras.js): yaw and pitch in degrees, for ``BodyFraming``. Chosen for
    /// this look; MotionKit's own angle is the one of the plain figure.
    public static let angles: [String: SIMD2<Double>] = [
        "chest-press-machine": SIMD2(28, 10),
        "incline-chest-press-machine": SIMD2(18, 10),
        "wide-grip-lat-pulldown": SIMD2(160, 9),
        "neutral-grip-lat-pulldown": SIMD2(140, 7),
        "seated-cable-row": SIMD2(134, 12),
        "one-arm-db-row": SIMD2(230, 22),
        "chest-supported-db-row": SIMD2(125, 22),
        "db-bench-press": SIMD2(150, 28),
        "incline-db-press": SIMD2(24, 18),
        "shoulder-press-machine": SIMD2(16, 18),
        "seated-db-shoulder-press": SIMD2(16, 18),
        "assisted-pull-up": SIMD2(155, 4),
        "triceps-pushdown-bar": SIMD2(145, 6),
        "overhead-db-extension": SIMD2(30, 12),
        "triceps-rope-pushdown": SIMD2(140, 6),
        "db-biceps-curl": SIMD2(36, 9),
        "hammer-curl": SIMD2(45, 10),
        "cable-curl": SIMD2(45, 7),
        "seated-curl": SIMD2(35, 6),
        "standing-lateral-raises": SIMD2(42, 20),
        "seated-lateral-raises": SIMD2(42, 20),
        "cable-lateral-raises": SIMD2(-45, 20),
        "total-abdominal": SIMD2(22, 3),
        "cable-crunch": SIMD2(40, -4),
        "reverse-crunch": SIMD2(150, 28),
        "barbell-back-squat": SIMD2(58, 8),
        "45-incline-leg-press": SIMD2(140, 16),
        "leg-press": SIMD2(130, 19),
        "goblet-squat": SIMD2(60, 8),
        "hack-squat": SIMD2(66, 15),
        "leg-extension": SIMD2(50, 16),
        "single-leg-extension": SIMD2(55, 16),
        "seated-leg-curl": SIMD2(75, -5),
        "lying-leg-curl": SIMD2(132, 24),
        "standing-calf-raises": SIMD2(150, 4),
        "seated-calf-raises": SIMD2(128, 3),
        "calf-raises-on-the-leg-press": SIMD2(60, 10)
    ]

    /// Yaw and pitch of the first view: ``angles``, else MotionKit's. Not held inside `Movement.turn`: that range is the
    /// flat figure's, the 3D body looks right from every side.
    public static func angle(of movement: Movement) -> SIMD2<Double> {
        angles[movement.id] ?? SIMD2(movement.view.yaw, movement.view.pitch)
    }
}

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
