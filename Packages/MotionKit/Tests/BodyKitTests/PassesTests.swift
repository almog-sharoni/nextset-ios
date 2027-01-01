import BodyKit
import Foundation
import MotionKit
import Testing

/// docs/BODY_LAYOUT.md taken at its word: the passes of a compute step, reading only the bytes of the file at the
/// offsets of its sections, ``BodyInputs`` and the working buffers. The threads of a dispatch run in a mixed order, and
/// two that write the same place, or one that reads what another of the same dispatch wrote, would be found.
private struct Passes {
    let data: [UInt8], at: [BodySection: Int], v: Int, t: Int, unit: Float
    var shape, bent, position, normal, pulled, faceNormal: [SIMD3<Float>]
    final class Count { var value = 0 }
    /// Places written twice in one dispatch.
    let clash = Count()

    init(_ mesh: BodyMesh) {
        data = [UInt8](mesh.data); at = mesh.ranges.mapValues(\.lowerBound); v = mesh.vertexCount; t = mesh.triangleCount; unit = mesh.scale
        let none = [SIMD3<Float>](repeating: .zero, count: mesh.vertexCount)
        shape = none; bent = none; position = none; normal = none; pulled = none
        faceNormal = .init(repeating: .zero, count: mesh.triangleCount)
    }

    var openCount = 0

    private func u8(_ s: BodySection, _ i: Int) -> Int { Int(data[at[s]! + i]) }
    private func get<T: BitwiseCopyable>(_ s: BodySection, _ i: Int, _: T.Type) -> T {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at[s]! + i * MemoryLayout<T>.size, as: T.self) }
    }
    private func u16(_ s: BodySection, _ i: Int) -> Int { Int(get(s, i, UInt16.self)) }
    private func u32(_ s: BodySection, _ i: Int) -> Int { Int(get(s, i, UInt32.self)) }
    private func f32(_ s: BodySection, _ i: Int) -> Float { get(s, i, Float.self) }
    private func short3(_ s: BodySection, _ i: Int) -> SIMD3<Float> {
        SIMD3(Float(get(s, i * 3, Int16.self)), Float(get(s, i * 3 + 1, Int16.self)), Float(get(s, i * 3 + 2, Int16.self)))
    }
    private func rest(_ i: Int) -> SIMD3<Float> { short3(.restPosition, i) / unit }
    private static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// One dispatch: `thread` reads the buffers as they were before it and names the place it writes. Returns the writes.
    private func dispatch(_ n: Int, _ thread: (Int) -> (Int, SIMD3<Float>)?) -> [(Int, SIMD3<Float>)] {
        var written = Set<Int>(), out: [(Int, SIMD3<Float>)] = []
        let stride = 7919  // a prime: every thread once, far from its neighbours
        for i in 0..<n {
            guard let w = thread(n % stride == 0 ? n - 1 - i : i * stride % n) else { continue }
            if !written.insert(w.0).inserted { clash.value += 1 }
            out.append(w)
        }
        return out
    }

    mutating func run(_ inputs: BodyInputs, tables: (corrections: Int, swellings: Int, tauts: Int), air: Float) {
        // 0 and 1
        for (i, p) in dispatch(v, { ($0, rest($0)) }) { shape[i] = p }
        let hands = dispatch(openCount) { i in
            let p = u16(.openIndex, i)
            return (rest(p).x > 0 ? inputs.flatLeft : inputs.flatRight) ? (p, short3(.openPosition, i) / unit) : nil
        }
        for (i, p) in hands { shape[i] = p }
        bent = shape
        // 2
        var first = 0
        for c in 0..<tables.corrections {
            let f = (0..<8).map { u32(.correctionTable, c * 8 + $0) }, k = f[1]
            let out = dispatch(f[2]) { i in
                let p = u16(.correctionIndex, f[3] + i)
                var sum = bent[p]
                for j in 0..<k {
                    let a = f[4] + (i * k + j) * 3
                    func c8(_ o: Int) -> Float { Float(Int8(bitPattern: data[at[.correctionShape]! + o])) }
                    sum += inputs.shapes[first + j] * SIMD3(c8(a), c8(a + 1), c8(a + 2))
                }
                return (p, sum)
            }
            for (i, p) in out { bent[i] = p }
            first += k
        }
        // 3
        for s in 0..<tables.swellings {
            let start = u32(.swellTable, s * 4 + 1)
            let out = dispatch(u32(.swellTable, s * 4 + 2)) { i in
                let p = u16(.swellIndex, start + i), d = (start + i) * 3
                let q = rest(p).x > 0 ? inputs.swelling[s * 2] : inputs.swelling[s * 2 + 1]
                return (p, bent[p] + q * SIMD3(f32(.swellDirection, d), f32(.swellDirection, d + 1), f32(.swellDirection, d + 2)))
            }
            for (i, p) in out { bent[i] = p }
        }
        // 4
        let skinned = dispatch(v) { i in
            var sum = SIMD3<Float>.zero
            let p = SIMD4<Float>(bent[i], 1)
            for j in 0..<6 {
                let m = u8(.bone, i * 6 + j) * 12
                func row(_ r: Int) -> Float { (SIMD4<Float>(inputs.matrices[(m + r * 4)..<(m + r * 4 + 4)]) * p).sum() }
                sum += Float(u8(.weight, i * 6 + j)) * SIMD3(row(0), row(1), row(2))
            }
            return (i, sum / 255)
        }
        for (i, p) in skinned { position[i] = p }
        // 5
        for s in 0..<tables.tauts {
            let start = u32(.tautTable, s * 4 + 1), count = u32(.tautTable, s * 4 + 2)
            for _ in 0..<u32(.tautTable, s * 4) {
                let even = dispatch(count) { q in
                    let p = u16(.tautIndex, start + q), a = u32(.neighbourStart, p), b = u32(.neighbourStart, p + 1)
                    let sum = (a..<b).reduce(SIMD3<Float>.zero) { $0 + position[u16(.neighbour, $1)] }
                    return (q, position[p] + (sum / Float(b - a) - position[p]) * f32(.tautStrength, start + q))
                }
                for (i, p) in even { pulled[i] = p }
                for (i, p) in dispatch(count, { (u16(.tautIndex, start + $0), pulled[$0]) }) { position[i] = p }
            }
        }
        // 6
        if let bar = inputs.bar {
            let inner = bar.radius + air, wide = inner + 0.012
            let out = dispatch(v) { i in
                let r = rest(i)
                var p = position[i]
                if r.y < 0.36 || r.z > 0 || abs(p.x) > 0.28 { return nil }
                let dy = p.y - bar.y, dz = p.z - bar.z, d = (dy * dy + dz * dz).squareRoot()
                if d >= wide || d < 1e-5 { return nil }
                let q = d / wide, s = max(inner + (wide - inner) * q * q * q, d) / d
                p.y = bar.y + dy * s; p.z = bar.z + dz * s
                return (i, p)
            }
            for (i, p) in out { position[i] = p }
        }
        // 7 and 8
        let faces = dispatch(t) { i in
            let a = position[u16(.triangle, i * 3)]
            return (i, Self.cross(position[u16(.triangle, i * 3 + 1)] - a, position[u16(.triangle, i * 3 + 2)] - a))
        }
        for (i, n) in faces { faceNormal[i] = n }
        let normals = dispatch(v) { i in
            let sum = (u32(.faceStart, i)..<u32(.faceStart, i + 1)).reduce(SIMD3<Float>.zero) { $0 + faceNormal[u16(.face, $1)] }
            let l = (sum * sum).sum().squareRoot()
            return (i, l == 0 ? .zero : sum / l)
        }
        for (i, n) in normals { normal[i] = n }
    }
}

