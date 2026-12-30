import Foundation

/// The plain drawing of the equipment. Styles can reuse it and only draw the body themselves.
public struct EquipmentPainter: Sendable {
    /// Draw the second tone (pad tops, plate faces).
    public var twoTone = true
    /// Thinnest line in points, so cables survive in small pictures.
    public var hairline = 0.9
    /// A plate that would hide the lifter (seen from the side, on the near side) turns to glass: this is its opacity then.
    public var glassOpacity = 0.14
    public init() {}

    public func items(for equipment: [Equipment], in view: Projector) -> [DrawItem] {
        equipment.enumerated().map { i, e in
            DrawItem("\(e.kind.rawValue)-\(i)", volume: [.solid(e.solid)], shapes: shapes(e, in: view))
        }
    }

    public func shapes(_ e: Equipment, in view: Projector) -> [Shape2D] {
        switch e.solid {
        case .rod(let a, let b, let r):
            let p = view.project(a), q = view.project(b)
            return [Shape2D(.capsule(p.xy, max(r * p.scale, hairline / 2), q.xy, max(r * q.scale, hairline / 2)), .equipment)]
        case .disc(let a, let b, let r):
            let f = Frame(origin: a, along: b - a, front: V3(0, 1, 0))
            func ring(_ c: V3, _ r: Double, _ n: Int = 48) -> [V2] {
                (0..<n).map { i in
                    let t = Double(i) * 2 * .pi / Double(n)
                    return view(c + (f.side * cos(t) + f.front * sin(t)) * r)
                }
            }
            func ellipse(_ c: V3, _ r: Double) -> VectorPath {
                let o = view(c)
                return .ellipse(center: o, a: view(c + f.side * r) - o, b: view(c + f.front * r) - o)
            }
            let hull = VectorPath.polygon(convexHull(ring(a, r) + ring(b, r)))
            let turned = dot(f.up, view.axes.toward), near = view.project((a + b) / 2).depth > 0.15
            let opacity = e.kind == .plate && near ? mix(1, glassOpacity, smoothstep(0.78, 0.92, abs(turned))) : 1
            var out = [Shape2D(hull, .equipment, opacity: opacity)]
            if opacity < 1 { out.append(Shape2D(hull, .equipment, opacity: min(1, (1 - opacity) * 1.4), stroke: max(1, 0.012 * view.pointsPerMetre))) }
            let facesB = dot(f.up, view.viewer(from: b)) > 0, face = facesB ? b : a
            if twoTone, r > 0.03, opacity > 0.9, abs(dot(f.up, view.viewer(from: face))) > 0.08 {
                out.append(Shape2D(ellipse(face, r * 0.84), .equipmentShade, opacity: opacity))
                if r > 0.1 { out.append(Shape2D(ellipse(face, r * 0.32), .equipment, opacity: opacity)) }
            }
            return out
        case .box(let f, let h, let round):
            // Silhouette: hull of the eight rounded corners.
            let core = V3(h.x - round, h.y - round, h.z - round)
            var pts: [V2] = []
            for c in Solid.box(f, half: core, round: 0).corners {
                let p = view.project(c)
                pts += (0..<12).map { p.xy + V2(cos(Double($0) * .pi / 6), sin(Double($0) * .pi / 6)) * (round * p.scale) }
            }
            var out = [Shape2D(.polygon(convexHull(pts)), .equipment)]
            if twoTone, e.kind == .pad {
                // The face that gets the light.
                let faces = [(V3(1, 0, 0), V3(0, h.y, 0), V3(0, 0, h.z)), (V3(0, 1, 0), V3(h.x, 0, 0), V3(0, 0, h.z)), (V3(0, 0, 1), V3(h.x, 0, 0), V3(0, h.y, 0))]
                let light = normalize(view.axes.up * 1.4 + view.axes.toward + V3(0, 0.6, 0))
                for (n, u, v) in faces {
                    for s in [1.0, -1.0] {
                        let d = f.direction(n * s), c = f.point(n * h * s)
                        guard dot(d, view.viewer(from: c)) > 0.05, dot(d, light) > 0.6 else { continue }
                        let i = 0.012
                        func q(_ a: Double, _ b: Double) -> V2 {
                            let lu = max(0, length(u) - i), lv = max(0, length(v) - i)
                            return view(c + f.direction(normalize(u) * (a * lu) + normalize(v) * (b * lv)))
                        }
                        let k = 0.86
                        out.append(Shape2D(.smooth([q(1, k), q(k, 1), q(-k, 1), q(-1, k), q(-1, -k), q(-k, -1), q(k, -1), q(1, -k)]), .equipmentShade))
                    }
                }
            }
            return out
        }
    }
}
