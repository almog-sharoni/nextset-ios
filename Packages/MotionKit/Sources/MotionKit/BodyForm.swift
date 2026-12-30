import Foundation

/// The pieces of the body that a style can draw.
public enum BodyPart: Hashable, Sendable {
    case trunk, neck, head
    /// The seat: joins the back of the pelvis and the top of the thigh.
    case glute(Side)
    /// The slope from the neck to the shoulder.
    case yoke(Side)
    /// The shoulder cap. It overlaps the top of the upper arm.
    case deltoid(Side)
    case upperArm(Side), forearm(Side), hand(Side), thigh(Side), shin(Side), foot(Side)

    public static let all: [BodyPart] = [.trunk, .neck, .head] + Side.allCases.flatMap {
        [.glute($0), .yoke($0), .deltoid($0), .upperArm($0), .forearm($0), .hand($0), .thigh($0), .shin($0), .foot($0)]
    }
    public var side: Side? {
        switch self {
        case .trunk, .neck, .head: nil
        case .glute(let s), .yoke(let s), .deltoid(let s), .upperArm(let s), .forearm(let s), .hand(let s), .thigh(let s), .shin(let s), .foot(let s): s
        }
    }
    public var id: String {
        let base = String(describing: self).split(separator: "(")[0]
        return side.map { "\($0.rawValue)-\(base)" } ?? String(base)
    }
}

/// An elliptical cut through a body part.
public struct CrossSection: Sendable {
    /// Metres along the part (see ``Loft``).
    public var t: Double
    public var center: V3
    /// Unit axes of the ellipse. `lateral` points away from the middle of the body (to the left for the trunk).
    public var lateral: V3, front: V3
    public var halfWidth: Double, halfDepth: Double

    /// How far the ellipse reaches in a unit direction.
    public func reach(_ d: V3) -> Double {
        let a = halfWidth * dot(lateral, d), b = halfDepth * dot(front, d)
        return (a * a + b * b).squareRoot()
    }
    /// The point of the ellipse that lies farthest in a unit direction.
    public func support(_ d: V3) -> V3 {
        let r = max(reach(d), 1e-9)
        return center + lateral * (halfWidth * halfWidth * dot(lateral, d) / r) + front * (halfDepth * halfDepth * dot(front, d) / r)
    }
    /// Angle in degrees: 0 = front, 90 = lateral, 180 = back, -90 = medial.
    public func point(_ degrees: Double) -> V3 {
        center + front * (halfDepth * cos(radians(degrees))) + lateral * (halfWidth * sin(radians(degrees)))
    }
}

/// A body part as a stack of elliptical cross-sections with round ends. This is the shared anatomy: it gives exact
/// outlines and muscle areas for any angle. A style may scale it, or ignore it and draw from the joints.
public struct Loft: Sendable {
    public let part: BodyPart
    public let sections: [CrossSection]
    /// Sections that belong to the round ends.
    let capCount: Int
    /// The same for an end that was cut off flat.
    var startCap: Int, endCap: Int
    /// Ends and thickness of the whole part, also for a piece of it: decides whether it is seen end-on.
    var span: (from: V3, to: V3, widest: Double)

    init(part: BodyPart, sections: [CrossSection], capCount: Int, startCap: Int? = nil, endCap: Int? = nil, span: (from: V3, to: V3, widest: Double)? = nil) {
        self.part = part; self.sections = sections; self.capCount = capCount
        self.startCap = startCap ?? capCount; self.endCap = endCap ?? capCount
        self.span = span ?? (sections[0].center, sections[sections.count - 1].center, sections.map { max($0.halfWidth, $0.halfDepth) }.max() ?? 0)
    }

    /// `t` runs in metres along the part: from the near joint for limbs (negative = above it), from the hip line up for the trunk.
    public var range: ClosedRange<Double> { sections[0].t...sections[sections.count - 1].t }

