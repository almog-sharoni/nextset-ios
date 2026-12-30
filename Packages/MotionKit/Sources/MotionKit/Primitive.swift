import Foundation

/// What a shape means. The app maps roles to colours (light, dark, plate colour, high contrast).
public enum FillRole: String, CaseIterable, Sendable {
    case body, bodyShade, workingMusclePrimary, workingMuscleSecondary, equipment, floor
    /// Lighter or darker planes of the equipment (pad tops, plate faces).
    case equipmentShade
    /// The colour of the background: a thin gap around a limb that crosses the body.
    case gap
    /// Outlines and the motion path.
    case line
    /// Shorts, shoes and hair.
    case cloth
    /// Dumbbells and their lighter faces: darker than a bench or a machine, so the weight in the hand never melts into them.
    case handWeight, handWeightShade
}

/// A 2D path in viewport points. Maps one to one to a SwiftUI `Path` and to SVG path data. Fill rule: non-zero.
public struct VectorPath: Sendable, Equatable {
    public enum Element: Sendable, Equatable {
        case move(V2), line(V2), quad(V2, control: V2), cubic(V2, V2, V2), close
    }
    public var elements: [Element]
    public init(_ elements: [Element] = []) { self.elements = elements }
    public var isEmpty: Bool { elements.isEmpty }

    public static func polygon(_ p: [V2]) -> VectorPath {
        guard let f = p.first else { return VectorPath() }
        return VectorPath([.move(f)] + p.dropFirst().map { .line($0) } + [.close])
    }
    public static func polyline(_ p: [V2]) -> VectorPath {
        guard let f = p.first else { return VectorPath() }
        return VectorPath([.move(f)] + p.dropFirst().map { .line($0) })
    }
    /// A closed curve that follows the points and rounds every corner (quadratic curves through the edge midpoints).
    public static func smooth(_ p: [V2]) -> VectorPath {
        guard p.count > 2, let last = p.last else { return polygon(p) }
        var e: [Element] = [.move((last + p[0]) / 2)]
        for i in p.indices { e.append(.quad((p[i] + p[(i + 1) % p.count]) / 2, control: p[i])) }
        e.append(.close)
        return VectorPath(e)
    }
    public static func ellipse(center c: V2, a: V2, b: V2) -> VectorPath {
        let k = 0.5522847498
        return VectorPath([.move(c + a), .cubic(c + a + b * k, c + b + a * k, c + b), .cubic(c + b - a * k, c - a + b * k, c - a),
                           .cubic(c - a - b * k, c - b - a * k, c - b), .cubic(c - b + a * k, c + a - b * k, c + a), .close])
    }
    public static func circle(_ c: V2, _ r: Double) -> VectorPath { ellipse(center: c, a: V2(r, 0), b: V2(0, r)) }
    /// The outline around two circles: a limb of a stick figure, a bar.
    public static func capsule(_ a: V2, _ ra: Double, _ b: V2, _ rb: Double) -> VectorPath {
        let d = length(b - a)
        if d <= abs(ra - rb) + 1e-9 { return ra > rb ? circle(a, ra) : circle(b, rb) }
        let base = atan2(b.y - a.y, b.x - a.x), open = acos(clamp((ra - rb) / d, -1, 1))
        var pts: [V2] = []
        func arc(_ c: V2, _ r: Double, _ from: Double, _ to: Double) {
            for i in 0...8 { let t = mix(from, to, Double(i) / 8); pts.append(c + V2(cos(t), sin(t)) * r) }
        }
        arc(b, rb, base - open, base + open)
        arc(a, ra, base + open, base + 2 * .pi - open)
        return polygon(pts)
    }
    /// Several paths drawn as one.
    public static func + (l: VectorPath, r: VectorPath) -> VectorPath { VectorPath(l.elements + r.elements) }
}

/// Convex hull of a point set, counter-clockwise in a y-up plane.
public func convexHull(_ points: [V2]) -> [V2] {
    let p = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
    guard p.count > 2 else { return p }
    func half(_ s: [V2]) -> [V2] {
        var h: [V2] = []
        for q in s {
            while h.count > 1 {
                let a = h[h.count - 2], b = h[h.count - 1]
                if (b.x - a.x) * (q.y - a.y) - (b.y - a.y) * (q.x - a.x) <= 1e-12 { h.removeLast() } else { break }
            }
            h.append(q)
        }
        h.removeLast()
        return h
    }
    return half(p) + half(p.reversed())
}

/// One finished 2D shape, in drawing order.
public struct Primitive: Sendable, Equatable {
    public var path: VectorPath
    public var role: FillRole
    public var opacity: Double
    /// Nil: fill the path. A number: stroke it with this width in points (round caps and joins).
    public var stroke: Double?
    /// Depth of the item it belongs to, metres, greater = nearer. Primitives come sorted already.
    public var depth: Double
    /// The item it belongs to ("leftForearm", "plate-3"), for tests and accessibility.
    public var item: String
    /// Set on the area of a working muscle.
    public var muscle: Muscle?
}
