import Foundation

/// The look of the app: a confident outline around a quiet fill, a hint of volume, working muscles as solid accent
/// shapes, equipment without outlines and one thin motion path beside the lifter.
public struct EditorialStyle: FigureStyle {
    public let name = "editorial"
    public var equipment = EquipmentPainter()
    public var showsTrack = true
    public init() {}

    /// Where the shorts end on the trunk and on the thigh (metres along the part).
    static let waist = 0.075, hem = 0.165

    public func items(for scene: MotionScene, in view: Projector) -> [DrawItem] {
        let body = BodyForm(scene.pose)
        // Line width: follows the size of the picture, but never gets thinner than a hairline or heavy.
        let line = clamp(0.0095 * view.pointsPerMetre, 0.75, 2.4)
        let small = min(view.size.x, view.size.y) < Projector.smallSize
        let pen = Pen(body: body, scene: scene, view: view, line: line, fine: !small)

        var out: [DrawItem] = []
        if !small {
            out.append(CapsuleStyle.floor(scene, in: view))
            if showsTrack { out += track(scene, in: view, line: line) }
        }
        // One outline under the whole figure: the union of the parts, without seams at the joints.
        out.append(DrawItem("silhouette", layer: .underFigure, shapes: BodyPart.all.map {
            Shape2D(body[$0].outline(in: view), .line, stroke: line * 2)
        }))
        out += equipment.items(for: scene.equipment, in: view)

        // The numbers say where the rim of a part starts and ends: there is none inside a joint.
        // A curled back bends the outline of the part; its rim then ends lower, or it shows as dark slivers above the shoulders.
        let curl = smoothstep(20, 40, scene.pose.spineFlexion)
        out.append(pen.item("trunk", [.yoke(.left), .yoke(.right), .trunk]) { p, t in
            p == .trunk ? smoothstep(0.02, 0.10, t) * smoothstep(mix(0.43, 0.32, curl), mix(0.35, 0.22, curl), t) : 0
        })
        // Seen from the head end (lying on a bench) the trunk is in front.
        let below = smoothstep(0.75, 0.3, dot(scene.pose.hips.up, view.axes.toward))
        for s in Side.allCases {
            // The seat lies over the thigh from behind and in a fold, not from the front of a standing lifter.
            let folded = smoothstep(20, 90, scene.pose.flexion(hip: s))
            let behind = smoothstep(-0.5, 0.2, -dot(scene.pose.hips.front, view.axes.toward))
            out.append(pen.item("\(s.rawValue)-glute", [.glute(s)], lift: mix(-0.08, -0.02, below) + below * (0.042 * max(behind, folded) + 0.022 * folded + 0.06 * behind)) { _, _ in 0 })
        }
        out.append(pen.item("neck", [.neck]) { _, _ in 0 })
        out.append(pen.head())
        for s in Side.allCases {
            let n = s.rawValue
            out.append(pen.item("\(n)-upperArm", [.upperArm(s), .deltoid(s)], joint: (scene.pose[.shoulder(s)], "trunk")) { p, t in
                p == .upperArm(s) ? smoothstep(0.05, 0.13, t) * smoothstep(0.31, 0.25, t) : 0
            })
            out.append(pen.item("\(n)-forearm", [.forearm(s)]) { _, t in smoothstep(0.0, 0.07, t) })
            out.append(pen.hand(s))
            out.append(pen.item("\(n)-thigh", [.thigh(s)], lift: -0.08 * (1 - below), joint: (scene.pose[.hip(s)], "trunk")) { _, t in smoothstep(0.09, 0.2, t) * smoothstep(0.45, 0.37, t) })
            out.append(pen.item("\(n)-shin", [.shin(s)]) { _, t in smoothstep(0.02, 0.10, t) })
            out.append(pen.item("\(n)-foot", [.foot(s)]) { _, _ in 1 })
        }
        return out
    }

    /// The way of the weight: a thin line with a tick at both ends and a dot that travels with the repetition.
    private func track(_ scene: MotionScene, in view: Projector, line: Double) -> [DrawItem] {
        let (points, strength) = scene.track.placed(for: view)
        guard points.count > 1, strength > 0.02 else { return [] }
        let p = points.map { view($0) }, half = 0.028 * view.pointsPerMetre
        func tick(_ at: V2, _ to: V2) -> VectorPath {
            let d = to - at, l = max(length(d), 1e-9), n = V2(-d.y, d.x) / l * half
            return .polyline([at - n, at + n])
        }
        return [DrawItem("track", layer: .backdrop, shapes: [
            Shape2D(.polyline(p), .line, opacity: 0.35 * strength, stroke: max(0.75, line * 0.6)),
            Shape2D(tick(p[0], p[1]) + tick(p[p.count - 1], p[p.count - 2]), .line, opacity: 0.55 * strength, stroke: max(0.75, line * 0.8)),
            Shape2D(.circle(view(scene.track.point(scene.progress, on: points)), max(2, 0.018 * view.pointsPerMetre)), .line, opacity: 0.8 * strength)
        ])]
    }