    /// The part with every half width and depth changed by `amount(t)` metres. For gaps and outlines.
    public func grown(_ amount: (Double) -> Double) -> Loft {
        Loft(part: part, sections: sections.map { s in
            var c = s; let a = amount(s.t)
            c.halfWidth = max(0.001, c.halfWidth + a); c.halfDepth = max(0.001, c.halfDepth + a)
            return c
        }, capCount: capCount, startCap: startCap, endCap: endCap, span: span)
    }
    /// The line around the part: `line` metres wide where `strength(t)` is 1. Where the strength falls to 0 (inside a
    /// joint) the shape ends, so nothing of it shows on the neighbour.
    func rim(_ line: Double, _ strength: (Double) -> Double) -> Loft? {
        guard let a = sections.firstIndex(where: { strength($0.t) > 0.02 }), let b = sections.lastIndex(where: { strength($0.t) > 0.02 }), b > a + 1 else { return nil }
        let thick = grown { line * strength($0) }
        return Loft(part: part, sections: Array(thick.sections[a...b]), capCount: capCount, startCap: a == 0 ? startCap : 0, endCap: b == sections.count - 1 ? endCap : 0, span: span)
    }

    public func section(at t: Double) -> CrossSection {
        guard t > sections[0].t else { return sections[0] }
        for i in 1..<sections.count where sections[i].t >= t {
            let a = sections[i - 1], b = sections[i], k = (t - a.t) / max(b.t - a.t, 1e-9)
            return CrossSection(t: t, center: mix(a.center, b.center, k), lateral: normalize(mix(a.lateral, b.lateral, k)),
                                front: normalize(mix(a.front, b.front, k)), halfWidth: mix(a.halfWidth, b.halfWidth, k),
                                halfDepth: mix(a.halfDepth, b.halfDepth, k))
        }
        return sections[sections.count - 1]
    }
    /// A point on the skin and its outward normal.
    public func surface(_ t: Double, _ degrees: Double) -> (point: V3, normal: V3) { skin(at: t)(degrees) }

    /// The skin around the part at one `t`; keeps the cross-sections, so many angles are cheap.
    private func skin(at t: Double) -> (Double) -> (point: V3, normal: V3) {
        let e = 0.012, s = section(at: t), a = section(at: t - e), b = section(at: t + e)
        let shift: V3 = b.center - a.center
        let dFront: V3 = b.front * b.halfDepth - a.front * a.halfDepth
        let dLateral: V3 = b.lateral * b.halfWidth - a.lateral * a.halfWidth
        return { degrees in
            let c = cos(radians(degrees)), q = sin(radians(degrees))
            let out: V3 = s.front * (s.halfDepth * c) + s.lateral * (s.halfWidth * q)
            let around: V3 = s.lateral * (s.halfWidth * c) - s.front * (s.halfDepth * q)
            let along: V3 = shift + dFront * c + dLateral * q
            let n = normalize(cross(around, along))
            return (s.center + out, dot(n, out) < 0 ? -n : n)
        }
    }

    /// The outline on the screen as one closed curve.
    public func outline(in view: Projector) -> VectorPath { .smooth(outlinePoints(in: view)) }

    /// The outline of a piece without a waist, for example one leg of the shorts.
    public func hull(in view: Projector) -> VectorPath {
        .smooth(convexHull(sections.flatMap { s in (0..<14).map { view(s.point(Double($0) * 360 / 14)) } }))
    }

