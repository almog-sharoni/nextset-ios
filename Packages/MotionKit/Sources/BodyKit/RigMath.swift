import Foundation

// Small rotation and quaternion helpers of the rig, in Double. They are kept apart from MotionKit's because the
// fallbacks differ, and the points have to come out the same as in the reference.

/// A 3x3 matrix, row by row.
struct Mat3: Sendable {
    var r0, r1, r2: SIMD3<Double>
    init(rows r0: SIMD3<Double>, _ r1: SIMD3<Double>, _ r2: SIMD3<Double>) { self.r0 = r0; self.r1 = r1; self.r2 = r2 }
    init(columns a: SIMD3<Double>, _ b: SIMD3<Double>, _ c: SIMD3<Double>) {
        self.init(rows: SIMD3(a.x, b.x, c.x), SIMD3(a.y, b.y, c.y), SIMD3(a.z, b.z, c.z))
    }
    static let identity = Mat3(rows: SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1))

    var transposed: Mat3 { Mat3(columns: r0, r1, r2) }
    var column0: SIMD3<Double> { SIMD3(r0.x, r1.x, r2.x) }
    var column1: SIMD3<Double> { SIMD3(r0.y, r1.y, r2.y) }
    var column2: SIMD3<Double> { SIMD3(r0.z, r1.z, r2.z) }

    static func * (m: Mat3, v: SIMD3<Double>) -> SIMD3<Double> { SIMD3(dot(m.r0, v), dot(m.r1, v), dot(m.r2, v)) }
    static func * (a: Mat3, b: Mat3) -> Mat3 {
        let t = b.transposed
        return Mat3(rows: t * a.r0, t * a.r1, t * a.r2)
    }
}

enum RigMath {
    static func length(_ a: SIMD3<Double>) -> Double { dot(a, a).squareRoot() }
    static func norm(_ a: SIMD3<Double>) -> SIMD3<Double> { let l = length(a); return a / (l == 0 ? 1 : l) }
    static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }
    /// The part of `v` at right angles to the unit vector `n`, as a unit vector.
    static func perp(_ v: SIMD3<Double>, _ n: SIMD3<Double>) -> SIMD3<Double> { norm(v - n * dot(v, n)) }
    static func clamp(_ x: Double, _ a: Double, _ b: Double) -> Double { min(max(x, a), b) }

    /// Rotation with the columns (side, up, front) of a MotionKit frame.
    static func frame(up: SIMD3<Double>, front: SIMD3<Double>) -> Mat3 {
        let u = norm(up), f = perp(front, u)
        return Mat3(columns: cross(u, f), u, f)
    }

    /// Quaternion (x, y, z, w) of a rotation.
    static func quaternion(_ m: Mat3) -> SIMD4<Double> {
        let t = m.r0.x + m.r1.y + m.r2.z
        if t > 0 {
            let s = (t + 1).squareRoot() * 2
            return SIMD4<Double>((m.r2.y - m.r1.z) / s, (m.r0.z - m.r2.x) / s, (m.r1.x - m.r0.y) / s, s / 4)
        } else if m.r0.x > m.r1.y && m.r0.x > m.r2.z {
            let s = (1 + m.r0.x - m.r1.y - m.r2.z).squareRoot() * 2
            return SIMD4<Double>(s / 4, (m.r0.y + m.r1.x) / s, (m.r0.z + m.r2.x) / s, (m.r2.y - m.r1.z) / s)
        } else if m.r1.y > m.r2.z {
            let s = (1 + m.r1.y - m.r0.x - m.r2.z).squareRoot() * 2
            return SIMD4<Double>((m.r0.y + m.r1.x) / s, s / 4, (m.r1.z + m.r2.y) / s, (m.r0.z - m.r2.x) / s)
        }
        let s = (1 + m.r2.z - m.r0.x - m.r1.y).squareRoot() * 2
        return SIMD4<Double>((m.r0.z + m.r2.x) / s, (m.r1.z + m.r2.y) / s, s / 4, (m.r1.x - m.r0.y) / s)
    }

    static func matrix(_ q: SIMD4<Double>) -> Mat3 {
        let x = q.x, y = q.y, z = q.z, w = q.w
        // Number by number with a type: the compiler for iOS gives up on long ones.
        let xx: Double = 1 - 2 * (y * y + z * z), xy: Double = 2 * (x * y - z * w), xz: Double = 2 * (x * z + y * w)
        let yx: Double = 2 * (x * y + z * w), yy: Double = 1 - 2 * (x * x + z * z), yz: Double = 2 * (y * z - x * w)
        let zx: Double = 2 * (x * z - y * w), zy: Double = 2 * (y * z + x * w), zz: Double = 1 - 2 * (x * x + y * y)
        return Mat3(rows: SIMD3<Double>(xx, xy, xz), SIMD3<Double>(yx, yy, yz), SIMD3<Double>(zx, zy, zz))
    }

    static func slerp(_ a: SIMD4<Double>, _ b: SIMD4<Double>, _ t: Double) -> SIMD4<Double> {
        var c = dot(a, b), s = 1.0
        if c < 0 { c = -c; s = -1 }
        var p = 1 - t, q = t
        if c < 0.9995 {
            let o = acos(c), n = sin(o)
            p = sin(p * o) / n; q = sin(t * o) / n
        }
        let r = a * p + b * (q * s)
        return r / dot(r, r).squareRoot()
    }

    /// The turn halfway (or at share `t`) between two rotations.
    static func between(_ a: Mat3, _ b: Mat3, _ t: Double = 0.5) -> Mat3 { matrix(slerp(quaternion(a), quaternion(b), t)) }

    static func axisAngle(_ k: SIMD3<Double>, _ a: Double) -> Mat3 {
        let c = cos(a), s = sin(a), d = 1 - c, x = k.x, y = k.y, z = k.z
        let xx: Double = c + x * x * d, xy: Double = x * y * d - z * s, xz: Double = x * z * d + y * s
        let yx: Double = y * x * d + z * s, yy: Double = c + y * y * d, yz: Double = y * z * d - x * s
        let zx: Double = z * x * d - y * s, zy: Double = z * y * d + x * s, zz: Double = c + z * z * d
        return Mat3(rows: SIMD3<Double>(xx, xy, xz), SIMD3<Double>(yx, yy, yz), SIMD3<Double>(zx, zy, zz))
    }

    /// The shortest turn that carries the unit vector `a` to `b`.
    static func shortest(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Mat3 {
        let k = cross(a, b), s = length(k), c = dot(a, b)
        return s < 1e-7 ? .identity : axisAngle(k / s, atan2(s, c))
    }
}

func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
func dot(_ a: SIMD4<Double>, _ b: SIMD4<Double>) -> Double { a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w }