    private struct Pen {
        let body: BodyForm, scene: MotionScene, view: Projector
        let line: Double
        /// Small anatomy: finger lines, spine, edge of the chest.
        let fine: Bool
        /// Outlines of the parts that run into each other, and their working muscles.
        private var covers: [BodyPart: Cover] = [:], found: [BodyPart: [Area]] = [:]
        init(body: BodyForm, scene: MotionScene, view: Projector, line: Double, fine: Bool) {
            self.body = body; self.scene = scene; self.view = view; self.line = line; self.fine = fine
            let parts = BodyPart.all.filter { p in switch p { case .trunk, .neck, .yoke, .glute, .thigh, .deltoid, .upperArm: true; default: false } }
            for p in parts { covers[p] = Cover(body[p], in: view) }
            for p in parts { found[p] = areas(p) }
        }
        var width: Double { line / view.pointsPerMetre }
        var light: V3 { let a = view.axes; return normalize(a.up * 0.7 - a.right * 0.65 + a.toward * 0.35) }

        func item(_ id: String, _ parts: [BodyPart], lift: Double = 0, joint: (at: V3, on: String)? = nil, rim: (BodyPart, Double) -> Double) -> DrawItem {
            let lofts = parts.map { body[$0] }
            var shapes: [Shape2D] = []
            // The line around this part, where it crosses something else.
            for l in lofts {
                if let r = l.rim(width, { rim(l.part, $0) }) { shapes.append(Shape2D(r.outline(in: view), .line)) }
            }
            for l in lofts { paint(l, &shapes) }
            muscles(lofts.map(\.part), &shapes)
            return DrawItem(id, volume: lofts.flatMap(\.volume), lift: lift, joint: joint, layer: .figure, shapes: shapes)
        }

        /// The working muscles on the skin. At the hips three parts run into each other (trunk, seat, thigh), all in the same
        /// shorts, and at the shoulder three (trunk, neck, shoulder cap). Every item there draws the muscles of its neighbours as well, as far as they can really be seen: the picture
        /// is then the same whichever comes first, and the shorts never cover a working muscle.
        private func muscles(_ parts: [BodyPart], _ shapes: inout [Shape2D]) {
            var all: [Area] = []
            for p in parts {
                switch p {
                case .trunk: all += Side.allCases.flatMap { own(.glute($0)) + own(.thigh($0)) + areas(.deltoid($0), within: [.trunk, .yoke($0)]) }
                case .glute(let s): all += own(.thigh(s)) + own(.trunk).filter { [.abs, .lowerBack].contains($0.muscle) }
                case .thigh(let s): all += own(.glute(s)) + own(.trunk).filter { [.abs, .lowerBack].contains($0.muscle) }
                case .deltoid(let s): all += areas(.trunk, within: [p, .upperArm(s)])
                case .neck: all += areas(.trunk, within: [.neck]) + Side.allCases.flatMap { areas(.deltoid($0), within: [.neck]) }
                default: break
                }
            }
            all += parts.flatMap(own)
            // Always in the same order, so an overlap looks the same in every item.
            for m in Muscle.allCases.reversed() { for f in all where f.muscle == m { shapes.append(Shape2D(f.path, f.role, muscle: m)) } }
        }
        private func own(_ p: BodyPart) -> [Area] { found[p] ?? areas(p) }
        typealias Area = (muscle: Muscle, role: FillRole, path: VectorPath)
        /// The visible muscles of one part; with `within` only what lies inside the outline of other parts.
        private func areas(_ p: BodyPart, within: [BodyPart] = []) -> [Area] {
            let all = MuscleMap.on(p).compactMap { m in scene.role(of: m.muscle, on: m.side).map { (m, $0) } }
                // Of a shoulder or the neck only the muscles of the trunk that reach it.
                .filter { within.isEmpty || p != .trunk || [.chest, .lats, .midBack].contains($0.0.muscle) && (within[0].side == nil || $0.0.side == within[0].side) }
            guard !all.isEmpty else { return [] }
            let near = neighbours(p).compactMap { n in covers[n.part].map { ($0, n.give) } }, inside = within.compactMap { covers[$0] }
            let skin = body[p].grown { _ in 0.0012 }
            func clear(_ q: Projected) -> Double {
                var c = inside.isEmpty ? Double.infinity : 0.003 - (inside.map { $0.edge(q.xy) }.min() ?? 0)
                for (cover, give) in near where c > -0.03 { c = min(c, cover.clearance(q, give: give)) }
                return c
            }
            return all.compactMap { m, role in
                let path: VectorPath
                if case .glute(let s) = p {
                    let folded = smoothstep(30, 105, scene.pose.flexion(hip: s)), hips = scene.pose.hips
                    let back = normalize(-hips.front - hips.up * folded)
                    path = skin.seat(folded: folded, in: view) { point, normal in
                        // The two halves end at the middle of the body and do not come round to the front.
                        min((hips.local(point).x * s.sign - 0.004) * 12, dot(normal, back) + 0.15, clear(view.project(point)) * 12)
                    }
                } else { path = skin.visible(m.region, in: view, clear: near.isEmpty ? nil : clear) }
                return path.isEmpty ? nil : (m.muscle, role, path)
            }
        }
        /// The parts that melt into a part, and how far (metres) one of them has to stand out to hide a muscle.
        private func neighbours(_ p: BodyPart) -> [(part: BodyPart, give: Double)] {
            switch p {
            case .trunk: return Side.allCases.flatMap { [(.glute($0), 0.03), (.thigh($0), 0.03), (.deltoid($0), 0.0), (.upperArm($0), 0.0)] }
            case .glute(let s):
                let behind = smoothstep(-0.35, 0.1, -dot(scene.pose.hips.front, view.axes.toward))
                return [(.trunk, mix(0.03, 0.2, behind)), (.thigh(s), 0.08)]
            case .thigh(let s): return [(.trunk, 0.03), (.glute(s), 0.06)]
            case .deltoid(let s): return [(.trunk, 0.02), (.neck, 0.01), (.yoke(s), 0.02)]
            default: return []
            }
        }