    public func outlinePoints(in view: Projector) -> [V2] {
        func world(_ d: V2) -> V3 { view.axes.right * d.x - view.axes.up * d.y }
        func support(_ s: ArraySlice<CrossSection>, _ d: V2) -> V2 {
            let w = world(d)
            var best = V2.zero, top = -Double.infinity
            for c in s { let p = view(c.support(w)), k = dot(p, d); if k > top { top = k; best = p } }
            return best
        }
        let c = sections.map { view($0.center) }, n = sections.count
        if length(view(span.to) - view(span.from)) < 1.6 * span.widest * view.pointsPerMetre {
            // Seen almost end-on: the convex outline is the right one.
            return (0..<28).map { i in
                let a = Double(i) * .pi / 14
                return support(sections[...], V2(cos(a), sin(a)))
            }
        }
        var tangents: [V2] = []
        for i in 0..<n {
            let d = c[min(i + 1, n - 1)] - c[max(i - 1, 0)], l = length(d)
            tangents.append(l > 1e-9 ? d / l : (tangents.last ?? V2(0, 1)))
        }
        let k = startCap, m = endCap
        func normal(_ i: Int) -> V2 { V2(-tangents[i].y, tangents[i].x) }
        func cap(_ s: ArraySlice<CrossSection>, _ t: V2, _ nrm: V2) -> [V2] {
            // Turn from one side over the tip to the other side.
            (0...12).map { i in
                let a = Double(i) / 12 * .pi
                return support(s, nrm * cos(a) + t * sin(a))
            }
        }
        let endT = tangents[n - m - 1], startT = tangents[k] * -1
        let end = cap(sections[(n - m - 1)...], endT, normal(n - m - 1)), start = cap(sections[...k], startT, normal(k) * -1)
        /// One long side. Points that run into the round ends or turn back are left out: they would draw little hooks.
        func side(_ s: Double, _ from: V2, _ to: V2) -> [V2] {
            var out: [V2] = [], last = from
            for i in (k + 1)..<max(k + 1, n - m - 1) {
                let p = support(sections[i...i], normal(i) * s)
                if dot(p - last, tangents[i]) > 1e-3, dot(p - to, endT) < -1e-3, dot(p - from, startT) < -1e-3 { out.append(p); last = p }
            }
            return out
        }
        return side(1, start[12], end[0]) + end + side(-1, start[0], end[12]).reversed() + start
    }

    /// A piece of the part between two places, with flat ends. Two pieces of one part never hide each other
    /// wrongly when the far one is drawn first, so bands (shorts, socks) are exact from every angle.
    public func cut(_ r: ClosedRange<Double>) -> Loft {
        let lo = max(r.lowerBound, range.lowerBound), hi = min(r.upperBound, range.upperBound)
        return Loft(part: part, sections: [section(at: lo)] + sections.filter { $0.t > lo + 1e-4 && $0.t < hi - 1e-4 } + [section(at: hi)], capCount: 0, span: span)
    }

    /// The visible part of a skin region, as closed screen curves; nothing when it faces away. The region is laid out as
    /// a grid on the skin and the grid is cut exactly where the skin turns away from the viewer.
    public func visible(_ region: SkinRegion, in view: Projector) -> VectorPath { visible(region, in: view, clear: nil) }

    /// `clear`: metres that a point is away from being hidden by something else (negative = hidden).
    func visible(_ region: SkinRegion, in view: Projector, clear: ((Projected) -> Double)?) -> VectorPath {
        let lo = region.rows[0].t, hi = region.rows[region.rows.count - 1].t
        return contour(rows: 13, columns: clear == nil ? 8 : 12, in: view, t: { mix(lo, hi, 0.5 - 0.5 * cos($0 * .pi)) }, angles: { t, _ in region.edges(at: t) }) { p, n, _, _ in
            let facing = dot(n, view.viewer(from: p))
            guard let clear, facing > -0.4 else { return facing }
            return min(facing - 0.05, clear(view.project(p)) * 12)
        }
    }

