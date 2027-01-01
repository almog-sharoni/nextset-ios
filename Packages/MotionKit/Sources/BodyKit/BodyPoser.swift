import Foundation

/// Moves one body on the processor. Every step is one pass over a list with no dependence inside the pass, so each can
/// become one compute kernel with the same buffers (docs/BODY_LAYOUT.md).
public struct BodyPoser: Sendable {
    public let mesh: BodyMesh
    /// Points and normals in the world after ``pose(_:hands:bar:)``. 16 bytes apart, like `float3` in a shader.
    public private(set) var positions, normals: [SIMD3<Float>]
    /// How far the skin stays away from a bar on the back, metres.
    public var air: Float = 0.0005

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
    @discardableResult
    public mutating func pose(_ skeleton: BodySkeleton, hands: BodyHands, bar: BackBar? = nil) -> BodyRig.Result {
        open(left: hands.flatLeft, right: hands.flatRight)
        let rig = BodyRig.pose(skeleton, rest: mesh.restJoints, hands: hands)
        correct(rig.angles)
        skin(rig.matrices)
        pull()
        if let bar { press(bar) }
        computeNormals()
        return rig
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
    private mutating func correct(_ angles: BodyRig.Angles) {
        bent = shape
        let features = BodyShape.features(angles)
        let left = BodyShape.swell(angles.left), right = BodyShape.swell(angles.right)
        let mesh = mesh
        bent.withUnsafeMutableBufferPointer { x in
            mesh.correctionIndex.withUnsafeBufferPointer { index in
                mesh.correctionShape.withUnsafeBufferPointer { shape in
                    for t in mesh.corrections {
                        let f = features[t.joint]
                        var weight = [Float](repeating: 0, count: t.shapes)
                        for i in 0..<t.shapes {
                            var s = 0.0
                            for j in 0..<f.count { s += Double(mesh.correctionMap[t.mapStart + i * f.count + j]) * f[j] }
                            let low = Double(mesh.correctionMap[t.lowStart + i]), high = Double(mesh.correctionMap[t.highStart + i])
                            weight[i] = Float(min(max(s, low), high)) / 127
                        }
                        weight.withUnsafeBufferPointer { w in
                            var a = t.shapeStart
                            for i in t.indexStart..<t.indexStart + t.count {
                                var p = x[Int(index[i])]
                                for q in w {
                                    p += q * SIMD3(Float(shape[a]), Float(shape[a + 1]), Float(shape[a + 2]))
                                    a += 3
                                }
                                x[Int(index[i])] = p
                            }
                        }
                    }
                }
            }
            for run in mesh.swells {
                let l = left[run.kind], r = right[run.kind]
                for i in run.start..<run.start + run.count {
                    let v = Int(mesh.swellIndex[i])
                    x[v] += (mesh.rest[v].x > 0 ? l : r) * mesh.swellDirection[i]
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
                                    o += q * SIMD3((r0 * h).sum(), (r1 * h).sum(), (r2 * h).sum())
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
                            o[q] = p[v] + (sum / Float(b - a) - p[v]) * mesh.tautStrength[run.start + q]
                        }
                        for q in 0..<run.count { p[Int(mesh.tautIndex[run.start + q])] = o[q] }
                    }
                }
            }
        }
    }

    /// A bar on the back presses the skin in: nothing of the trunk stands through it.
    private mutating func press(_ bar: BackBar) {
        let inner = bar.radius + air, wide = inner + 0.012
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
