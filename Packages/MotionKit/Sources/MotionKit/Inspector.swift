import Foundation

/// The automatic check of a movement: contact, grip, feet, clearance, joint angles and depth order. An empty list means
/// that everything holds. `motion-render --only check` prints the list, the tests fail on it.
public enum Inspector {
    /// How deep a body part may press into its pad, and how far it may be away (metres).
    static let press = 0.030, gap = 0.006
    /// How deep any other body part may go into equipment, and arms into the body.
    static let touch = 0.006, squeeze = 0.022

    /// Everything about the body and the equipment.
    public static func technique(_ m: Movement, steps: Int = 10) -> [String] {
        var out: [String] = []
        let start = m.scene(atProgress: 0)
        for i in 0...steps {
            let u = Double(i) / Double(steps), s = m.scene(atProgress: u), p = s.pose, body = BodyForm(p), spec = m.spec(atProgress: u)
            func note(_ t: String) { out.append("\(m.id) at \(Int(u * 100)) %: \(t)") }
            if p.miss > 0.0005 { note("a hand or foot misses its target by \(mm(p.miss))") }
            let skins = Dictionary(uniqueKeysWithValues: BodyPart.all.map { ($0, Skin(body[$0])) })

            // Grip: a bar or handle runs through every fist, along the hand.
            for side in Side.allCases where !p.flatHands.contains(side) {
                let g = p[.grip(side)], h = p.handle[side] ?? V3(1, 0, 0)
                let ok = s.equipment.contains { e in
                    guard case .rod(let a, let b, _) = e.solid, e.kind == .bar || e.kind == .handle else { return false }
                    return e.solid.distance(to: g) < 0 && min(angle(b - a, h), 180 - angle(b - a, h)) < 12
                }
                if !ok { note("no handle in the \(side.rawValue) hand") }
            }
            // Feet: flat on the floor, or on the plate that holds them; no sliding.
            for side in Side.allCases {
                let leg = spec[leg: side]
                guard leg.mode == .planted, leg.slope == 0 else { continue }
                if leg.heelLift == 0, max(abs(p[.heel(side)].y), abs(p[.ball(side)].y)) > 0.001 { note("\(side.rawValue) foot is not flat on the floor") }
                if length(p[.ball(side)] - start.pose[.ball(side)]) > 0.001 { note("\(side.rawValue) foot slides") }
            }
            // Healthy joints.
            for side in Side.allCases {
                for (name, value, range) in [("knee", p.flexion(knee: side), JointLimits.knee), ("elbow", p.flexion(elbow: side), JointLimits.elbow),
                                             ("hip", p.flexion(hip: side), JointLimits.hipFlexion), ("ankle", p.flexion(ankle: side), JointLimits.ankle)]
                where !range.contains(value) { note("the \(side.rawValue) \(name) bends to \(Int(value.rounded())), outside \(Int(range.lowerBound))...\(Int(range.upperBound))") }
            }
            // Contact and clearance.
            for (n, e) in s.equipment.enumerated() {
                for part in BodyPart.all {
                    if case .hand(let side) = part, e.kind == .bar || e.kind == .handle || e.kind == .cable, !p.flatHands.contains(side) { continue }
                    guard let skin = skins[part] else { continue }
                    if e.holds.contains(part) {
                        let d = skin.points.map(e.solid.distance).min() ?? 1
                        if d > gap { note("\(part.id) is \(mm(d)) away from \(e.kind.rawValue)-\(n)") }
                        if d < -press { note("\(part.id) is \(mm(-d)) deep in \(e.kind.rawValue)-\(n)") }
                    } else if !e.holds.contains(where: { neighbours(part, $0) }) {
                        guard e.solid.distance(to: skin.middle) < skin.reach else { continue }
                        let d = skin.points.map(e.solid.distance).min() ?? 1
                        if d < -touch { note("\(part.id) goes \(mm(-d)) into \(e.kind.rawValue)-\(n)") }
                    }
                }
            }
            // Arms and equipment do not go through the body.
            for side in Side.allCases {
                for (part, others) in [(BodyPart.forearm(side), [BodyPart.trunk, .head] + legs), (.hand(side), [.trunk, .head] + legs), (.upperArm(side), [.head])] {
                    guard let skin = skins[part] else { continue }
                    for o in others {
                        let d = skin.points.map { body[o].depth(of: $0) }.max() ?? 0
                        if d > squeeze { note("\(part.id) goes \(mm(d)) into \(o.id)") }
                    }
                }
            }
        }
        for t in m.targets {
            for u in t.at {
                let x = t.measure(m.pose(atProgress: u))
                if !t.range.contains(x) { out.append("\(m.id) at \(Int(u * 100)) %: \(t.name) is \(short(x)), not \(short(t.range.lowerBound))...\(short(t.range.upperBound))") }
            }
        }
        if !m.turn.contains(m.view.yaw) { out.append("\(m.id): the resting angle lies outside the range of turning") }
        return out
    }