    /// The visible part of the working seat muscle: an oval on the back of the seat. In a bent hip the upper end of the part
    /// looks backwards, so the oval goes over that end; rows and angles would pinch it there.
    /// `limit`: positive where a point with its normal may be drawn.
    func seat(folded k: Double, in view: Projector, limit: (V3, V3) -> Double) -> VectorPath {
        let centre = mix(0.054, 0.034, k), half = mix(0.098, 0.100, k), top = range.lowerBound, end = 0.142
        // Closer together at the round end.
        func place(_ u: Double) -> Double { mix(top, end, u * (0.55 + 0.45 * u)) }
        return contour(rows: 13, columns: 24, in: view, t: place, angles: { _, s in
            let v = view.viewer(from: s.center), mid = degrees(atan2(dot(v, s.lateral), dot(v, s.front)))
            return (mid - 180, mid + 180)
        }, closed: true) { p, n, u, angle in
            let facing = dot(n, view.viewer(from: p))
            guard facing > -0.4 else { return facing }
            let s = section(at: place(u)), a = radians(angle)
            let y = (place(u) - centre) / half, x = s.halfWidth * sin(a) / 0.076, z = max(0, s.halfDepth * cos(a) - mix(-0.008, 0.012, k)) / 0.03
            let own = min(facing - 0.10, (1 - (x * x + y * y + z * z).squareRoot()) * 0.8)
            return own < -0.25 ? own : min(own, limit(p, n))
        }
    }

    /// The visible skin turned away from the light.
    /// - Parameter threshold: greater = more of the skin takes shade (-1...1).
    public func shade(_ t: ClosedRange<Double>, in view: Projector, light: V3, threshold: Double) -> VectorPath {
        contour(rows: 12, columns: 20, in: view, t: { mix(t.lowerBound, t.upperBound, $0) }, angles: { _, s in
            // All the way round, with the seam on the far side. It gets narrower at the ends, which rounds them.
            let v = view.viewer(from: s.center), mid = degrees(atan2(dot(v, s.lateral), dot(v, s.front)))
            return (mid - 179, mid + 179)
        }, scraps: false) { p, n, u, _ in
            let along = clamp(min(u, 1 - u) * (t.upperBound - t.lowerBound) / 0.05, 0, 1)
            return min(dot(n, view.viewer(from: p)), threshold - 0.5 * (1 - along) * (1 - along) - dot(n, light))
        }
    }

    /// Everything above a line that runs around the part, for example a hairline: `line` gives `t` for an angle -180...180.
    public func visible(above line: (Double) -> Double, from lo: Double, in view: Projector) -> VectorPath {
        let hi = range.upperBound
        return contour(rows: 14, columns: 24, in: view, t: { mix(lo, hi, $0) }, angles: { _, s in
            let v = view.viewer(from: s.center), mid = degrees(atan2(dot(v, s.lateral), dot(v, s.front)))
            return (mid - 180, mid + 180)
        }) { p, n, u, a in
            min(dot(n, view.viewer(from: p)), (mix(lo, hi, u) - line(a - 360 * (a / 360).rounded())) * 12)
        }
    }

