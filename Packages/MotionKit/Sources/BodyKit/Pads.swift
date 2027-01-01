import MotionKit

/// Moves the pads of a machine to meet a body. MotionKit's pads fit its one figure; this body may float over one or
/// sink into it.
public enum BodyPads {
    /// Metres to move a part, by its place in the equipment list. At most 3 cm, for a soft contact of 5 to 12 mm.
    /// Pads that also carry a hand, a foot or the neck slope stay. `moments`: the body and the equipment at the start,
    /// half way and at the turning point.
    public static func meet(_ moments: [(points: [SIMD3<Float>], equipment: [Equipment])]) -> [Int: SIMD3<Double>] {
        guard let first = moments.first else { return [:] }
        var out: [Int: SIMD3<Double>] = [:]
        for (i, part) in first.equipment.enumerated() {
            let stays = part.holds.contains {
                switch $0 {
                case .hand, .foot, .yoke: true
                default: false
                }
            }
            if part.kind != .pad || part.holds.isEmpty || stays { continue }
            var best = 9.0, at = SIMD3<Double>.zero, when = part.solid
            for m in moments {
                let solid = m.equipment[i].solid
                for p in m.points {
                    let point = SIMD3<Double>(p)
                    let q = distance(solid, point)
                    if q < best { best = q; at = point; when = solid }
                }
            }
            let move = best > -0.005 ? min(best + 0.006, 0.03) : best < -0.012 ? max(best + 0.012, -0.03) : 0
            if move == 0 { continue }
            out[i] = wayOut(when, at) * move
        }
        return out
    }

    /// Distance of a point to a solid; below 0 inside a box or a rod.
    static func distance(_ solid: Solid, _ p: SIMD3<Double>) -> Double {
        switch solid {
        case let .box(f, half, _):
            let d = p - f.origin
            let x: Double = abs(dot(d, f.side)) - half.x, y: Double = abs(dot(d, f.up)) - half.y, z: Double = abs(dot(d, f.front)) - half.z
            let q = SIMD3<Double>(x, y, z)
            let m = max(q.x, q.y, q.z)
            if m < 0 { return m }
            let o = SIMD3(max(q.x, 0), max(q.y, 0), max(q.z, 0))
            return dot(o, o).squareRoot()
        case let .rod(a, b, r), let .disc(a, b, r):
            let e: SIMD3<Double> = b - a, d: SIMD3<Double> = p - a
            let t: Double = min(max(dot(d, e) / dot(e, e), 0), 1), rest: SIMD3<Double> = d - e * t
            return dot(rest, rest).squareRoot() - r
        }
    }

    private static func wayOut(_ solid: Solid, _ p: SIMD3<Double>) -> SIMD3<Double> {
        switch solid {
        case let .box(f, half, _):
            // The thinnest side of the box; of equal ones the first.
            var axis = f.side, thin = half.x
            if half.y < thin { axis = f.up; thin = half.y }
            if half.z < thin { axis = f.front }
            return dot(p - f.origin, axis) < 0 ? -axis : axis
        case let .rod(a, b, _), let .disc(a, b, _):
            let e: SIMD3<Double> = b - a, d: SIMD3<Double> = p - a, along: Double = dot(d, e) / dot(e, e)
            let across: SIMD3<Double> = d - e * along, l: Double = dot(across, across).squareRoot()
            return across / (l == 0 ? 1 : l)
        }
    }
}

extension Equipment {
    /// The same part, moved.
    public func moved(by offset: SIMD3<Double>) -> Equipment {
        var e = self
        switch solid {
        case let .rod(a, b, r): e.solid = .rod(a + offset, b + offset, radius: r)
        case let .disc(a, b, r): e.solid = .disc(a + offset, b + offset, radius: r)
        case let .box(f, half, round):
            var g = f
            g.origin += offset
            e.solid = .box(g, half: half, round: round)
        }
        return e
    }

    /// Turned and moved with a body that leans.
    public func turned(by lean: AnatomyLife.Lean) -> Equipment {
        var e = self
        switch solid {
        case let .rod(a, b, r): e.solid = .rod(lean.apply(a), lean.apply(b), radius: r)
        case let .disc(a, b, r): e.solid = .disc(lean.apply(a), lean.apply(b), radius: r)
        case let .box(f, half, round):
            func way(_ v: SIMD3<Double>) -> SIMD3<Double> { lean.apply(v) - lean.offset }
            e.solid = .box(Frame(origin: lean.apply(f.origin), side: way(f.side), up: way(f.up), front: way(f.front)), half: half, round: round)
        }
        return e
    }
}

extension Solid {
    /// Its first point, as the movement gives it; the middle of a box.
    var start: SIMD3<Double> {
        switch self {
        case let .rod(a, _, _), let .disc(a, _, _): a
        case let .box(f, _, _): f.origin
        }
    }
}