    /// The drawing order: the nearest thing has to be drawn last where things overlap, and two things that keep overlapping
    /// must not swap from one picture to the next (that is what flickers).
    public static func depth(_ m: Movement, style: some FigureStyle, yaws: [Double], progress: [Double]) -> [String] {
        var out: [String] = [], last: Order?
        for y in yaws {
            for u in progress {
                let view = Projector(fitting: m, camera: Camera(yaw: y, pitch: m.view.pitch), size: V2(300, 300))
                let now = Order(style.items(for: m.scene(atProgress: u), in: view).filter { $0.layer == .figure || $0.layer == .equipment }, in: view)
                let at = "\(m.id), yaw \(Int(y)), \(Int(u * 100)) %"
                out += now.wrong().map { "\(at): \($0)" }
                if let last { out += last.swaps(now).map { "\(at): \($0)" } }
                last = now
            }
            if progress.count > 1 { last = nil }
        }
        return out
    }

    struct Order {
        let ids: [String], layers: [DrawItem.Layer], rank: [Int], scene: DepthSorter.Sorted
        private let points: [Int: [(item: Int, depth: Double)]]
        init(_ items: [DrawItem], in view: Projector) {
            ids = items.map(\.id); layers = items.map(\.layer); scene = DepthSorter.Sorted(items, in: view)
            var r = [Int](repeating: 0, count: items.count)
            for (k, i) in DepthSorter.order(items, in: view).order.enumerated() { r[i] = k }
            rank = r; points = Self.grid(scene, r, ids)
        }
        /// Pairs whose order can be seen: not two neighbours of the body that melt into each other.
        private func visible(_ i: Int, _ j: Int) -> Bool {
            guard layers[i] == .figure, layers[j] == .figure else { return true }
            return !melt(ids[i], ids[j])
        }
        /// Every 4 pt: the items there, drawn order first to last, with their depth.
        private static func grid(_ scene: DepthSorter.Sorted, _ rank: [Int], _ ids: [String]) -> [Int: [(item: Int, depth: Double)]] {
            var out: [Int: [(item: Int, depth: Double)]] = [:]
            for i in ids.indices.sorted(by: { rank[$0] < rank[$1] }) {
                let b = scene.bounds(i)
                guard b.lo.x < b.hi.x else { continue }
                for x in stride(from: (b.lo.x / 4).rounded(.up) * 4, through: b.hi.x, by: 4) {
                    for y in stride(from: (b.lo.y / 4).rounded(.up) * 4, through: b.hi.y, by: 4) {
                        if let d = scene.surface(i, V2(x, y)) { out[Int(x) * 10_000 + Int(y), default: []].append((i, d)) }
                    }
                }
            }
            return out
        }
        /// Where something is drawn over a thing that is really nearer.
        func wrong() -> [String] {
            var count: [[Int]: Int] = [:]
            for (_, stack) in points {
                guard let top = stack.last, let near = stack.max(by: { $0.depth < $1.depth }), near.item != top.item, near.depth - top.depth > 0.03 else { continue }
                if visible(top.item, near.item), scene.inFront(top.item, near.item) != 0 { count[[top.item, near.item], default: 0] += 1 }
            }
            return count.filter { $0.value >= 4 }.map { "\(ids[$0.key[1]]) should be in front of \(ids[$0.key[0]])" }.sorted()
        }
        /// Pairs that overlap in both pictures, change their order, and one of them is what the user sees there.
        func swaps(_ o: Order) -> [String] {
            guard ids == o.ids else { return [] }
            func seen(_ order: Order) -> [[Int]: Int] {
                var n: [[Int]: Int] = [:]
                for (_, stack) in order.points {
                    guard let top = stack.last else { continue }
                    for s in stack.dropLast() where visible(s.item, top.item) && order.scene.inFront(top.item, s.item) != 0 { n[[s.item, top.item], default: 0] += 1 }
                }
                return n
            }
            let a = seen(self), b = seen(o)
            return a.filter { $0.value >= 5 && (b[[$0.key[1], $0.key[0]]] ?? 0) >= 5 }.map { "\(ids[$0.key[0]]) and \(ids[$0.key[1]]) swap" }.sorted()
        }
        private func melt(_ a: String, _ b: String) -> Bool {
            func split(_ s: String) -> (String, String) { let p = s.split(separator: "-").map(String.init); return p.count == 2 ? (p[0], p[1]) : ("", p[0]) }
            let (sa, na) = split(a), (sb, nb) = split(b), names = Set([na, nb])
            guard sa == sb || sa.isEmpty || sb.isEmpty || names == ["glute"] || names == ["glute", "thigh"] else { return false }
            return [["trunk", "glute"], ["trunk", "thigh"], ["trunk", "neck"], ["trunk", "upperArm"], ["neck", "head"], ["neck", "upperArm"], ["glute", "thigh"], ["glute"],
                    ["upperArm", "forearm"], ["forearm", "hand"], ["thigh", "shin"], ["shin", "foot"]].contains(names)
        }
    }

