import Foundation

/// A simple volume for the question "what is in front?".
public enum DepthVolume: Sendable {
    /// A round limb or bar.
    case capsule(V3, Double, V3, Double)
    /// An elliptical slice of a limb or the trunk between two cross-sections.
    case slab(CrossSection, CrossSection)
    case solid(Solid)
}

/// Orders items from back to front. Comparing middle points fails for long parts that cross (a bar behind the neck),
/// so every pair is compared where the two overlap on the screen, and the pairs are sorted topologically.
enum DepthSorter {
    private enum Shape {
        /// Two ends: screen point, depth, half width on the screen, half thickness in depth.
        case tube(V2, Double, Double, Double, V2, Double, Double, Double)
        /// A convex solid: screen outline, planes `z = a x + b y + c` of the faces that look at the viewer.
        case hull([V2], [V3])

        /// Depth of the near surface at a screen point, nil outside.
        func depth(_ p: V2) -> Double? {
            switch self {
            case .tube(let a, let za, let wa, let da, let b, let zb, let wb, let db):
                let ab = b - a, l2 = dot(ab, ab)
                let t = l2 > 1e-9 ? clamp(dot(p - a, ab) / l2, 0, 1) : 0
                var best: Double?
                for t in [t, 0, 1] {
                    let w = mix(wa, wb, t), q = p - (a + ab * t), r2 = dot(q, q) / max(w * w, 1e-9)
                    if r2 <= 1 { best = max(best ?? -.infinity, mix(za, zb, t) + mix(da, db, t) * (1 - r2).squareRoot()) }
                }
                return best
            case .hull(let o, let planes):
                for i in o.indices {
                    let a = o[i], b = o[(i + 1) % o.count]
                    if (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) < 0 { return nil }
                }
                var z = Double.infinity
                for f in planes { z = min(z, f.x * p.x + f.y * p.y + f.z) }
                return planes.isEmpty ? nil : z
            }
        }
        var samples: [V2] {
            switch self {
            case .tube(let a, _, let wa, _, let b, _, let wb, _):
                let d = b - a, l = length(d)
                let n = l > 1e-6 ? V2(-d.y, d.x) / l : V2(1, 0)
                let steps = l > 4 * max(wa, wb) ? 10 : 4
                return (0...steps).flatMap { i -> [V2] in
                    let t = Double(i) / Double(steps), c = a + d * t, w = mix(wa, wb, t)
                    return [c, c + n * (w * 0.8), c - n * (w * 0.8)]
                }
            case .hull(let o, _):
                let c = o.reduce(V2.zero, +) / Double(max(o.count, 1))
                let (lo, hi) = bounds, reach = length(hi - lo)
                var out = [c]
                for i in o.indices {
                    let a = c + (o[i] - c) * 0.94, b = c + (o[(i + 1) % o.count] - c) * 0.94
                    // Long edges get more points, the short ones of a round plate just one.
                    let n = max(1, Int((length(b - a) / max(reach, 1e-9) * 6).rounded()))
                    for k in 0..<n { out.append(a + (b - a) * (Double(k) / Double(n))) }
                    if n > 1 || i % 2 == 0 { out.append(c + (o[i] - c) * 0.5) }
                }
                return out
            }
        }
        var bounds: (lo: V2, hi: V2) {
            switch self {
            case .tube(let a, _, let wa, _, let b, _, let wb, _):
                (V2(min(a.x - wa, b.x - wb), min(a.y - wa, b.y - wb)), V2(max(a.x + wa, b.x + wb), max(a.y + wa, b.y + wb)))
            case .hull(let o, _):
                (V2(o.map(\.x).min() ?? 0, o.map(\.y).min() ?? 0), V2(o.map(\.x).max() ?? 0, o.map(\.y).max() ?? 0))
            }
        }
        /// Where the axes of two tubes cross: thin bars have no useful sample points.
        static func crossing(_ s: Shape, _ t: Shape) -> V2? {
            guard case .tube(let a, _, _, _, let b, _, _, _) = s, case .tube(let c, _, _, _, let d, _, _, _) = t else { return nil }
            let r = b - a, q = d - c, den = r.x * q.y - r.y * q.x
            guard abs(den) > 1e-9 else { return nil }
            let e = c - a, u = (e.x * q.y - e.y * q.x) / den, v = (e.x * r.y - e.y * r.x) / den
            return (0...1).contains(u) && (0...1).contains(v) ? a + r * u : nil
        }
    }

