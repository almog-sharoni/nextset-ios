import Foundation

/// The head of the Anatomy look (`head-man.nshead`): a mesh of its own with hair, open eyes and a closed mouth. Every
/// point hangs on a triangle of the body: place in the triangle plus an offset in the frame of the triangle. At the
/// neck it runs out into the skin; below ``seam`` the body's own head is not drawn (``AnatomyDrawing``).
public struct AnatomyHead: Sendable {
    /// One point as the vertex function gets it: 80 bytes (`AnatomyHeadCorner` in the Metal draft).
    public struct Corner: Sendable {
        /// Shares of the three points of the body; offset in metres; normal and direction of the picture, both in the
        /// frame of the triangle. The fourth numbers are 0.
        public var share, offset, normal, tangent: SIMD4<Float>
        /// The three points of the body.
        public var at: SIMD4<UInt16>
        public var uv: SIMD2<UInt16>
        /// Signed distance into the hair (128 = on its edge) and how much of the head's own picture counts (0 at the neck).
        public var hair, own: UInt8
        var empty: UInt16 = 0
    }

    public let kind: BodyMesh.Kind
    /// All points, the knot of hair low on the neck.
    public let corners: [Corner]
    /// The same run of points with the knot higher, for a head that lies on something (``AnatomyLook/lyingMovements``):
    /// they replace `corners[knotStart..<knotStart + raisedKnot.count]`. Empty when there is no knot.
    public let knotStart: Int
    public let raisedKnot: [Corner]
    public let triangles: [UInt16]
    /// Height in the rest pose, metres, where the head takes over from the body.
    public let seam: Double
    public let mapWidth, mapHeight: Int
    private let file: AnatomyContainer

    public init(contentsOf url: URL, body: BodyMesh) throws { try self.init(data: Data(contentsOf: url), body: body) }

    public init(data: Data, body: BodyMesh) throws {
        let file = try AnatomyContainer(data, magic: "NSHD")
        let h = file.numbers.map(Int.init)
        guard let kind = BodyMesh.Kind(rawValue: file.numbers[0]), h[1] > 0, h[1] <= 65536, h[2] > 0, h[2] <= 1 << 18,
              h[4] > 0, h[6] > 0, h[6] <= 4096, h[7] > 0, h[7] <= 4096
        else { throw BodyFileError("impossible sizes") }
        guard kind == body.kind, h[3] == body.triangleCount else { throw BodyFileError("the head is of another body") }
        self.kind = kind; mapWidth = h[6]; mapHeight = h[7]
        // The seam is written as a float; the reference counts with 0.575.
        seam = (Double(Float(bitPattern: file.numbers[5])) * 1e6).rounded() / 1e6
        let n = h[1], perMetre = Float(h[4])
        let tri = try file.array("TRI_", of: UInt16.self, count: n)
        let bary = try file.array("BARY", of: UInt8.self, count: n * 2)
        let offset = try file.array("OFFS", of: Int16.self, count: n * 3)
        let normal = try file.array("NORM", of: Int16.self, count: n * 2)
        let tangent = try file.array("TANG", of: Int8.self, count: n * 2)
        let uv = try file.array("UVCO", of: UInt16.self, count: n * 2)
        let zone = try file.array("ZONE", of: UInt8.self, count: n)
        let own = try file.array("OWN_", of: UInt8.self, count: n)
        triangles = try file.array("INDX", of: UInt16.self, count: h[2] * 3)
        guard triangles.allSatisfy({ Int($0) < n }), tri.allSatisfy({ Int($0) < body.triangleCount }) else {
            throw BodyFileError("the head points outside")
        }
        // A unit direction from two numbers (octahedron).
        func unit(_ x: Double, _ y: Double) -> SIMD4<Float> {
            var x = x, y = y
            let z = 1 - abs(x) - abs(y)
            if z < 0 { (x, y) = ((1 - abs(y)) * (x >= 0 ? 1 : -1), (1 - abs(x)) * (y >= 0 ? 1 : -1)) }
            var l = (x * x + y * y + z * z).squareRoot()
            if l == 0 { l = 1 }
            return SIMD4(Float(x / l), Float(y / l), Float(z / l), 0)
        }
        let places = (0..<n).map { i in
            let t = Int(tri[i]) * 3
            let u = Double(bary[i * 2]) / 255, w = Double(bary[i * 2 + 1]) / 255
            let o = SIMD3(Float(offset[i * 3]), Float(offset[i * 3 + 1]), Float(offset[i * 3 + 2])) / perMetre
            return Corner(share: SIMD4(Float(1 - u - w), Float(u), Float(w), 0), offset: SIMD4(o, 0),
                          normal: unit(Double(normal[i * 2]) / 32767, Double(normal[i * 2 + 1]) / 32767),
                          tangent: unit(Double(tangent[i * 2]) / 127, Double(tangent[i * 2 + 1]) / 127),
                          at: SIMD4(body.triangles[t], body.triangles[t + 1], body.triangles[t + 2], 0),
                          uv: SIMD2(uv[i * 2], uv[i * 2 + 1]), hair: zone[i], own: own[i])
        }
        corners = places
        let start = h[8], m = h[9]
        guard start >= 0, m >= 0, start + m <= n else { throw BodyFileError("the knot is outside") }
        knotStart = start
        if m == 0 {
            raisedKnot = []
        } else {
            let upOffset = try file.array("UPOF", of: Int16.self, count: m * 3)
            let upNormal = try file.array("UPNO", of: Int16.self, count: m * 2)
            let upTangent = try file.array("UPTA", of: Int8.self, count: m * 2)
            raisedKnot = (0..<m).map { i in
                var c = places[start + i]
                let o = SIMD3(Float(upOffset[i * 3]), Float(upOffset[i * 3 + 1]), Float(upOffset[i * 3 + 2])) / 200_000
                c.offset = SIMD4(o, 0)
                c.normal = unit(Double(upNormal[i * 2]) / 32767, Double(upNormal[i * 2 + 1]) / 32767)
                c.tangent = unit(Double(upTangent[i * 2]) / 127, Double(upTangent[i * 2 + 1]) / 127)
                return c
            }
        }
        self.file = file
    }

