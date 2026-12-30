import Foundation

/// A 3D point or direction in metres. The world is right-handed:
/// **+X = the lifter's left, +Y = up, +Z = the way the lifter faces.** The floor is y = 0.
public typealias V3 = SIMD3<Double>
/// A 2D point. In a viewport: x right, y down, points.
public typealias V2 = SIMD2<Double>

public func dot(_ a: V3, _ b: V3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
public func dot(_ a: V2, _ b: V2) -> Double { a.x * b.x + a.y * b.y }
public func cross(_ a: V3, _ b: V3) -> V3 {
    V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
public func length(_ a: V3) -> Double { dot(a, a).squareRoot() }
public func length(_ a: V2) -> Double { dot(a, a).squareRoot() }
public func normalize(_ a: V3) -> V3 { let l = length(a); return l > 1e-12 ? a / l : V3(0, 1, 0) }
public func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
public func mix(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
public func clamp(_ x: Double, _ lo: Double, _ hi: Double) -> Double { min(max(x, lo), hi) }
public func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = clamp((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
}
public func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
public func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
/// The angle between two directions, in degrees (0...180).
public func angle(_ a: V3, _ b: V3) -> Double { degrees(atan2(length(cross(a, b)), dot(a, b))) }
/// The part of `v` at right angles to the unit direction `n`, as a unit vector.
public func perpendicular(_ v: V3, to n: V3, fallback: V3 = V3(0, 0, 1)) -> V3 {
    let p = v - n * dot(v, n)
    if length(p) > 1e-6 { return normalize(p) }
    let q = fallback - n * dot(fallback, n)
    return length(q) > 1e-6 ? normalize(q) : normalize(cross(n, V3(1, 0, 0)))
}
/// Rotates `v` around the unit axis `k` (right-hand rule).
public func rotate(_ v: V3, around k: V3, degrees d: Double) -> V3 {
    let c = cos(radians(d)), s = sin(radians(d))
    return v * c + cross(k, v) * s + k * (dot(k, v) * (1 - c))
}

/// A position plus three unit axes. For bones: `up` runs along the bone from its near to its far
/// joint, `front` is the anatomical front, `side = up × front`.
public struct Frame: Sendable, Equatable {
    public var origin: V3
    public var side: V3
    public var up: V3
    public var front: V3

    public init(origin: V3 = .zero, side: V3 = V3(1, 0, 0), up: V3 = V3(0, 1, 0), front: V3 = V3(0, 0, 1)) {
        self.origin = origin; self.side = side; self.up = up; self.front = front
    }
    /// A frame that points `along`, turned so that its front is as close as possible to `front`.
    public init(origin: V3, along: V3, front: V3) {
        let u = normalize(along)
        let f = perpendicular(front, to: u)
        self.init(origin: origin, side: cross(u, f), up: u, front: f)
    }
    /// Local coordinates (side, up, front) to a world point.
    public func point(_ local: V3) -> V3 { origin + direction(local) }
    public func direction(_ local: V3) -> V3 { side * local.x + up * local.y + front * local.z }
    public func local(_ world: V3) -> V3 {
        let d = world - origin
        return V3(dot(d, side), dot(d, up), dot(d, front))
    }
    /// Leans the frame: `pitch` tips it towards its front, `yaw` turns it to its left, `roll` tips it to its left.
    public func turned(pitch: Double = 0, yaw: Double = 0, roll: Double = 0) -> Frame {
        var f = self
        func spin(_ k: V3, _ d: Double) {
            guard d != 0 else { return }
            f.side = rotate(f.side, around: k, degrees: d)
            f.up = rotate(f.up, around: k, degrees: d)
            f.front = rotate(f.front, around: k, degrees: d)
        }
        spin(f.up, yaw); spin(f.side, pitch); spin(f.front, -roll)
        return f
    }
    public func moved(_ local: V3) -> Frame { var f = self; f.origin = point(local); return f }
}