    /// Marching triangles over a grid of (t, angle): the outline of the points where `inside` is positive. `closed`: the first
    /// row is the tip of a round end; holes and scraps are left out.
    private func contour(rows: Int, columns: Int, in view: Projector, t: (Double) -> Double,
                         angles: (Double, CrossSection) -> (from: Double, to: Double), scraps: Bool = true, closed: Bool = false, inside: (_ point: V3, _ normal: V3, _ u: Double, _ angle: Double) -> Double) -> VectorPath {
        let w = columns + 1, count = (rows + 1) * w
        var p = [V3](repeating: .zero, count: count), f = [Double](repeating: 0, count: count), any = false
        for i in 0...rows {
            let u = Double(i) / Double(rows), at = t(u), (from, to) = angles(at, section(at: at)), skin = skin(at: at)
            for j in 0...columns {
                let a = mix(from, to, Double(j) / Double(columns)), s = skin(a), v = inside(s.point, s.normal, u, a)
                p[i * w + j] = closed && i == 0 ? section(at: at).center : s.point; f[i * w + j] = v
                if v > 0 { any = true }
            }
        }
        guard any else { return VectorPath() }
        // Every node on the outline has one successor. Nodes: grid points, then cuts on the three kinds of grid edges.
        var next = [Int](repeating: -1, count: count * 4), place = [V2](repeating: .zero, count: count * 4), starts: [Int] = []
        func edge(_ a: Int, _ b: Int) -> Int {
            let lo = min(a, b), d = max(a, b) - lo
            let id = count * (d == 1 ? 1 : d == w ? 2 : 3) + lo
            place[id] = view(mix(p[a], p[b], f[a] / (f[a] - f[b])))
            return id
        }
        func link(_ a: Int, _ b: Int) { next[a] = b; starts.append(a) }
        func triangle(_ a: Int, _ b: Int, _ c: Int) {
            for (x, y, z) in [(a, b, c), (b, c, a), (c, a, b)] {
                let ix = f[x] > 0, iy = f[y] > 0, iz = f[z] > 0
                if ix, !iy, !iz { link(edge(x, y), edge(z, x)) }
                if ix, iy, !iz { link(edge(y, z), edge(z, x)) }
            }
        }
        func rim(_ a: Int, _ b: Int) {
            if f[a] > 0 { place[a] = view(p[a]) }; if f[b] > 0 { place[b] = view(p[b]) }
            switch (f[a] > 0, f[b] > 0) {
            case (true, true): link(a, b)
            case (true, false): link(a, edge(a, b))
            case (false, true): link(edge(a, b), b)
            default: break
            }
        }
        for i in 0..<rows { for j in 0..<columns {
            let a = i * w + j
            triangle(a, a + 1, a + w + 1); triangle(a, a + w + 1, a + w)
        } }
        for j in 0..<columns { rim(j, j + 1); rim(rows * w + j + 1, rows * w + j) }
        for i in 0..<rows { rim(i * w + columns, (i + 1) * w + columns); rim((i + 1) * w, i * w) }
        var loops: [(points: [V2], area: Double)] = []
        for s in starts where next[s] >= 0 {
            var loop: [V2] = [], n = s
            while next[n] >= 0 {
                if loop.last.map({ length($0 - place[n]) > 0.15 }) ?? true { loop.append(place[n]) }
                let m = next[n]; next[n] = -1; n = m
            }
            guard loop.count > 3 else { continue }
            var area = 0.0
            for i in loop.indices { let a = loop[i], b = loop[(i + 1) % loop.count]; area += a.x * b.y - b.x * a.y }
            loops.append((loop, area))
        }
        // Small scraps of shade would flicker while the figure moves.
        let big = loops.max { abs($0.area) < abs($1.area) }?.area ?? 0
        let least = scraps ? 0 : abs(big) * 0.3
        if closed { loops = abs(big) < pow(0.03 * view.pointsPerMetre, 2) * 2 ? [] : loops.filter { $0.area * big > 0 && abs($0.area) > 0.1 * abs(big) } }
        return loops.filter { abs($0.area) >= least }.reduce(VectorPath()) { $0 + .smooth($1.points) }
    }

    /// The space the part fills, for depth sorting.
    public var volume: [DepthVolume] {
        let k = max(capCount - 1, 0), n = sections.count - 1 - k, step = max(1, (n - k) / 4)
        var out: [DepthVolume] = [], i = k
        while i < n { let j = min(i + step, n); out.append(.slab(sections[i], sections[j])); i = j }
        return out
    }
}

/// The body around a pose: one ``Loft`` for each ``BodyPart``.
public struct BodyForm: Sendable {
    public let pose: Pose
    private let lofts: [BodyPart: Loft]
    public subscript(_ p: BodyPart) -> Loft { lofts[p]! }

    public init(_ pose: Pose) {
        self.pose = pose
        var all: [BodyPart: Loft] = [:]
        for p in BodyPart.all { all[p] = Self.loft(p, pose) }
        lofts = all
    }

    /// t (metres), half width, half depth, shift to the front, shift outwards.
    typealias Station = (Double, Double, Double, Double, Double)

