import Foundation

/// Moves one body on the processor. Every step is one pass over a list with no dependence inside the pass, so each can
/// become one compute kernel with the same buffers (docs/BODY_LAYOUT.md).
public struct BodyPoser: Sendable {
    public let mesh: BodyMesh
    /// Points and normals in the world after ``pose(_:hands:bar:)``. 16 bytes apart, like `float3` in a shader.
    public private(set) var positions, normals: [SIMD3<Float>]
    /// How far the skin stays away from a bar on the back, metres.
    public static let air: Float = 0.0005
    /// How wide the soft edge of the dent is, metres.
    static let give: Float = 0.012

    /// Shapes of a look with their strength now, left and right, added before the bones move (``AnatomyShapes``).
    public var shapes: [(shape: BodyGrowth, value: SIMD2<Float>)] = []
    private var shape, bent, faceNormal, pulled: [SIMD3<Float>]
    private var flat = (left: false, right: false)

    public init(_ mesh: BodyMesh) {
        self.mesh = mesh
        shape = mesh.rest; bent = mesh.rest; positions = mesh.rest
        normals = [SIMD3<Float>](repeating: .zero, count: mesh.vertexCount)
        faceNormal = [SIMD3<Float>](repeating: .zero, count: mesh.triangleCount)
        pulled = [SIMD3<Float>](repeating: .zero, count: mesh.tauts.map(\.count).max() ?? 0)
    }

    /// A bar that lies on the back: where it is seen from the side, and its radius. The bar runs along x.
    public struct BackBar: Sendable, Equatable {
        public var y, z, radius: Float
        public init(y: Float, z: Float, radius: Float) { self.y = y; self.z = z; self.radius = radius }
    }

    /// Moves the skin to a skeleton and fills ``positions`` and ``normals``.
    public mutating func pose(_ skeleton: BodySkeleton, hands: BodyHands, bar: BackBar? = nil) {
        pose(mesh.inputs(skeleton, hands: hands, bar: bar))
    }

    /// The same from the numbers a compute step gets.
    public mutating func pose(_ inputs: BodyInputs) {
        open(left: inputs.flatLeft, right: inputs.flatRight)
        correct(inputs)
        skin(inputs.matrices)
        pull()
        if let bar = inputs.bar { press(bar) }
        computeNormals()
    }

    /// The same with the lists of a look and their values, left and right for each (``BodyDress/grow(_:in:progress:)``).
    public mutating func pose(_ inputs: BodyInputs, growth: [BodyGrowth], values: [Float]) {
        precondition(values.count == growth.count * 2, "two values for every list")
        shapes = growth.enumerated().map { ($1, SIMD2(values[$0 * 2], values[$0 * 2 + 1])) }
        pose(inputs)
    }

    /// Opens the hands that lie on something, closes the others.
    private mutating func open(left: Bool, right: Bool) {
        if flat == (left, right) { return }
        flat = (left, right)
        shape = mesh.rest
        for (i, v) in mesh.openIndex.enumerated() where mesh.rest[Int(v)].x > 0 ? left : right {
            shape[Int(v)] = mesh.openPosition[i]
        }
    }

    /// The rest pose plus everything that depends on the joint angles.
    private mutating func correct(_ inputs: BodyInputs) {
        bent = shape
        let mesh = mesh, shapes = shapes
        bent.withUnsafeMutableBufferPointer { x in
            mesh.correctionIndex.withUnsafeBufferPointer { index in
                mesh.correctionShape.withUnsafeBufferPointer { shape in
                    inputs.shapes.withUnsafeBufferPointer { weight in
                        var first = 0
                        for t in mesh.corrections {
                            var a = t.shapeStart
                            for i in t.indexStart..<t.indexStart + t.count {
                                var p = x[Int(index[i])]
                                for k in first..<first + t.shapes {
                                    let offset = SIMD3<Float>(Float(shape[a]), Float(shape[a + 1]), Float(shape[a + 2]))
                                    p += offset * weight[k]
                                    a += 3
                                }
                                x[Int(index[i])] = p
                            }
                            first += t.shapes
                        }
                    }
                }
            }
            for (shape, value) in shapes where value != .zero {
                for (v, direction) in zip(shape.points, shape.directions) { x[Int(v)] += direction * (mesh.rest[Int(v)].x > 0 ? value.x : value.y) }
            }
            for (number, run) in mesh.swells.enumerated() {
                let l = inputs.swelling[number * 2], r = inputs.swelling[number * 2 + 1]
                for i in run.start..<run.start + run.count {
                    let v = Int(mesh.swellIndex[i])
                    let amount: Float = mesh.rest[v].x > 0 ? l : r
                    x[v] += mesh.swellDirection[i] * amount
                }
            }
        }
    }