    private static func shape(_ v: DepthVolume, _ view: Projector) -> Shape {
        switch v {
        case .capsule(let a, let ra, let b, let rb):
            let p = view.project(a), q = view.project(b)
            return .tube(p.xy, p.depth, ra * p.scale, ra, q.xy, q.depth, rb * q.scale, rb)
        case .slab(let a, let b):
            let p = view.project(a.center), q = view.project(b.center)
            let d = q.xy - p.xy, l = length(d)
            // Screen direction across the limb, as a world direction.
            let n = l > 1e-6 ? V2(-d.y, d.x) / l : V2(1, 0)
            let across = view.axes.right * n.x - view.axes.up * n.y
            return .tube(p.xy, p.depth, a.reach(across) * p.scale, a.reach(view.axes.toward),
                         q.xy, q.depth, b.reach(across) * q.scale, b.reach(view.axes.toward))
        case .solid(.rod(let a, let b, let r)):
            return shape(.capsule(a, r, b, r), view)
        case .solid(let s):
            let outline = convexHull(s.surfacePoints.map { view($0) })
            let planes = s.faces.compactMap { f -> V3? in
                guard dot(f.normal, view.viewer(from: f.points[0])) > 0.02 else { return nil }
                let p = f.points.map(view.project)
                let u = p[1].xy - p[0].xy, v = p[2].xy - p[0].xy, den = u.x * v.y - u.y * v.x
                guard abs(den) > 1e-9 else { return nil }
                let du = p[1].depth - p[0].depth, dv = p[2].depth - p[0].depth
                let a = (du * v.y - dv * u.y) / den, b = (dv * u.x - du * v.x) / den
                return V3(a, b, p[0].depth - a * p[0].xy.x - b * p[0].xy.y)
            }
            return .hull(outline, planes)
        }
    }

    static func order(_ items: [DrawItem], in view: Projector) -> (order: [Int], depth: [Double]) {
        let scene = Sorted(items, in: view), n = items.count
        // behind[i * n + j] > 0: i has to be drawn before j, with that much certainty (metres).
        var behind = [Double](repeating: 0, count: n * n)
        for i in 0..<n { for j in (i + 1)..<max(n, i + 1) {
            let d = scene.inFront(j, i)
            if d > 0 { behind[i * n + j] = d } else if d < 0 { behind[j * n + i] = -d }
        } }
        // Back to front: take what nothing left must precede; equipment first, then the farthest. A cycle (rare: three
        // parts that hug each other) is opened at its least certain place.
        var left = Array(0..<n), out: [Int] = []
        while !left.isEmpty {
            var best = left[0], bestKey = (Double.infinity, 0.0)
            for j in left {
                var blocked = 0.0
                for i in left { blocked = max(blocked, behind[i * n + j]) }
                let key = (blocked, scene.depth[j] + (items[j].layer == .equipment ? -100 : 0))
                if key < bestKey { best = j; bestKey = key }
            }
            out.append(best)
            left.removeAll { $0 == best }
        }
        return (out, scene.depth)
    }

    /// The items on the screen, ready to compare.
    struct Sorted {
        private struct Info { var shapes: [Shape]; var bounds: [(lo: V2, hi: V2)]; var samples: [V2]; var lo: V2; var hi: V2; var lift: Double; var plain: Bool }
        private var info: [Info] = []
        private(set) var depth: [Double] = []