    static func stations(_ part: BodyPart, _ pose: Pose) -> [Station] {
        switch part {
        case .trunk:
            [(-0.070, 0.116, 0.084, -0.002, 0), (-0.03, 0.150, 0.102, -0.008, 0), (0.03, 0.158, 0.108, -0.010, 0),
             (0.09, 0.141, 0.094, -0.002, 0), (0.17, 0.122, 0.083, 0.004, 0), (0.24, 0.132, 0.092, 0.008, 0),
             (0.32, 0.158, 0.112, 0.010, 0), (0.38, 0.173, 0.120, 0.012, 0), (0.43, 0.178, 0.108, 0.004, 0),
             (0.475, 0.150, 0.084, -0.006, 0), (0.51, 0.082, 0.060, -0.010, 0)]
        case .neck: [(-0.03, 0.064, 0.062, -0.004, 0), (0.025, 0.052, 0.055, 0, 0), (0.09, 0.049, 0.054, 0.002, 0), (0.12, 0.048, 0.052, 0.004, 0)]
        case .head: [(-0.008, 0.036, 0.040, 0.045, 0), (0.025, 0.057, 0.069, 0.029, 0), (0.065, 0.069, 0.087, 0.014, 0),
                     (0.11, 0.077, 0.099, 0.003, 0), (0.148, 0.074, 0.096, -0.002, 0)]
        case .yoke: [(-0.02, 0.052, 0.050, -0.006, 0), (0.05, 0.046, 0.050, -0.010, 0), (0.11, 0.043, 0.047, -0.006, 0), (0.165, 0.040, 0.044, -0.002, 0)]
        case .glute: [(0.0, 0.066, 0.058, 0, 0), (0.05, 0.079, 0.074, 0, 0), (0.105, 0.077, 0.064, 0, 0)]
        case .deltoid: [(-0.005, 0.052, 0.057, 0, 0.001), (0.035, 0.059, 0.062, 0, 0.006), (0.09, 0.048, 0.053, 0, 0.004), (0.15, 0.035, 0.040, 0, 0)]
        case .upperArm: [(0.0, 0.047, 0.050, 0, 0), (0.07, 0.043, 0.050, 0, 0), (0.15, 0.045, 0.056, 0.003, 0), (0.23, 0.038, 0.045, 0.001, 0),
                         (0.30, 0.036, 0.037, 0, 0)]
        case .forearm: [(0.0, 0.036, 0.037, 0, 0), (0.06, 0.046, 0.042, 0.002, 0), (0.12, 0.040, 0.036, 0.001, 0), (0.19, 0.029, 0.026, 0, 0),
                        (0.26, 0.025, 0.020, 0, 0)]
        case .hand(let s):
            pose.flatHands.contains(s)
                ? [(-0.01, 0.026, 0.020, 0, 0), (0.05, 0.040, 0.016, 0, 0), (0.10, 0.041, 0.012, 0, 0), (0.165, 0.028, 0.009, 0, 0)]
                : [(-0.01, 0.026, 0.021, 0, 0), (0.035, 0.037, 0.027, 0, 0), (0.07, 0.042, 0.034, 0.002, 0), (0.092, 0.038, 0.032, 0.002, 0)]
        case .thigh: [(-0.02, 0.078, 0.088, 0, -0.002), (0.06, 0.086, 0.094, 0, 0.003), (0.16, 0.079, 0.089, 0.006, 0.004), (0.28, 0.063, 0.070, 0.007, 0.001),
                      (0.375, 0.050, 0.054, 0.001, 0), (0.435, 0.050, 0.055, 0.003, 0)]
        case .shin: [(0.0, 0.049, 0.054, 0.002, 0), (0.06, 0.049, 0.054, -0.008, 0), (0.125, 0.057, 0.062, -0.017, 0), (0.22, 0.046, 0.048, -0.010, 0),
                     (0.33, 0.030, 0.033, -0.002, 0), (0.43, 0.031, 0.036, 0, 0)]
        case .foot: [(0.0, 0.034, 0.038, 0, 0), (0.06, 0.038, 0.043, 0.005, 0), (0.12, 0.045, 0.033, -0.003, 0), (0.18, 0.049, 0.025, -0.011, 0.002),
                     (0.225, 0.045, 0.018, -0.017, 0.002)]
        }
    }

