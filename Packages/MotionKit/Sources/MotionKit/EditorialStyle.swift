import Foundation

/// Editorial line figure: a confident outline around a quiet fill, a hint of volume, working muscles as solid accent
/// shapes, thin equipment and a faint dotted trace of where the hands travel.
public struct EditorialStyle: FigureStyle {
    public let name = "editorial"
    public var equipment = EquipmentPainter()
    public var showsTrace = true
    public init() {}

    public func items(for scene: MotionScene, in view: Projector) -> [DrawItem] {
        let body = BodyForm(scene.pose)
        // Line width: follows the size of the picture, but never gets thinner than a hairline or heavy.
        let line = clamp(0.0095 * view.pointsPerMetre, 0.6, 2.4)
        let pen = Pen(body: body, scene: scene, view: view, line: line)

        var out = [CapsuleStyle.floor(scene, in: view)]
        // One outline under the whole figure: the union of the parts, without seams at the joints.
        out.append(DrawItem("silhouette", volume: [], isBackdrop: true, shapes: BodyPart.all.map {
            Shape2D(body[$0].outline(in: view), .line, stroke: line * 2)
        }))
        out += equipment.items(for: scene.equipment.map(Self.slim), in: view)

        // Where the rim of a part starts and ends: none inside joints.
        out.append(pen.item("trunk", [.yoke(.left), .yoke(.right), .trunk]) { p, t in
            p == .trunk ? smoothstep(0.04, 0.12, t) * smoothstep(0.42, 0.34, t) : 0
        })
        for s in Side.allCases {
            out.append(pen.item("\(s.rawValue)-glute", [.glute(s)], lift: 0.022 + 0.022 * smoothstep(20, 90, scene.pose.flexion(hip: s))) { _, _ in 0 })
        }
        out.append(pen.item("neck", [.neck]) { _, _ in 0 })
        out.append(pen.item("head", [.head]) { _, t in smoothstep(0.02, 0.07, t) })
        for s in Side.allCases {
            let n = s.rawValue
            out.append(pen.item("\(n)-upperArm", [.upperArm(s), .deltoid(s)]) { p, t in
                p == .upperArm(s) ? smoothstep(0.04, 0.12, t) * smoothstep(0.31, 0.25, t) : 0
            })
            out.append(pen.item("\(n)-forearm", [.forearm(s)]) { _, t in smoothstep(0.01, 0.08, t) })
            out.append(pen.item("\(n)-hand", [.hand(s)], lift: 0.045) { _, t in smoothstep(0.0, 0.03, t) })
            out.append(pen.item("\(n)-thigh", [.thigh(s)]) { _, t in smoothstep(0.09, 0.2, t) * smoothstep(0.45, 0.37, t) })
            out.append(pen.item("\(n)-shin", [.shin(s)]) { _, t in smoothstep(0.03, 0.11, t) })
            out.append(pen.item("\(n)-foot", [.foot(s)]) { _, _ in 1 })
        }
        // In a list row the dots would only be noise.
        if showsTrace, min(view.size.x, view.size.y) >= 90 { out += trace(scene, in: view, line: line) }
        return out
    }

    /// Frame tubes drawn thinner than they are built, so the machine stays behind the lifter in the eye.
    private static func slim(_ e: Equipment) -> Equipment {
        guard e.kind == .frame, case .box(let f, let h, let round) = e.solid else { return e }
        // The long side keeps its length.
        let long = max(h.x, h.y, h.z)
        func thin(_ x: Double) -> Double { x >= long ? x : x * 0.62 }
        return Equipment(.frame, .box(f, half: V3(thin(h.x), thin(h.y), thin(h.z)), round: round * 0.62))
    }

    /// Dots along the way of each working hand, with an arrow at the turning point.
    private func trace(_ scene: MotionScene, in view: Projector, line: Double) -> [DrawItem] {
        scene.handPaths.enumerated().compactMap { n, path in
            let p = path.map { view($0) }
            guard p.count > 2 else { return nil }
            let lengths = zip(p, p.dropFirst()).map { length($1 - $0) }
            let total = lengths.reduce(0, +)
            // A path that runs towards the viewer says nothing.
            guard total > 0.13 * view.pointsPerMetre else { return nil }
            func at(_ d: Double) -> (V2, V2) {
                var rest = d
                var i = 0
                while i < lengths.count - 1, rest > lengths[i] { rest -= lengths[i]; i += 1 }
                let dir = (p[i + 1] - p[i]) / max(lengths[i], 1e-9)
                return (p[i] + dir * rest, dir)
            }
            let step = max(line * 3.6, 3), count = max(2, Int(total / step))
            var dots = VectorPath()
            for i in 0..<count { dots = dots + .circle(at(total * Double(i) / Double(count)).0, line * 0.7) }
            let (tip, dir) = at(total), side = V2(-dir.y, dir.x), a = line * 3
            let head = VectorPath.polyline([tip - dir * a + side * (a * 0.8), tip, tip - dir * a - side * (a * 0.8)])
            return DrawItem("trace-\(n)", volume: path.indices.dropLast().map { .capsule(path[$0], 0.01, path[$0 + 1], 0.01) }, lift: 3,
                            shapes: [Shape2D(dots, .line, opacity: 0.45), Shape2D(head, .line, opacity: 0.6, stroke: line)])
        }
    }

