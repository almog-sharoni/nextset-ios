import Foundation
import MotionKit

/// Points that move along a direction before the bones move them: a muscle belly that tightens, ribs that open.
/// `directions` are metres at a value of 1, in the rest pose. No point stands in a list twice.
public struct AnatomyShape: Sendable, Equatable {
    public var points: [UInt16]
    public var directions: [SIMD3<Float>]
}

public enum AnatomyShapes {
    /// Normals of the rest pose, from the triangles.
    static func restNormals(_ mesh: BodyMesh) -> [SIMD3<Float>] {
        var normal = [SIMD3<Float>](repeating: .zero, count: mesh.vertexCount)
        for t in 0..<mesh.triangleCount {
            let a = Int(mesh.triangles[t * 3]), b = Int(mesh.triangles[t * 3 + 1]), c = Int(mesh.triangles[t * 3 + 2])
            let u = mesh.rest[b] - mesh.rest[a], w = mesh.rest[c] - mesh.rest[a]
            let n = SIMD3<Float>(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
            normal[a] += n; normal[b] += n; normal[c] += n
        }
        return normal.map { n in let l = (n * n).sum().squareRoot(); return n / (l == 0 ? 1 : l) }
    }

    /// The working muscles grow thicker as they shorten. Made once per exercise; its value is ``bulgeValue(short:)``.
    public static func bulge(_ mesh: BodyMesh, _ drawing: AnatomyFile, main: [Muscle], helping: [Muscle], sides: [Side]) -> AnatomyShape {
        let normal = restNormals(mesh)
        var shape = AnatomyShape(points: [], directions: [])
        for v in 0..<mesh.vertexCount {
            let s = Int(drawing.strap[v]) - 1
            guard s >= 0, let group = drawing.muscles[s].group else { continue }
            let on = main.contains(group)
            guard on || helping.contains(group), sides.contains(mesh.rest[v].x >= 0 ? .left : .right) else { continue }
            let width = Double(drawing.muscles[s].width)
            let t = Double(drawing.along[v]) / 255
            let e = min(Double(drawing.edge[v]) / 255 * 0.03 / min(width * 0.45, 0.03), 1)
            let strength: Double = on ? 1 : 0.6
            let place: Double = group == .glutes ? 0.35 : group == .chest ? 0.6 : 1
            let round = pow(sin(Double.pi * t), 0.8) * e * (2 - e)
            let k = round * min(width * 0.09, 0.0068) * strength * place
            shape.points.append(UInt16(v))
            shape.directions.append(normal[v] * Float(k))
        }
        return shape
    }

    /// `short`: 0 stretched ... 1 short. Below 0 the belly is flatter than at rest.
    public static func bulgeValue(short: Double) -> Float { Float(short * 1.25 - 0.25) }

    /// The ribs that open with breath. Made once per body; its value is ``AnatomyLife/chest``.
    public static func ribs(_ mesh: BodyMesh) -> AnatomyShape {
        let normal = restNormals(mesh)
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        var shape = AnatomyShape(points: [], directions: [])
        for v in 0..<mesh.vertexCount {
            let x = abs(Double(mesh.rest[v].x)), y = Double(mesh.rest[v].y), z = Double(mesh.rest[v].z)
            if x > 0.19 || y < 0.05 || y > 0.5 || (x > 0.15 && y > 0.33) { continue }
            let upper = smooth(0.20, 0.34, y) * smooth(0.50, 0.42, y) * smooth(-0.06, 0.05, z)
            let lower = smooth(0.05, 0.12, y) * smooth(0.27, 0.18, y) * smooth(0.0, 0.06, z)
            let k = 0.0055 * upper + 0.0035 * lower
            if k <= 1e-4 { continue }
            var d = normal[v] * Float(k)
            d.y += Float(0.002 * upper)
            shape.points.append(UInt16(v))
            shape.directions.append(d)
        }
        return shape
    }

    /// The muscles whose plain swelling (``BodyShape/swelling``) is off: a working muscle swells by its own belly.
    public static func resting(main: [Muscle], helping: [Muscle]) -> [Muscle] { main + helping }
}

extension BodyInputs {
    /// The switch of the swelling for a compute step: nothing swells on the rows of these muscles (both sides).
    public mutating func restSwelling(of muscles: [Muscle], in mesh: BodyMesh) {
        for (row, run) in mesh.swells.enumerated() where muscles.contains(where: { $0.rawValue == BodyShape.swelling[run.kind].muscle }) {
            swelling[row * 2] = 0
            swelling[row * 2 + 1] = 0
        }
    }
}