    private static func loft(_ part: BodyPart, _ pose: Pose) -> Loft {
        let st = stations(part, pose), first = st[0].0, last = st[st.count - 1].0
        // Body between the stations: cubic through the table. Round ends: an ellipse profile.
        func value(_ t: Double) -> Station {
            let i = max(0, min(st.count - 2, (st.lastIndex { $0.0 <= t } ?? 0)))
            func col(_ g: (Station) -> Double) -> Double {
                let a = st[i], b = st[i + 1], h = b.0 - a.0, x = clamp((t - a.0) / h, 0, 1), s = (g(b) - g(a)) / h
                let ma = i > 0 ? (g(b) - g(st[i - 1])) / (b.0 - st[i - 1].0) : s
                let mb = i + 2 < st.count ? (g(st[i + 2]) - g(a)) / (st[i + 2].0 - a.0) : s
                let x2 = x * x, x3 = x2 * x
                return (2 * x3 - 3 * x2 + 1) * g(a) + (x3 - 2 * x2 + x) * h * ma + (3 * x2 - 2 * x3) * g(b) + (x3 - x2) * h * mb
            }
            return (t, col { $0.1 }, col { $0.2 }, col { $0.3 }, col { $0.4 })
        }
        func section(_ t: Double, _ v: Station, _ k: Double) -> CrossSection {
            let f = axis(part, pose, t)
            return CrossSection(t: t, center: f.origin + f.front * v.3 + f.side * v.4, lateral: f.side, front: f.front,
                                halfWidth: v.1 * k, halfDepth: v.2 * k)
        }
        let r0 = min(st[0].1, st[0].2) * capLength(part).0, r1 = min(st[st.count - 1].1, st[st.count - 1].2) * capLength(part).1
        let curve: [Double] = [0.998, 0.95, 0.86, 0.71, 0.50, 0.26]
        var out = curve.map { section(first - r0 * $0, st[0], (1 - $0 * $0).squareRoot()) }
        let count = part == .trunk ? 15 : 10
        for i in 0..<count { let t = mix(first, last, Double(i) / Double(count - 1)); out.append(section(t, value(t), 1)) }
        out += curve.reversed().map { section(last + r1 * $0, st[st.count - 1], (1 - $0 * $0).squareRoot()) }
        return Loft(part: part, sections: out, capCount: curve.count)
    }
    /// Length of the round ends, relative to their radius.
    private static func capLength(_ p: BodyPart) -> (Double, Double) {
        switch p {
        case .trunk: (0.4, 0.4)
        case .shin, .forearm: (0.9, 0.9)
        case .head: (0.35, 0.90)
        case .neck: (0.2, 0.2)
        case .glute: (0.7, 0.8)
        case .foot: (0.9, 1.6)
        default: (1, 1)
        }
    }