        init(_ items: [DrawItem], in view: Projector) {
            for item in items {
                let shapes = item.volume.map { shape($0, view) }, b = shapes.map(\.bounds)
                let zs = shapes.flatMap { s -> [Double] in
                    switch s {
                    case .tube(_, let a, _, _, _, let b, _, _): [a, b]
                    case .hull(let o, _): [s.depth(o.reduce(V2.zero, +) / Double(max(o.count, 1))) ?? 0]
                    }
                }
                info.append(Info(shapes: shapes, bounds: b, samples: shapes.flatMap(\.samples),
                                 lo: V2(b.map(\.lo.x).min() ?? 0, b.map(\.lo.y).min() ?? 0), hi: V2(b.map(\.hi.x).max() ?? 0, b.map(\.hi.y).max() ?? 0),
                                 lift: item.lift, plain: item.shapes.allSatisfy { $0.role == .equipment && $0.opacity > 0.99 && $0.stroke == nil }))
                depth.append(zs.isEmpty ? 0 : zs.reduce(0, +) / Double(zs.count) + item.lift)
            }
        }
        /// Depth of the near surface of an item at a screen point; nil where it is not.
        func surface(_ i: Int, _ p: V2) -> Double? {
            var best: Double?
            for k in info[i].shapes.indices {
                let b = info[i].bounds[k]
                if p.x < b.lo.x || p.x > b.hi.x || p.y < b.lo.y || p.y > b.hi.y { continue }
                if let d = info[i].shapes[k].depth(p) { best = max(best ?? -.infinity, d) }
            }
            return best.map { $0 + info[i].lift }
        }
        func bounds(_ i: Int) -> (lo: V2, hi: V2) { (info[i].lo, info[i].hi) }

        /// How far (metres) `j` lies in front of `i` where they overlap; negative when behind, 0 when it does not matter.
        func inFront(_ j: Int, _ i: Int) -> Double {
            let a = info[i], b = info[j]
            // Tubes of one colour look the same in any order.
            if a.plain && b.plain { return 0 }
            let lo = V2(max(a.lo.x, b.lo.x), max(a.lo.y, b.lo.y)), hi = V2(min(a.hi.x, b.hi.x), min(a.hi.y, b.hi.y))
            if lo.x > hi.x || lo.y > hi.y { return 0 }
            var sum = 0.0, count = 0.0
            func compare(_ p: V2) {
                if p.x < lo.x || p.x > hi.x || p.y < lo.y || p.y > hi.y { return }
                if let da = surface(i, p), let db = surface(j, p) { sum += db - da; count += 1 }
            }
            a.samples.forEach(compare); b.samples.forEach(compare)
            for s in a.shapes { for t in b.shapes { if let p = Shape.crossing(s, t) { compare(p) } } }
            return count > 0 ? sum / count : 0
        }
    }
}

extension Solid {
    struct Face { var points: [V3]; var normal: V3 }
    /// The flat faces of a box or a cylinder (a cylinder counts as a 12-sided prism). Rods have none.
    var faces: [Face] {
        switch self {
        case .rod: return []
        case .disc(let a, let b, let r):
            let f = Frame(origin: a, along: b - a, front: V3(0, 1, 0))
            func ring(_ c: V3, _ i: Int) -> V3 {
                let t = Double(i) * .pi / 6
                return c + (f.side * cos(t) + f.front * sin(t)) * r
            }
            return [Face(points: [ring(a, 0), ring(a, 4), ring(a, 8)], normal: -f.up), Face(points: [ring(b, 0), ring(b, 4), ring(b, 8)], normal: f.up)]
                + (0..<12).map { i in
                    let t = (Double(i) + 0.5) * .pi / 6
                    return Face(points: [ring(a, i), ring(a, i + 1), ring(b, i)], normal: f.side * cos(t) + f.front * sin(t))
                }
        case .box(let f, let h, _):
            let axes: [(V3, V3, V3)] = [(V3(1, 0, 0), V3(0, 1, 0), V3(0, 0, 1)), (V3(0, 1, 0), V3(0, 0, 1), V3(1, 0, 0)),
                                        (V3(0, 0, 1), V3(1, 0, 0), V3(0, 1, 0))]
            var out: [Face] = []
            for (n, u, v) in axes {
                for s in [1.0, -1.0] {
                    let c: V3 = n * h * s
                    out.append(Face(points: [f.point(c), f.point(c + u * h), f.point(c + v * h)], normal: f.direction(n * s)))
                }
            }
            return out
        }
    }
    var surfacePoints: [V3] {
        guard case .disc(let a, let b, let r) = self else { return corners }
        let f = Frame(origin: a, along: b - a, front: V3(0, 1, 0))
        return [a, b].flatMap { c in (0..<12).map { i in
            let t = Double(i) * .pi / 6
            return c + (f.side * cos(t) + f.front * sin(t)) * r
        } }
    }
}