    private mutating func skin(_ matrices: [Float]) {
        let mesh = mesh
        bent.withUnsafeBufferPointer { x in
            positions.withUnsafeMutableBufferPointer { out in
                matrices.withUnsafeBytes { m in
                    mesh.bones.withUnsafeBufferPointer { bone in
                        mesh.weights.withUnsafeBufferPointer { weight in
                            var w = 0
                            for v in 0..<out.count {
                                let p = x[v], h = SIMD4<Float>(p.x, p.y, p.z, 1)
                                var o = SIMD3<Float>.zero
                                for _ in 0..<BodyMesh.influences {
                                    let q = Float(weight[w]), b = Int(bone[w]) * 48
                                    w += 1
                                    if q == 0 { continue }
                                    let r0 = m.loadUnaligned(fromByteOffset: b, as: SIMD4<Float>.self)
                                    let r1 = m.loadUnaligned(fromByteOffset: b + 16, as: SIMD4<Float>.self)
                                    let r2 = m.loadUnaligned(fromByteOffset: b + 32, as: SIMD4<Float>.self)
                                    let moved = SIMD3<Float>((r0 * h).sum(), (r1 * h).sum(), (r2 * h).sum())
                                    o += moved * q
                                }
                                out[v] = o / 255
                            }
                        }
                    }
                }
            }
        }
    }

    /// Evens out the taut places: each point moves towards the middle of its neighbours, several rounds.
    private mutating func pull() {
        let mesh = mesh
        positions.withUnsafeMutableBufferPointer { p in
            pulled.withUnsafeMutableBufferPointer { o in
                for run in mesh.tauts {
                    for _ in 0..<run.kind {  // the number of rounds
                        for q in 0..<run.count {
                            let v = Int(mesh.tautIndex[run.start + q])
                            let a = Int(mesh.neighbourStart[v]), b = Int(mesh.neighbourStart[v + 1])
                            var sum = SIMD3<Float>.zero
                            for e in a..<b { sum += p[Int(mesh.neighbour[e])] }
                            let middle: SIMD3<Float> = sum / Float(b - a), way: SIMD3<Float> = middle - p[v]
                            o[q] = p[v] + way * mesh.tautStrength[run.start + q]
                        }
                        for q in 0..<run.count { p[Int(mesh.tautIndex[run.start + q])] = o[q] }
                    }
                }
            }
        }
    }

    /// A bar on the back presses the skin in: nothing of the trunk stands through it.
    private mutating func press(_ bar: BackBar) {
        let inner = bar.radius + Self.air, wide = inner + Self.give
        let mesh = mesh
        positions.withUnsafeMutableBufferPointer { p in
            for v in 0..<p.count {
                let r = mesh.rest[v]
                if r.y < 0.36 || r.z > 0 || abs(p[v].x) > 0.28 { continue }
                let dy = p[v].y - bar.y, dz = p[v].z - bar.z, d = (dy * dy + dz * dz).squareRoot()
                if d >= wide || d < 1e-5 { continue }
                let q = d / wide, t = inner + (wide - inner) * q * q * q, s = max(t, d) / d
                p[v].y = bar.y + dy * s
                p[v].z = bar.z + dz * s
            }
        }
    }

    /// Normals straight from the moved triangles: one pass over the triangles, one over the points.
    private mutating func computeNormals() {
        let mesh = mesh
        positions.withUnsafeBufferPointer { p in
            faceNormal.withUnsafeMutableBufferPointer { f in
                mesh.triangles.withUnsafeBufferPointer { t in
                    for i in 0..<f.count {
                        let a = p[Int(t[i * 3])]
                        let u = p[Int(t[i * 3 + 1])] - a, w = p[Int(t[i * 3 + 2])] - a
                        f[i] = SIMD3(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
                    }
                }
            }
        }
        faceNormal.withUnsafeBufferPointer { f in
            normals.withUnsafeMutableBufferPointer { n in
                mesh.face.withUnsafeBufferPointer { face in
                    for v in 0..<n.count {
                        var sum = SIMD3<Float>.zero
                        for e in Int(mesh.faceStart[v])..<Int(mesh.faceStart[v + 1]) { sum += f[Int(face[e])] }
                        let l = (sum * sum).sum().squareRoot()
                        n[v] = sum / (l == 0 ? 1 : l)
                    }
                }
            }
        }
    }
}