    /// The centre line of a part: origin at `t`, side = outwards, front = front.
    private static func axis(_ part: BodyPart, _ pose: Pose, _ t: Double) -> Frame {
        func bone(_ b: Bone, _ s: Side) -> Frame {
            let f = pose[bone: b]
            // For bones that point down or out, `up × front` is the lifter's right.
            return Frame(origin: f.origin + f.up * t, side: f.side * -s.sign, up: f.up, front: f.front)
        }
        switch part {
        case .trunk: return trunkAxis(pose, t)
        case .neck: return pose[bone: .neck].moved(V3(0, t, 0))
        case .head: return pose[bone: .head].moved(V3(0, t, 0))
        case .yoke(let s):
            let a = pose.chest.point(V3(0.02 * s.sign, 0.262, -0.012)), b = pose[.shoulder(s)]
            var f = Frame(origin: a, along: b - a, front: pose.chest.front)
            f.origin = a + f.up * t; f.side = f.side * s.sign
            return f
        case .glute(let s):
            // From the back of the pelvis to the back of the thigh; bends with the hip.
            let hips = pose.hips, thigh = pose[bone: .thigh(s)]
            let folded = smoothstep(0, 90, pose.flexion(hip: s))
            let a = hips.point(V3(0.078 * s.sign, mix(0.050, 0.005, folded), mix(-0.052, -0.040, folded))), b = thigh.origin + thigh.up * 0.085 - thigh.front * 0.040
            let along = normalize(b - a), back = perpendicular(-hips.front - thigh.front, to: along)
            let len = length(b - a)
            return Frame(origin: a + along * (t * len / 0.10), side: cross(along, -back) * -s.sign, up: along, front: -back)
        case .deltoid(let s):
            // The cap keeps its place on the shoulder: turn the chest axes with the arm by the shortest way, measured
            // from an arm that hangs slightly out and forward, so that raising it any way stays smooth.
            let c = pose.chest, arm = pose[bone: .upperArm(s)].up
            let rest = normalize(c.direction(V3(0.5 * s.sign, -0.8, 0.35)))
            let k = cross(rest, arm), l = length(k)
            let a = l > 1e-9 ? angle(rest, arm) : 0, axis = l > 1e-9 ? k / l : c.up
            var front = perpendicular(rotate(perpendicular(c.front, to: rest), around: axis, degrees: a), to: arm)
            // Above the shoulder that turn would carry the front of the cap round to the inside. The front head of the
            // muscle hangs on the collar bone and stays in front, so overhead the cap faces the way the chest faces.
            let raised = smoothstep(0, 0.75, dot(arm, c.up))
            if raised > 0 { front = perpendicular(mix(front, perpendicular(c.front, to: arm), raised), to: arm) }
            return Frame(origin: pose[.shoulder(s)] + arm * t, side: cross(arm, front) * -s.sign, up: arm, front: front)
        case .upperArm(let s): return bone(.upperArm(s), s)
        case .forearm(let s): return bone(.forearm(s), s)
        case .hand(let s):
            let f = pose[bone: .hand(s)]
            return Frame(origin: f.origin + f.up * t, side: f.side, up: f.up, front: f.front)
        case .thigh(let s): return bone(.thigh(s), s)
        case .shin(let s): return bone(.shin(s), s)
        case .foot(let s):
            let heel = pose[.heel(s)], toe = pose[.ball(s)], along = normalize(toe - heel)
            let up = perpendicular(pose[.ankle(s)] - heel, to: along)
            // Behind the ball the foot is rigid, in front of it the toes keep their own direction.
            let bend = 0.155, dir = normalize(pose[.toe(s)] - toe)
            let p = heel + along * (0.022 + min(t, bend)) + (t > bend ? dir * (t - bend) : .zero) + up * 0.036
            return Frame(origin: p, side: cross(along, up) * -s.sign, up: along, front: up)
        }
    }

    private static func trunkAxis(_ pose: Pose, _ t: Double) -> Frame {
        let p = pose[bone: .pelvis], l = pose[bone: .lumbar], c = pose[bone: .thorax]
        let j1 = Proportions.pelvis, j2 = j1 + Proportions.lumbar
        func at(_ t: Double) -> V3 {
            if t < j1 { return p.origin + p.up * t }
            if t < j2 { return l.origin + l.up * (t - j1) }
            return c.origin + c.up * (t - j2)
        }
        let a: Frame, b: Frame, k: Double
        if t < 0.19 { (a, b, k) = (p, l, smoothstep(0.02, 0.19, t)) } else { (a, b, k) = (l, c, smoothstep(0.19, 0.36, t)) }
        let up = normalize(mix(a.up, b.up, k)), front = perpendicular(mix(a.front, b.front, k), to: up)
        let o = (at(t - 0.05) + at(t) * 2 + at(t + 0.05)) / 4
        return Frame(origin: o, side: cross(up, front), up: up, front: front)
    }
}
