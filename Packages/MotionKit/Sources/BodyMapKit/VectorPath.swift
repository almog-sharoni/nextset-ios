import Foundation

/// A point in body-map units: x grows to the viewer's right, y grows downwards.
public struct VectorPoint: Sendable, Hashable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
}

/// An axis-aligned rectangle in body-map units.
public struct VectorRect: Sendable, Hashable {
    public var minX, minY, maxX, maxY: Double
    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }

    public func union(_ other: VectorRect) -> VectorRect {
        VectorRect(minX: min(minX, other.minX), minY: min(minY, other.minY),
                   maxX: max(maxX, other.maxX), maxY: max(maxY, other.maxY))
    }

    public func contains(_ p: VectorPoint) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }
}

public enum PathElement: Sendable, Hashable {
    case move(VectorPoint)
    case line(VectorPoint)
    case cubic(VectorPoint, VectorPoint, VectorPoint) // control 1, control 2, end
    case close
}

/// A closed, resolution-independent outline. Scale the points to draw it at any size.
public struct VectorPath: Sendable, Hashable {
    public let elements: [PathElement]
    /// The outline as a polygon (curves subdivided), used for hit-testing.
    public let polygon: [VectorPoint]
    public let bounds: VectorRect

    public init(_ elements: [PathElement]) {
        self.elements = elements
        var points: [VectorPoint] = []
        var last = VectorPoint(0, 0)
        for element in elements {
            switch element {
            case .move(let p), .line(let p):
                points.append(p)
                last = p
            case .cubic(let a, let b, let end):
                for step in 1...8 {
                    let t = Double(step) / 8, u = 1 - t
                    let w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t
                    points.append(VectorPoint(w0 * last.x + w1 * a.x + w2 * b.x + w3 * end.x,
                                              w0 * last.y + w1 * a.y + w2 * b.y + w3 * end.y))
                }
                last = end
            case .close:
                break
            }
        }
        polygon = points
        let xs = points.map(\.x), ys = points.map(\.y)
        bounds = VectorRect(minX: xs.min() ?? 0, minY: ys.min() ?? 0, maxX: xs.max() ?? 0, maxY: ys.max() ?? 0)
    }

    /// Even-odd test against the flattened outline.
    public func contains(_ p: VectorPoint) -> Bool {
        guard bounds.contains(p), var b = polygon.last else { return false }
        var inside = false
        for a in polygon {
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            b = a
        }
        return inside
    }

    /// Distance from `p` to the outline (0 is on the edge; inside points are positive too).
    public func edgeDistance(to p: VectorPoint) -> Double {
        guard var a = polygon.last else { return .infinity }
        var best = Double.infinity
        for b in polygon {
            let dx = b.x - a.x, dy = b.y - a.y
            let length = dx * dx + dy * dy
            let t = length > 0 ? max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length)) : 0
            best = min(best, hypot(p.x - a.x - t * dx, p.y - a.y - t * dy))
            a = b
        }
        return best
    }

    /// The path as SVG `d` data.
    public var svgData: String {
        func s(_ p: VectorPoint) -> String {
            "\((p.x * 100).rounded() / 100) \((p.y * 100).rounded() / 100)"
        }
        return elements.map { element in
            switch element {
            case .move(let p): "M\(s(p))"
            case .line(let p): "L\(s(p))"
            case .cubic(let a, let b, let c): "C\(s(a)) \(s(b)) \(s(c))"
            case .close: "Z"
            }
        }.joined()
    }
}

/// An outline point used to author shapes: smooth points are joined by curves, corners stay sharp.
struct Node: Sendable {
    var p: VectorPoint
    var sharp: Bool
}

/// A smooth point, `x` measured outwards from the body's midline.
func s(_ x: Double, _ y: Double) -> Node { Node(p: VectorPoint(x, y), sharp: false) }
/// A corner point.
func c(_ x: Double, _ y: Double) -> Node { Node(p: VectorPoint(x, y), sharp: true) }

extension VectorPath {
    /// A closed spline through the nodes. Handle lengths follow each segment's own length, so
    /// uneven point spacing does not overshoot.
    init(closed nodes: [Node]) {
        let n = nodes.count
        func at(_ i: Int) -> Node { nodes[((i % n) + n) % n] }
        func tangent(_ i: Int) -> VectorPoint {
            let a = at(i - 1).p, b = at(i + 1).p
            let dx = b.x - a.x, dy = b.y - a.y, length = hypot(dx, dy)
            return length > 0 ? VectorPoint(dx / length, dy / length) : VectorPoint(0, 0)
        }
        var elements: [PathElement] = [.move(at(0).p)]
        for i in 0..<n {
            let from = at(i), to = at(i + 1)
            let h = hypot(to.p.x - from.p.x, to.p.y - from.p.y) * 0.36
            if from.sharp && to.sharp {
                elements.append(.line(to.p))
                continue
            }
            let t0 = tangent(i), t1 = tangent(i + 1)
            let c1 = from.sharp ? from.p : VectorPoint(from.p.x + t0.x * h, from.p.y + t0.y * h)
            let c2 = to.sharp ? to.p : VectorPoint(to.p.x - t1.x * h, to.p.y - t1.y * h)
            elements.append(.cubic(c1, c2, to.p))
        }
        elements.append(.close)
        self.init(elements)
    }
}
