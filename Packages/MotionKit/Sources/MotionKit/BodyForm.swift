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

    /// `t` runs in metres along the part: from the near joint for limbs (negative = above it), from the hip line up for the trunk.
    public var range: ClosedRange<Double> { sections[0].t...sections[sections.count - 1].t }

    /// The part with every half width and depth changed by `amount(t)` metres. For gaps and outlines.
    public func grown(_ amount: (Double) -> Double) -> Loft {
        Loft(part: part, sections: sections.map { s in
            var c = s; let a = amount(s.t)
            c.halfWidth = max(0.001, c.halfWidth + a); c.halfDepth = max(0.001, c.halfDepth + a)
            return c
        }, capCount: capCount)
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

    public func outlinePoints(in view: Projector) -> [V2] {
        func world(_ d: V2) -> V3 { view.axes.right * d.x - view.axes.up * d.y }
        func support(_ s: ArraySlice<CrossSection>, _ d: V2) -> V2 {
            let w = world(d)
            var best = V2.zero, top = -Double.infinity
            for c in s { let p = view(c.support(w)), k = dot(p, d); if k > top { top = k; best = p } }
            return best
        }
        let c = sections.map { view($0.center) }, n = sections.count
        let widest = sections.map { max($0.halfWidth, $0.halfDepth) }.max() ?? 0
        if length(c[n - 1] - c[0]) < 1.6 * widest * view.pointsPerMetre {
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
        let k = capCount
        func normal(_ i: Int) -> V2 { V2(-tangents[i].y, tangents[i].x) }
        func cap(_ s: ArraySlice<CrossSection>, _ t: V2, _ nrm: V2) -> [V2] {
            // Turn from one side over the tip to the other side.
            (0...12).map { i in
                let a = Double(i) / 12 * .pi
                return support(s, nrm * cos(a) + t * sin(a))
            }
        }
        let endT = tangents[n - k - 1], startT = tangents[k] * -1
        let end = cap(sections[(n - k - 1)...], endT, normal(n - k - 1)), start = cap(sections[...k], startT, normal(k) * -1)
        /// One long side. Points that run into the round ends or turn back are left out: they would draw little hooks.
        func side(_ s: Double, _ from: V2, _ to: V2) -> [V2] {
            var out: [V2] = [], last = from
            for i in (k + 1)..<(n - k - 1) {
                let p = support(sections[i...i], normal(i) * s)
                if dot(p - last, tangents[i]) > 1e-3, dot(p - to, endT) < -1e-3, dot(p - from, startT) < -1e-3 { out.append(p); last = p }
            }
            return out
        }
        return side(1, start[12], end[0]) + end + side(-1, start[0], end[12]).reversed() + start
    }

    /// The visible part of an area on the skin, as closed screen points. Empty when it faces away.
    /// - Parameters:
    ///   - light: when given, only the part turned away from this direction (for shading).
    public func patch(_ area: SkinArea, in view: Projector, awayFrom light: V3? = nil, threshold: Double = 0) -> [V2] {
        let rows = 12, columns = area.half > 100 ? 28 : 14
        struct Row { var left: V2; var right: V2; var all: [V2] }
        var out: [Row] = [], started = false
        let lo = max(area.t.lowerBound, range.lowerBound), hi = min(area.t.upperBound, range.upperBound)
        guard hi > lo else { return [] }
        for r in 0...rows {
            // Closer rows near the ends keep them round.
            let u = 0.5 - 0.494 * cos(Double(r) / Double(rows) * .pi), t = mix(lo, hi, u)
            var mid = mix(area.center, area.centerEnd, u)
            let half = area.half * area.width(u)
            if area.half > 100 {
                // Wraps around the limb: measure from the side that faces the viewer.
                let c = section(at: t), v = view.viewer(from: c.center)
                mid = degrees(atan2(dot(v, c.lateral), dot(v, c.front)))
            }
            let skin = skin(at: t)
            func facing(_ a: Double) -> Double {
                let s = skin(a), f = dot(s.normal, view.viewer(from: s.point))
                return light.map { min(f, threshold - dot(s.normal, $0)) } ?? f
            }
            let angles = (0...columns).map { mix(mid - half, mid + half, Double($0) / Double(columns)) }
            let f = angles.map(facing)
            // Longest visible run.
            var best: (Int, Int)?, start: Int?
            for i in 0...columns + 1 {
                if i <= columns, f[i] > 0 { if start == nil { start = i } } else if let s = start {
                    if best.map({ i - 1 - s > $0.1 - $0.0 }) ?? true { best = (s, i - 1) }
                    start = nil
                }
            }
            guard let b = best else { if started { break } else { continue } }
            started = true
            var a0 = angles[b.0], a1 = angles[b.1]
            if b.0 > 0 { a0 = mix(angles[b.0 - 1], a0, f[b.0 - 1] / (f[b.0 - 1] - f[b.0])) }
            if b.1 < columns { a1 = mix(angles[b.1 + 1], a1, f[b.1 + 1] / (f[b.1 + 1] - f[b.1])) }
            let s = section(at: t)
            out.append(Row(left: view(s.point(a0)), right: view(s.point(a1)), all: (0...4).map { view(s.point(mix(a0, a1, Double($0) / 4))) }))
        }
        guard out.count > 1, let first = out.first, let last = out.last else { return [] }
        return first.all.reversed() + out.dropFirst().dropLast().map(\.left) + last.all + out.dropFirst().dropLast().reversed().map(\.right)
    }

    /// The skin that takes a shade. Round ends inside a joint are left out, so joints show no seams.
    public var shadedSkin: SkinArea {
        let open = switch part { case .trunk, .head, .foot, .hand: true; default: false }
        let t = open ? range : sections[capCount].t...sections[sections.count - 1 - capCount].t
        return SkinArea(t, center: 0, half: 178, roundness: open ? 24 : 7)
    }

    /// The space the part fills, for depth sorting.
    public var volume: [DepthVolume] {
        let k = max(capCount - 1, 0), n = sections.count - 1 - k, step = max(1, (n - k) / 4)
        var out: [DepthVolume] = [], i = k
        while i < n { let j = min(i + step, n); out.append(.slab(sections[i], sections[j])); i = j }
        return out
    }
}

/// An area on the skin of a ``Loft``: a range along the part and an angle around it.
public struct SkinArea: Sendable {
    public var t: ClosedRange<Double>
    /// Degrees around the part: 0 = front, 90 = lateral, 180 = back, -90 = medial. `centerEnd` is the value at the far end.
    public var center: Double, centerEnd: Double
    public var half: Double
    /// 2 = an ellipse, 4 = nearly a rectangle.
    public var roundness: Double
    public init(_ t: ClosedRange<Double>, center: Double, end: Double? = nil, half: Double, roundness: Double = 2.6) {
        self.t = t; self.center = center; self.centerEnd = end ?? center; self.half = half; self.roundness = roundness
    }
    func width(_ u: Double) -> Double { pow(max(0, 1 - pow(abs(2 * u - 1), roundness)), 1 / roundness) }
}

/// The body around a pose: one ``Loft`` for each ``BodyPart``.
public struct BodyForm: Sendable {
    public let pose: Pose
    private let lofts: [BodyPart: Loft]
    public subscript(_ p: BodyPart) -> Loft { lofts[p]! }

    /// - Parameter bulk: scales the thickness of all parts (1 = an athletic adult).
    public init(_ pose: Pose, bulk: Double = 1) {
        self.pose = pose
        var all: [BodyPart: Loft] = [:]
        for p in BodyPart.all { all[p] = Self.loft(p, pose, bulk) }
        lofts = all
    }

    /// t (metres), half width, half depth, shift to the front, shift outwards.
    typealias Station = (Double, Double, Double, Double, Double)

    static func stations(_ part: BodyPart, _ pose: Pose) -> [Station] {
        switch part {
        case .trunk:
            [(-0.085, 0.120, 0.090, -0.004, 0), (-0.03, 0.150, 0.104, -0.004, 0), (0.03, 0.160, 0.110, -0.006, 0),
             (0.10, 0.145, 0.098, 0, 0), (0.17, 0.134, 0.092, 0.006, 0), (0.25, 0.142, 0.100, 0.008, 0),
             (0.33, 0.160, 0.114, 0.006, 0), (0.40, 0.172, 0.118, 0.004, 0), (0.45, 0.166, 0.104, 0, 0),
             (0.485, 0.130, 0.082, -0.004, 0), (0.51, 0.085, 0.062, -0.006, 0)]
        case .neck: [(-0.03, 0.062, 0.060, 0, 0), (0.03, 0.054, 0.056, 0, 0), (0.09, 0.052, 0.056, 0.002, 0), (0.12, 0.050, 0.054, 0.004, 0)]
        case .head: [(-0.012, 0.040, 0.044, 0.044, 0), (0.03, 0.056, 0.070, 0.026, 0), (0.075, 0.069, 0.088, 0.012, 0),
                     (0.12, 0.075, 0.097, 0.004, 0), (0.15, 0.074, 0.096, 0.002, 0)]
        case .yoke: [(-0.02, 0.048, 0.046, -0.004, 0), (0.05, 0.046, 0.046, -0.006, 0), (0.12, 0.049, 0.049, -0.002, 0), (0.17, 0.052, 0.053, 0, 0)]
        case .glute: [(0.0, 0.068, 0.062, 0, 0), (0.05, 0.080, 0.076, 0, 0), (0.10, 0.078, 0.070, 0, 0)]
        case .deltoid: [(-0.005, 0.052, 0.056, 0, 0.004), (0.04, 0.057, 0.060, 0, 0.006), (0.09, 0.052, 0.054, 0, 0.005), (0.15, 0.042, 0.043, 0, 0.002)]
        case .upperArm: [(0.0, 0.045, 0.048, 0, 0), (0.08, 0.044, 0.050, 0, 0), (0.15, 0.044, 0.052, 0.002, 0), (0.22, 0.041, 0.046, 0, 0),
                         (0.30, 0.038, 0.037, 0, 0)]
        case .forearm: [(0.0, 0.038, 0.037, 0, 0), (0.05, 0.044, 0.042, 0.002, 0), (0.10, 0.043, 0.040, 0.002, 0), (0.18, 0.033, 0.030, 0, 0),
                        (0.26, 0.026, 0.023, 0, 0)]
        case .hand(let s):
            pose.flatHands.contains(s)
                ? [(-0.01, 0.027, 0.022, 0, 0), (0.05, 0.040, 0.016, 0, 0), (0.10, 0.042, 0.013, 0, 0), (0.165, 0.032, 0.010, 0, 0)]
                : [(-0.01, 0.027, 0.024, 0, 0), (0.03, 0.036, 0.028, 0, 0), (0.07, 0.043, 0.036, 0, 0), (0.095, 0.041, 0.034, 0, 0)]
        case .thigh: [(-0.02, 0.080, 0.090, 0, 0), (0.06, 0.088, 0.096, 0, 0.002), (0.16, 0.083, 0.092, 0.004, 0.002), (0.28, 0.070, 0.077, 0.004, 0),
                      (0.38, 0.056, 0.060, 0.002, 0), (0.435, 0.052, 0.055, 0.004, 0)]
        case .shin: [(0.0, 0.051, 0.054, 0.002, 0), (0.06, 0.052, 0.055, -0.006, 0), (0.13, 0.056, 0.058, -0.012, 0), (0.22, 0.049, 0.050, -0.008, 0),
                     (0.33, 0.036, 0.038, -0.002, 0), (0.43, 0.034, 0.038, 0, 0)]
        case .foot: [(0.0, 0.032, 0.036, 0, 0), (0.06, 0.036, 0.042, 0.006, 0), (0.12, 0.042, 0.032, -0.003, 0), (0.18, 0.047, 0.024, -0.011, 0.002),
                     (0.225, 0.044, 0.017, -0.017, 0.002)]
        }
    }

    private static func loft(_ part: BodyPart, _ pose: Pose, _ bulk: Double) -> Loft {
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
                                halfWidth: v.1 * bulk * k, halfDepth: v.2 * bulk * k)
        }
        let r0 = min(st[0].1, st[0].2) * bulk * capLength(part).0, r1 = min(st[st.count - 1].1, st[st.count - 1].2) * bulk * capLength(part).1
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
        case .trunk: (0.45, 0.3)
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
            let front = perpendicular(rotate(perpendicular(c.front, to: rest), around: axis, degrees: a), to: arm)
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
