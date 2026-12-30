import Foundation

/// The plain drawing of the equipment. Styles can reuse it and only draw the body themselves.
public struct EquipmentPainter: Sendable {
    /// Draw the second tone (pad tops, plate faces, the lines of a weight stack).
    public var twoTone = true
    /// Thinnest line in points, so cables survive in small pictures.
    public var hairline = 0.9
    public init() {}

    public func items(for equipment: [Equipment], in view: Projector) -> [DrawItem] {
        let largest = equipment.map { if $0.kind == .plate, case .disc(_, _, let r) = $0.solid { r } else { 0 } }.max() ?? 0
        return equipment.enumerated().map { i, e in
            DrawItem("\(e.kind.rawValue)-\(i)", volume: [.solid(e.solid)], layer: .equipment, shapes: shapes(e, largestPlate: largest, in: view))
        }
    }

    public func shapes(_ e: Equipment, largestPlate: Double = 0, in view: Projector) -> [Shape2D] {
        switch e.solid {
        case .rod(let a, let b, let r):
            let p = view.project(a), q = view.project(b)
            return [Shape2D(.capsule(p.xy, max(r * p.scale, hairline / 2), q.xy, max(r * q.scale, hairline / 2)), .equipment)]
        case .disc(let a, let b, let r):
            let f = Frame(origin: a, along: b - a, front: V3(0, 1, 0))
            func ring(_ c: V3, _ r: Double, _ n: Int = 40) -> [V2] {
                (0..<n).map { i in
                    let t = Double(i) * 2 * .pi / Double(n)
                    return view(c + (f.side * cos(t) + f.front * sin(t)) * r)
                }
            }
            func ellipse(_ c: V3, _ r: Double) -> VectorPath {
                let o = view(c)
                return .ellipse(center: o, a: view(c + f.side * r) - o, b: view(c + f.front * r) - o)
            }
            // Seen from the side a plate would hide the lifter: its middle opens like an iris until the near one is a thin
            // ring and the others are gone.
            let side = e.kind == .plate ? smoothstep(0.90, 0.97, abs(dot(f.up, view.axes.toward))) : 0
            let stays = r >= largestPlate * 0.99 && view.project((a + b) / 2).depth > 0.1
            let hole = stays ? side * 0.94 : r < 0.05 && side > 0 ? 1 : min(1, side * 1.5)
            let hand = e.kind == .weight, tone = hand ? FillRole.handWeight : .equipment, light = hand ? FillRole.handWeightShade : .equipmentShade
            let facesB = dot(f.up, view.viewer(from: b)) > 0, face = facesB ? b : a
            guard hole < 0.995 else { return [] }
            func open(_ p: VectorPath) -> VectorPath {
                guard hole > 0.02 else { return p }
                // A hole turns the other way round. Both outlines are made the same way, so only the inner one is reversed.
                return p + .smooth(clockwise(ring(face, r * hole), false))
            }
            func clockwise(_ p: [V2], _ yes: Bool) -> [V2] {
                var area = 0.0
                for i in p.indices { let q = p[i], n = p[(i + 1) % p.count]; area += q.x * n.y - n.x * q.y }
                return (area > 0) == yes ? p : p.reversed()
            }
            // A thin gap around a dumbbell keeps its two heads apart, and the head from what is behind it.
            let rim = side > 0.02 ? ring(face, r) : convexHull(ring(a, r) + ring(b, r))
            var out = [Shape2D(open(.smooth(clockwise(rim, true))), tone)]
            if hand { out.insert(Shape2D(.smooth(clockwise(rim, true)), .gap, stroke: max(1.2, 0.012 * view.pointsPerMetre)), at: 0) }
            if twoTone, r > 0.03, abs(dot(f.up, view.viewer(from: face))) > (hand ? 0.25 : 0.08) {
                if hole < 0.82 { out.append(Shape2D(hole > 0.02 ? open(.smooth(clockwise(ring(face, r * 0.84), true))) : ellipse(face, r * (hand ? 0.74 : 0.84)), light)) }
                if r > 0.1, hole < 0.02 { out.append(Shape2D(ellipse(face, r * 0.32), .equipment)) }
            }
            if stays, side > 0 { out.append(Shape2D(.circle(view(face), max(1.5, 0.017 * view.pointsPerMetre)), .equipment)) }
            return out
        case .box(let f, let h, let round):
            // Silhouette: hull of the eight rounded corners.
            let core = V3(h.x - round, h.y - round, h.z - round)
            var pts: [V2] = []
            for c in Solid.box(f, half: core, round: 0).corners {
                let p = view.project(c), r = max(round * p.scale, hairline / 2)
                pts += Self.circle.map { p.xy + $0 * r }
            }
            var out = [Shape2D(.polygon(convexHull(pts)), .equipment)]
            guard twoTone, e.kind == .pad || e.kind == .stack else { return out }
            let faces = [(V3(1, 0, 0), V3(0, h.y, 0), V3(0, 0, h.z)), (V3(0, 1, 0), V3(h.x, 0, 0), V3(0, 0, h.z)), (V3(0, 0, 1), V3(h.x, 0, 0), V3(0, h.y, 0))]
            // The face that gets the light.
            let light = normalize(view.axes.up * 1.4 + view.axes.toward + V3(0, 0.6, 0))
            for (n, u, v) in faces {
                for s in [1.0, -1.0] {
                    let d = f.direction(n * s), c = f.point(n * h * s)
                    guard dot(d, view.viewer(from: c)) > 0.05 else { continue }
                    func q(_ a: Double, _ b: Double) -> V2 {
                        let lu = max(0, length(u) - 0.012), lv = max(0, length(v) - 0.012)
                        return view(c + f.direction(normalize(u) * (a * lu) + normalize(v) * (b * lv)))
                    }
                    if e.kind == .stack {
                        // The single plates of the stack.
                        guard n.y == 0 else { continue }
                        let count = max(2, Int((h.y * 2 / 0.05).rounded())), wide = n.x == 0
                        for i in 1..<count {
                            let y = Double(i) / Double(count) * 2 - 1
                            out.append(Shape2D(.polyline(wide ? [q(-1, y), q(1, y)] : [q(y, -1), q(y, 1)]), .equipmentShade, stroke: max(0.5, 0.007 * view.pointsPerMetre)))
                        }
                    } else if dot(d, light) > 0.6 {
                        let k = 0.86
                        out.append(Shape2D(.smooth([q(1, k), q(k, 1), q(-k, 1), q(-1, k), q(-1, -k), q(-k, -1), q(k, -1), q(1, -k)]), .equipmentShade))
                    }
                }
            }
            return out
        }
    }
    private static let circle = (0..<8).map { V2(cos((Double($0) + 0.5) * .pi / 4), sin((Double($0) + 0.5) * .pi / 4)) * 1.04 }
}