    /// The points as they are for an exercise: with the knot up when the head lies on something.
    public func corners(knotUp: Bool) -> [Corner] {
        guard knotUp, !raisedKnot.isEmpty else { return corners }
        var out = corners
        out.replaceSubrange(knotStart..<knotStart + raisedKnot.count, with: raisedKnot)
        return out
    }

    /// The picture of the head, `rgba8Unorm` with mipmaps: red and green are slopes, blue is the hollows (and the iris).
    public func map() throws -> BodyLookPicture {
        let planes = try file.planes("PMAP", planes: 3, width: mapWidth, height: mapHeight)
        return BodyLookPicture(format: .rgba, width: mapWidth, height: mapHeight,
                              bytes: AnatomyContainer.interleave(planes, count: 3, channels: 4), smaller: true)
    }

    /// The points of the head for moved points and normals of the body (``BodyPoser``): what the vertex function does,
    /// on the processor. `sides` is the direction in which the picture runs.
    public func pose(positions: [SIMD3<Float>], normals: [SIMD3<Float>], knotUp: Bool = false) -> (positions: [SIMD3<Float>], normals: [SIMD3<Float>], sides: [SIMD3<Float>]) {
        let corners = corners(knotUp: knotUp)
        var p = [SIMD3<Float>](repeating: .zero, count: corners.count), q = p, s = p
        func norm(_ v: SIMD3<Float>) -> SIMD3<Float> { let l = (v * v).sum().squareRoot(); return v / (l == 0 ? 1 : l) }
        for (i, c) in corners.enumerated() {
            let a = Int(c.at.x), b = Int(c.at.y), d = Int(c.at.z), u = c.share.x, v = c.share.y, w = c.share.z
            let nA = normals[a] * u, nB = normals[b] * v, nC = normals[d] * w
            let n = norm(nA + nB + nC)
            var t = positions[b] - positions[a]
            t -= n * (t * n).sum()
            t = norm(t)
            let side = SIMD3<Float>(n.y * t.z - n.z * t.y, n.z * t.x - n.x * t.z, n.x * t.y - n.y * t.x)
            func turned(_ k: SIMD4<Float>) -> SIMD3<Float> {
                let x = t * k.x, y = side * k.y, z = n * k.z
                return x + y + z
            }
            let pA = positions[a] * u, pB = positions[b] * v, pC = positions[d] * w
            let base = pA + pB + pC
            p[i] = base + turned(c.offset)
            q[i] = turned(c.normal)
            s[i] = turned(c.tangent)
        }
        return (p, q, s)
    }
}