@Test(arguments: [BodyMesh.Kind.man, .woman])
func aComputeStepCanWorkFromTheFile(_ kind: BodyMesh.Kind) throws {
    let mesh = try Golden.mesh(kind)
    var passes = Passes(mesh)
    func count(_ s: BodySection) -> Int { mesh.ranges[s]!.count / s.stride }
    passes.openCount = count(.openIndex)
    // A bar on the back (squat), flat hands (goblet squat), one side alone (row), a deep elbow (curl).
    var bars = 0, flats = 0
    for movement in Movement.all where ["barbell-back-squat", "goblet-squat", "one-arm-db-row", "db-biceps-curl", "cable-crunch"].contains(movement.id) {
        var stage = BodyStage(movement, body: mesh)
        for u in [0.0, 0.37, 1] {
            let inputs = stage.inputs(atProgress: u).body
            bars += inputs.bar == nil ? 0 : 1
            flats += inputs.flatLeft || inputs.flatRight ? 1 : 0
            _ = stage.pose(atProgress: u)
            passes.run(inputs, tables: (count(.correctionTable), count(.swellTable), count(.tautTable)), air: stage.poser.air)
            var away: Float = 0, turned: Float = 0
            for v in 0..<mesh.vertexCount {
                let d = passes.position[v] - stage.poser.positions[v], n = passes.normal[v] - stage.poser.normals[v]
                away = max(away, (d * d).sum().squareRoot()); turned = max(turned, (n * n).sum().squareRoot())
            }
            #expect(away < 1e-6 && turned < 1e-4, "\(movement.id) \(u): \(away) m, normals \(turned)")
        }
    }
    #expect(passes.clash.value == 0)
    #expect(bars > 0 && flats > 0, "the pictures use every pass")
}