        /// Skin, shade and clothes of one part. A part with clothes is two bands; the far band is drawn first.
        private func paint(_ l: Loft, _ shapes: inout [Shape2D]) {
            let lo = l.range.lowerBound, hi = l.range.upperBound
            var bare: ClosedRange<Double>?
            switch l.part {
            case .foot, .glute: shapes.append(Shape2D(l.outline(in: view), .cloth)); return
            case .trunk: bare = EditorialStyle.waist...hi
            case .thigh: bare = EditorialStyle.hem...hi
            default: break
            }
            shapes.append(Shape2D(l.outline(in: view), .body))
            if let bare {
                let s = l.section(at: bare.lowerBound), axis = normalize(l.section(at: bare.lowerBound + 0.03).center - s.center)
                shapes.append(Shape2D(l.grown { _ in 0.0015 }.cut(lo...bare.lowerBound).hull(in: view), .cloth))
                if dot(axis, view.viewer(from: s.center)) > 0 { shapes.append(Shape2D(l.cut(bare).outline(in: view), .body)) }
            }
            switch l.part {
            case .neck, .yoke, .deltoid, .hand: return
            default: break
            }
            // Volume: one narrow shade on the side away from the light.
            let k = l.capCount, open = l.part == .trunk || l.part == .head
            let from = bare?.lowerBound ?? (open ? lo : l.sections[k].t), to = open ? hi : l.sections[l.sections.count - 1 - k].t
            shapes.append(Shape2D(l.grown { _ in 0.0012 }.shade(from...to, in: view, light: light, threshold: l.part == .trunk ? -0.36 : -0.25), .bodyShade))
            if l.part == .trunk, fine { anatomy(l, &shapes) }
        }

        /// Quiet lines that make a chest and a back of the trunk; not where a working muscle says it already.
        private func anatomy(_ l: Loft, _ shapes: inout [Shape2D]) {
            let skin = l.grown { _ in 0.0012 }
            func mark(_ rows: [SkinRegion.Row]) { shapes.append(Shape2D(skin.visible(SkinRegion(.trunk, rows), in: view), .bodyShade)) }
            let works = Set(scene.primary + scene.secondary)
            if !works.contains(.chest) {
                for s in [1.0, -1.0] {
                    let rows: [SkinRegion.Row] = [(0.318, 16, 34), (0.326, 7, 48), (0.334, 4, 57), (0.344, 3, 62)]
                    mark(s > 0 ? rows : rows.map { ($0.t, -$0.to, -$0.from) })
                }
            }
            mark([(0.12, 178.5, 181.5), (0.20, 177, 183), (0.38, 177, 183), (0.46, 178.5, 181.5)])
            if !works.contains(.abs) { mark([(0.10, -1, 1), (0.18, -2, 2), (0.28, -1.6, 1.6), (0.31, -0.6, 0.6)]) }
        }

