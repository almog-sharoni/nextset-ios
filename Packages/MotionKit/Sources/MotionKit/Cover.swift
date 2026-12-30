import Foundation

/// The outline and the near surface of one body part on the screen. It answers how far a point of the skin is from being
/// hidden, as one number without jumps: so a muscle that runs under a neighbour keeps the same edge from every angle,
/// whatever is drawn first.
struct Cover {
    private struct Slab { var a: V2, za: Double, wa: Double, da: Double, ea: Double, b: V2, zb: Double, wb: Double, db: Double, eb: Double }
    private var slabs: [Slab] = []
    private let scale: Double
    private var lo = V2(1e9, 1e9), hi = V2(-1e9, -1e9)

    init(_ l: Loft, in view: Projector) {
        scale = view.pointsPerMetre
        let n = l.sections.count
        for i in stride(from: 0, to: n - 1, by: 2) {
            let a = l.sections[i], b = l.sections[min(i + 2, n - 1)], p = view.project(a.center), q = view.project(b.center)
            let d = q.xy - p.xy, len = length(d), k = len > 1e-6 ? V2(-d.y, d.x) / len : V2(1, 0)
            let across = view.axes.right * k.x - view.axes.up * k.y, along = view.axes.right * k.y + view.axes.up * k.x
            slabs.append(Slab(a: p.xy, za: p.depth, wa: a.reach(across) * p.scale, da: a.reach(view.axes.toward), ea: a.reach(along) * p.scale,
                              b: q.xy, zb: q.depth, wb: b.reach(across) * q.scale, db: b.reach(view.axes.toward), eb: b.reach(along) * q.scale))
            for (c, r) in [(p.xy, max(a.reach(across), a.reach(along)) * p.scale), (q.xy, max(b.reach(across), b.reach(along)) * q.scale)] {
                lo = V2(min(lo.x, c.x - r), min(lo.y, c.y - r)); hi = V2(max(hi.x, c.x + r), max(hi.y, c.y + r))
            }
        }
    }

    /// Metres on the screen from a point to the outline (negative inside) and from the near surface to the point
    /// (positive: the point is in front of it). `use` gets both for every slice that is near.
    private func each(_ p: V2, _ use: (_ outside: Double, _ surface: Double) -> Void) {
        for s in slabs {
            let ab = s.b - s.a, l = length(ab), q = p - s.a, u = l > 1e-9 ? ab / l : V2(1, 0)
            let x = dot(q, u), y = abs(q.x * u.y - q.y * u.x)
            func see(_ t: Double, _ past: Double, _ reach: Double) {
                let w = max(mix(s.wa, s.wb, t), 1e-6), k = y / w, m = past / max(reach, 1e-6), r = (k * k + m * m).squareRoot()
                use((r - 1) * w / scale, mix(s.za, s.zb, t) + mix(s.da, s.db, t) * max(0, 1 - r * r).squareRoot())
            }
            if x >= 0, x <= l, l > 1e-9 { see(x / l, 0, 1) }
            see(0, x, s.ea); see(1, x - l, s.eb)
        }
    }
    /// Metres from a screen point to the box around the part; 0 inside.
    private func away(_ p: V2) -> Double { length(V2(max(lo.x - p.x, p.x - hi.x, 0), max(lo.y - p.y, p.y - hi.y, 0))) / scale }
    /// Metres from a screen point to the outline; negative inside. Far outside a rough number is enough.
    func edge(_ p: V2) -> Double {
        let far = away(p)
        if far > 0.03 { return far }
        var best = Double.infinity
        each(p) { out, _ in best = min(best, out) }
        return best
    }
    /// Positive where a point can be seen past this part, negative where it is hidden. The part has to stand in front of the point
    /// by more than `give` metres to hide it.
    func clearance(_ p: Projected, give: Double) -> Double {
        let far = away(p.xy)
        if far > 0.03 { return far }
        var best = Double.infinity
        each(p.xy) { out, z in best = min(best, max(out, p.depth - z + give)) }
        return best
    }
}