    private struct Pen {
        let body: BodyForm, scene: MotionScene, view: Projector
        let line: Double

        func item(_ id: String, _ parts: [BodyPart], lift: Double = 0, rim: (BodyPart, Double) -> Double) -> DrawItem {
            let lofts = parts.map { body[$0] }
            let width = line / view.pointsPerMetre
            var shapes: [Shape2D] = []
            // The line around this part, where it crosses something else.
            for l in lofts where l.sections.contains(where: { rim(l.part, $0.t) > 0.05 }) {
                shapes.append(Shape2D(l.grown { (width + 0.002) * rim(l.part, $0) - 0.002 }.outline(in: view), .line))
            }
            for l in lofts {
                let shoe = if case .foot = l.part { true } else { false }
                if case .glute = l.part { continue }
                shapes.append(Shape2D(l.outline(in: view), shoe ? .cloth : .body))
            }
            // Volume: one narrow shade on the side away from the light.
            let a = view.axes, light = normalize(a.up * 0.7 - a.right * 0.65 + a.toward * 0.35)
            for l in lofts {
                switch l.part {
                case .neck, .yoke, .foot, .deltoid, .glute, .hand: continue
                default: break
                }
                let p = l.grown { _ in 0.001 }.patch(l.shadedSkin, in: view, awayFrom: light, threshold: -0.2)
                shapes.append(Shape2D(.smooth(p), .bodyShade))
            }
            // Shorts and hair make it a person and show which way he looks.
            for l in lofts {
                switch l.part {
                case .trunk: solid(l, l.range.lowerBound...0.085, .cloth, &shapes)
                case .glute: solid(l, l.range, .cloth, &shapes)
                case .thigh: solid(l, l.range.lowerBound...0.19, .cloth, &shapes)
                case .head:
                    area(l, SkinArea(0.035...l.range.upperBound, center: 180, half: 92, roundness: 5), .cloth, &shapes)
                    area(l, SkinArea(0.108...l.range.upperBound, center: 0, half: 178, roundness: 30), .cloth, &shapes)
                    solid(l, 0.165...l.range.upperBound, .cloth, &shapes)
                default: break
                }
            }
            for l in lofts {
                for m in MuscleMap.anchors(on: l.part).map(Self.broad) {
                    guard let role = scene.role(of: m.group, on: m.side) else { continue }
                    shapes.append(Shape2D(m.group == .chest ? pectoral(l, m.side) : m.path(on: body, in: view), role))
                }
            }
            return DrawItem(id, volume: lofts.flatMap(\.volume), lift: lift, shapes: shapes)
        }

        /// One wing per side reads better than the thin strips of the shared map.
        private static func broad(_ m: MuscleAnchor) -> MuscleAnchor {
            guard m.group == .back else { return m }
            var a = m
            let s = m.side.sign, upper = m.area.half < 20
            a.area = upper ? SkinArea(0.30...0.50, center: 170 * s, end: 163 * s, half: 17, roundness: 2.4)
                           : SkinArea(0.14...0.43, center: 162 * s, end: 137 * s, half: 34, roundness: 2.6)
            return a
        }

        /// A fan from the breastbone to the armpit; the shared patch looks like two round pads from the front.
        private func pectoral(_ l: Loft, _ side: Side) -> VectorPath {
            // (metres up the trunk, degrees from the front)
            let edge: [(Double, Double)] = [(0.452, 5), (0.462, 22), (0.458, 40), (0.442, 58), (0.420, 66), (0.392, 60),
                                            (0.366, 46), (0.350, 30), (0.348, 16), (0.358, 6), (0.390, 4), (0.425, 4)]
            // Points that turn away from the viewer slide round to the edge that is still visible.
            let points = edge.map { t, d in
                var a = d * side.sign
                for _ in 0..<24 {
                    let p = l.surface(t, a)
                    if dot(p.normal, view.viewer(from: p.point)) > 0 { return (view(p.point), true) }
                    a += a * side.sign < 90 ? 6 : -6
                }
                return (view(l.surface(t, a).point), false)
            }
            return points.contains { $0.1 } ? .smooth(points.map(\.0)) : VectorPath()
        }

        /// A whole piece of a part, from every angle (a patch would leave slivers where it is seen end-on).
        private func solid(_ l: Loft, _ t: ClosedRange<Double>, _ role: FillRole, _ shapes: inout [Shape2D]) {
            // Slightly larger, so no light fringe of the skin below shows around it.
            let points = l.grown { _ in 0.0025 }.sections.filter { t.contains($0.t) }.flatMap { s in (0..<14).map { view(s.point(Double($0) * 360 / 14)) } }
            shapes.append(Shape2D(.smooth(convexHull(points)), role))
        }

        private func area(_ l: Loft, _ a: SkinArea, _ role: FillRole, _ shapes: inout [Shape2D]) {
            let p = l.grown { _ in 0.001 }.patch(a, in: view)
            if p.count > 2 { shapes.append(Shape2D(.smooth(p), role)) }
        }
    }
}