        /// Head, soft short hair and the ears: which way he looks reads from every side, without a face.
        func head() -> DrawItem {
            let l = body[.head]
            var shapes = [Shape2D(l.rim(width) { smoothstep(0.0, 0.05, $0) }?.outline(in: view) ?? VectorPath(), .line)]
            // Hair stands a little off the scalp. Hairline: high on the forehead, in front of the ear, low on the neck.
            func hairline(_ a: Double) -> Double {
                let x = abs(a)
                if x < 40 { return mix(0.139, 0.149, smoothstep(5, 40, x)) }
                if x < 80 { return mix(0.149, 0.082, smoothstep(50, 80, x)) }
                return mix(0.082, 0.026, smoothstep(100, 138, x))
            }
            let hair = l.grown { 0.0065 * smoothstep(0.02, 0.09, $0) }
            func top(_ l: Loft) -> VectorPath {
                var p: [V2] = []
                for i in 0...7 {
                    let t = mix(0.150, l.range.upperBound, 1 - pow(1 - Double(i) / 7, 2))
                    for k in 0..<18 { let s = l.surface(t, Double(k) * 20); if dot(s.normal, view.viewer(from: s.point)) > -0.05 { p.append(view(s.point)) } }
                }
                return .smooth(convexHull(p))
            }
            let outer = hair.grown { _ in width }
            shapes += [Shape2D(outer.visible(above: hairline, from: 0.0, in: view), .line), Shape2D(top(outer), .line)]
            paint(l, &shapes)
            shapes += [Shape2D(hair.visible(above: hairline, from: 0.0, in: view), .cloth), Shape2D(top(hair), .cloth)]
            for s in [1.0, -1.0] {
                let ear = l.surface(0.066, 96 * s), up = pose[bone: .head].up
                let seen = dot(ear.normal, view.viewer(from: ear.point))
                guard fine, seen > 0.12 else { continue }
                let c = view(ear.point + ear.normal * 0.004), along = perpendicular(up, to: ear.normal), across = cross(along, ear.normal)
                let e = VectorPath.ellipse(center: c, a: view(ear.point + ear.normal * 0.004 + along * 0.022) - c, b: view(ear.point + ear.normal * 0.004 + across * 0.012) - c)
                // Without an outline: a ringed oval on dark hair looks like an eye.
                shapes.append(Shape2D(e, .bodyShade, opacity: smoothstep(0.12, 0.3, seen)))
            }
            return DrawItem("head", volume: l.volume, layer: .figure, shapes: shapes)
        }
        private var pose: Pose { scene.pose }

        /// A closed fist with the thumb around the handle, or a flat palm.
        func hand(_ s: Side) -> DrawItem {
            let l = body[.hand(s)], f = pose[bone: .hand(s)], flat = pose.flatHands.contains(s), a = view.axes.toward
            let out = flat ? f.side * -s.sign : normalize(pose.handle[s] ?? f.front)
            var fist = [Shape2D(l.rim(width) { smoothstep(-0.005, 0.03, $0) }?.outline(in: view) ?? VectorPath(), .line),
                        Shape2D(l.outline(in: view), .body)]
            let root = f.origin + f.up * 0.026 + out * 0.024
            let tip = f.origin + f.up * (flat ? 0.082 : 0.074) + out * (flat ? 0.054 : 0.030) + f.front * (flat ? 0 : 0.034)
            let p = view.project(root), q = view.project(tip)
            let thumb = [Shape2D(.capsule(p.xy, 0.0155 * p.scale + line * 0.9, q.xy, 0.0125 * q.scale + line * 0.9), .line),
                         Shape2D(.capsule(p.xy, 0.0155 * p.scale, q.xy, 0.0125 * q.scale), .body)]
            if fine, view.pointsPerMetre > 110 {
                // Lines between the fingers, around the handle.
                for x in [-0.021, 0.0, 0.021] {
                    var run: [V2] = [], best: [V2] = []
                    for i in 0...16 {
                        let t = flat ? 0 : radians(mix(-70, 150, Double(i) / 16))
                        let n: V3, at: V3
                        if flat {
                            n = -f.front; at = f.origin + f.up * mix(0.09, 0.17, Double(i) / 16) + f.side * x * 0.9 - f.front * 0.014
                        } else {
                            n = f.up * cos(t) + f.front * sin(t); at = f.origin + f.up * (0.074 + 0.046 * cos(t)) + f.front * (0.036 * sin(t)) + out * x
                        }
                        if dot(n, a) > 0.12 { run.append(view(at)) } else { if run.count > best.count { best = run }; run = [] }
                    }
                    if run.count > best.count { best = run }
                    if best.count > 3 { fist.append(Shape2D(.polyline(best), .line, opacity: 0.55, stroke: max(0.5, line * 0.45))) }
                }
            }
            let near = dot(tip - f.origin - f.up * 0.074, a) > 0
            return DrawItem("\(s.rawValue)-hand", volume: l.volume, lift: 0.045, layer: .figure, shapes: near ? fist + thumb : [fist[0]] + thumb + fist.dropFirst())
        }
    }
}