    private static let legs: [BodyPart] = Side.allCases.flatMap { [.thigh($0), .shin($0)] }
    /// A part next to one that rests on a pad touches the pad too: hips on a seat, a knee on a bench.
    private static func neighbours(_ a: BodyPart, _ b: BodyPart) -> Bool {
        switch (a, b) {
        case (.thigh(let s), .glute(let t)), (.thigh(let s), .shin(let t)), (.foot(let s), .shin(let t)), (.shin(let s), .foot(let t)),
             (.forearm(let s), .hand(let t)), (.thigh(let s), .thigh(let t)): s == t
        case (.trunk, .glute), (.glute, .trunk), (.yoke, .trunk), (.neck, .trunk), (.deltoid, .trunk), (.neck, .head), (.upperArm, .trunk): true
        default: false
        }
    }
    private static func mm(_ x: Double) -> String { "\(Int((x * 1000).rounded())) mm" }
    private static func short(_ x: Double) -> String { String(format: abs(x) < 2 ? "%.3f" : "%.0f", x) }

    /// Points on the skin of one part.
    private struct Skin {
        var points: [V3], middle: V3, reach: Double
        init(_ l: Loft) {
            points = l.sections.enumerated().filter { $0.offset % 2 == 0 || $0.offset > 5 && $0.offset < l.sections.count - 6 }.flatMap { s in (0..<16).map { s.element.point(Double($0) * 22.5) } }
            let c = points.reduce(.zero, +) / Double(points.count)
            middle = c; reach = points.map { length($0 - c) }.max() ?? 0
        }
    }
}

extension Loft {
    /// Metres that a point lies under the skin, 0 outside.
    func depth(of p: V3) -> Double {
        var best: CrossSection?, near = Double.infinity
        for s in sections.dropFirst(capCount).dropLast(capCount) { let d = length(s.center - p); if d < near { near = d; best = s } }
        guard let s = best else { return 0 }
        let q = p - s.center, x = dot(q, s.lateral) / s.halfWidth, y = dot(q, s.front) / s.halfDepth, along = abs(dot(q, cross(s.lateral, s.front)))
        guard along < 0.03 else { return 0 }
        return max(0, (1 - (x * x + y * y).squareRoot()) * min(s.halfWidth, s.halfDepth))
    }
}
