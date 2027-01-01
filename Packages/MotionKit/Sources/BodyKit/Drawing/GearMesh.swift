import Foundation
import MotionKit

/// The equipment of one exercise as triangles. The shapes are made once; every picture only moves them with one
/// ``Part`` per piece, so cables and ropes can change their length.
public struct GearMesh: Sendable {
    /// 32 bytes, two `float4` in a shader.
    public struct Vertex: Sendable, Equatable, BitwiseCopyable {
        /// Place in the piece, and which end of its length it belongs to: -1, 1, or 0 for a box.
        public var place: SIMD4<Float>
        /// Normal in the piece, and the number of the piece.
        public var normal: SIMD4<Float>
    }
    /// 64 bytes: three rows of [rotation | translation], then half the length and the kind (``kinds``).
    public struct Part: Sendable, Equatable, BitwiseCopyable { public var r0, r1, r2, more: SIMD4<Float> }

    /// The order of the colours of the pieces.
    public static let kinds: [Equipment.Kind] = [.bar, .plate, .weight, .pad, .frame, .cable, .pulley, .handle, .stack]

    public private(set) var vertices: [Vertex] = []
    public private(set) var triangles: [UInt32] = []
    public let partCount: Int

    public init(_ equipment: [Equipment]) {
        partCount = equipment.count
        for (number, part) in equipment.enumerated() {
            let n = Float(number)
            switch part.solid {
            case let .rod(_, _, r):
                let thin = r < 0.008
                turned(radius: r, edge: r, around: thin ? 8 : 20, steps: thin ? 2 : 5, n)
            case let .disc(a, b, r):
                turned(radius: r, edge: Self.edge(r, length(b - a)), around: 44, steps: 3, n)
            case let .box(_, half, round):
                box(half, round: min(round, half.x, half.y, half.z) * 0.98, steps: part.kind == .pad ? 5 : 2, n)
            }
        }
    }

    /// Where the pieces are now.
    public static func parts(_ equipment: [Equipment]) -> [Part] {
        equipment.map { part in
            let kind = Float(kinds.firstIndex(of: part.kind) ?? 0)
            switch part.solid {
            case let .rod(a, b, _): return along(a, b, half: length(b - a) / 2, kind)
            case let .disc(a, b, r): return along(a, b, half: length(b - a) / 2 - edge(r, length(b - a)), kind)
            case let .box(f, _, _):
                // A few foot plates have a mirrored frame; a box is the same on both sides, so it is turned back.
                let side: V3 = dot(RigMath.cross(f.side, f.up), f.front) < 0 ? -f.side : f.side
                return Part(side, f.up, f.front, f.origin, half: 0, kind)
            }
        }
    }

    /// How round the rim of a plate is.
    private static func edge(_ radius: Double, _ height: Double) -> Double { min(height * 0.28, radius * 0.12, 0.006) }

    private static func along(_ a: V3, _ b: V3, half: Double, _ kind: Float) -> Part {
        let f = Frame(origin: (a + b) / 2, along: b - a, front: abs(b.z - a.z) > 0.9 * length(b - a) ? V3(0, 1, 0) : V3(0, 0, 1))
        return Part(f.side, f.up, f.front, f.origin, half: max(half, 0), kind)
    }

    /// A rod with round ends (`edge` = radius) or a disc with a soft rim, around y. The ends lie at 0 and are moved apart
    /// by the length of the part.
    private mutating func turned(radius: Double, edge e: Double, around: Int, steps: Int, _ number: Float) {
        var line: [(r: Double, y: Double, nr: Double, ny: Double, end: Float)] = []
        func half(_ sign: Double) -> [(r: Double, y: Double, nr: Double, ny: Double, end: Float)] {
            var out: [(r: Double, y: Double, nr: Double, ny: Double, end: Float)] = []
            if radius - e > 1e-6 { out.append((0, e * sign, 0, sign, Float(sign))) }
            for i in 0...steps {
                let t = Double(i) / Double(steps) * .pi / 2, s = sin(t), c = cos(t)
                out.append((radius - e + e * s, e * c * sign, s, c * sign, Float(sign)))
            }
            return out
        }
        line = half(-1) + half(1).reversed()
        let first = UInt32(vertices.count), row = UInt32(around + 1)
        for p in line {
            for i in 0...around {
                let t = Double(i) / Double(around) * 2 * .pi, c = cos(t), s = sin(t)
                vertices.append(Vertex(place: SIMD4(Float(p.r * c), Float(p.y), Float(p.r * s), p.end),
                                       normal: SIMD4(Float(p.nr * c), Float(p.ny), Float(p.nr * s), number)))
            }
        }
        grid(first, rows: UInt32(line.count), columns: row)
    }

    /// A box with round edges: a ball cut into eight and pulled apart.
    private mutating func box(_ half: V3, round r: Double, steps: Int, _ number: Float) {
        let first = UInt32(vertices.count), n = steps + 1, inner: V3 = half - V3(r, r, r)
        for row in 0..<2 * n {
            let top = row >= n, t = Double(top ? row - n : row - steps) / Double(steps) * .pi / 2
            for column in 0...4 * n {
                let k = column % (4 * n), quarter = k / n
                let a = (Double(quarter) + Double(k % n) / Double(steps)) * .pi / 2
                let d = V3(cos(t) * cos(a), sin(t), cos(t) * sin(a))
                let corner = V3(quarter == 0 || quarter == 3 ? inner.x : -inner.x, top ? inner.y : -inner.y, quarter < 2 ? inner.z : -inner.z)
                let p: V3 = corner + d * r
                vertices.append(Vertex(place: SIMD4(Float(p.x), Float(p.y), Float(p.z), 0), normal: SIMD4(Float(d.x), Float(d.y), Float(d.z), number)))
            }
        }
        let wide = UInt32(4 * n + 1), q = UInt32(n)
        grid(first, rows: UInt32(2 * n), columns: wide)
        // The lids: one point of every corner.
        let last = first + wide * UInt32(2 * n - 1)
        triangles += [last, last + 2 * q, last + q, last, last + 3 * q, last + 2 * q]
        triangles += [first, first + q, first + 2 * q, first, first + 2 * q, first + 3 * q]
    }

    private mutating func grid(_ first: UInt32, rows: UInt32, columns: UInt32) {
        for y in 0..<rows - 1 {
            for x in 0..<columns - 1 {
                let a = first + y * columns + x, b = a + 1, c = a + columns, d = c + 1
                triangles += [a, c, b, b, c, d]
            }
        }
    }
}

extension GearMesh.Part {
    init(_ x: V3, _ y: V3, _ z: V3, _ o: V3, half: Double, _ kind: Float) {
        r0 = SIMD4(Float(x.x), Float(y.x), Float(z.x), Float(o.x))
        r1 = SIMD4(Float(x.y), Float(y.y), Float(z.y), Float(o.y))
        r2 = SIMD4(Float(x.z), Float(y.z), Float(z.z), Float(o.z))
        more = SIMD4(Float(half), kind, 0, 0)
    }
}
