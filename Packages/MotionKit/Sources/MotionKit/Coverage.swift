import Foundation

/// How much of every working muscle the user really sees, counted on the finished picture. A jump from one degree or one
/// moment to the next is what the eye notices as a flicker.
enum Coverage {
    /// Visible points per muscle, on a grid of `step` points.
    static func areas(_ prims: [Primitive], size: V2, step: Double = 1) -> [Muscle: Double] {
        let w = Int(size.x / step), h = Int(size.y / step), all = Muscle.allCases
        var grid = [UInt8](repeating: 0, count: w * h)
        for p in prims where p.opacity > 0.5 && p.item != "track" {
            let mark = p.muscle.flatMap { all.firstIndex(of: $0) }.map { UInt8($0 + 1) } ?? 0
            fill(p.path, w, h, step, line: p.stroke) { grid[$0] = mark }
        }
        var out: [Muscle: Double] = [:]
        for g in grid where g > 0 { out[all[Int(g) - 1], default: 0] += step * step }
        return out
    }

    private static func fill(_ path: VectorPath, _ w: Int, _ h: Int, _ step: Double, line: Double?, _ set: (Int) -> Void) {
        var edges: [(a: V2, b: V2)] = [], at = V2.zero, first = V2.zero
        func to(_ q: V2) { edges.append((at / step, q / step)); at = q }
        // A filled shape is always closed, a line only where it says so.
        func close() { if line == nil, at.x != first.x || at.y != first.y { to(first) } }
        for e in path.elements {
            switch e {
            case .move(let p): close(); at = p; first = p
            case .line(let p): to(p)
            case .quad(let p, let c):
                let a = at
                for i in 1...3 { let t = Double(i) / 3, s = 1 - t; to(a * (s * s) + c * (2 * s * t) + p * (t * t)) }
            case .cubic(let c, let d, let p):
                let a = at
                for i in 1...6 {
                    let t = Double(i) / 6, s = 1 - t
                    let u = a * (s * s * s) + c * (3 * s * s * t), v = d * (3 * s * t * t) + p * (t * t * t)
                    to(u + v)
                }
            case .close: to(first)
            }
        }
        close()
        guard let line else { return rows(edges, w, h, set) }
        // A line covers what is under it: every piece is a small rectangle.
        for e in edges where length(e.b - e.a) > 1e-9 {
            let d = e.b - e.a, n = V2(-d.y, d.x) * (line / step / 2 / length(d)), c = [e.a + n, e.b + n, e.b - n, e.a - n]
            rows((0..<4).map { (c[$0], c[($0 + 1) % 4]) }, w, h, set)
        }
    }

    private static func rows(_ edges: [(a: V2, b: V2)], _ w: Int, _ h: Int, _ set: (Int) -> Void) {
        var rows: [Int: [(x: Double, turn: Int)]] = [:]
        for e in edges where e.a.y != e.b.y {
            let up = e.b.y < e.a.y, a = up ? e.b : e.a, b = up ? e.a : e.b
            var y = max(0, Int((a.y - 0.5).rounded(.up)))
            while y < h, Double(y) + 0.5 < b.y {
                rows[y, default: []].append((a.x + (b.x - a.x) * (Double(y) + 0.5 - a.y) / (b.y - a.y), up ? -1 : 1)); y += 1
            }
        }
        for (y, cuts) in rows {
            var turn = 0, from = 0.0
            for c in cuts.sorted(by: { $0.x < $1.x }) {
                if turn == 0 { from = c.x }
                turn += c.turn
                guard turn == 0 else { continue }
                var x = max(0, Int((from - 0.5).rounded(.up)))
                while x < w, Double(x) + 0.5 < c.x { set(y * w + x); x += 1 }
            }
        }
    }
}

extension Inspector {
    /// The visible area of a working muscle may change fast (an arm swings in front of it) but never at once. A step that is
    /// much larger than its neighbours is looked at again in eight small steps: a real movement gets smaller with the step,
    /// a mistake in the drawing order does not.
    public static func steady(_ m: Movement, style: some FigureStyle, yaws: [Double], progress: [Double]) -> [String] {
        typealias Moment = (yaw: Double, u: Double)
        var out: [String] = []
        func areas(_ f: Moment) -> [Muscle: Double] {
            let view = Projector(fitting: m, camera: Camera(yaw: f.yaw, pitch: m.view.pitch), size: V2(300, 300))
            return Coverage.areas(MotionRenderer.primitives(m.scene(atProgress: f.u), style: style, in: view), size: view.size)
        }
        func series(_ frames: [Moment]) {
            let all = frames.map(areas)
            for muscle in m.primary + m.secondary {
                let a = all.map { $0[muscle] ?? 0 }, top = a.max() ?? 0, limit = max(50, top * 0.05)
                func step(_ i: Int) -> Double { a.indices.contains(i) && a.indices.contains(i - 1) ? abs(a[i] - a[i - 1]) : 0 }
                for i in 1..<max(a.count, 1) where step(i) > limit && step(i) > 2.5 * max(step(i - 1), step(i + 1)) {
                    let p = frames[i - 1], q = frames[i]
                    let fine = (0...8).map { k in areas((mix(p.yaw, q.yaw, Double(k) / 8), mix(p.u, q.u, Double(k) / 8)))[muscle] ?? 0 }
                    let jump = zip(fine, fine.dropFirst()).map { abs($1 - $0) }.max() ?? 0
                    guard jump > step(i) / 2 else { continue }
                    out.append("\(m.id): \(muscle) jumps from \(Int(a[i - 1])) to \(Int(a[i])) pt² (of \(Int(top))) between yaw \(short(p.yaw)), \(short(p.u * 100)) % and yaw \(short(q.yaw)), \(short(q.u * 100)) %")
                }
            }
        }
        if yaws.count > 2 { for u in progress { series(yaws.map { ($0, u) }) } }
        if progress.count > 2 { for y in yaws { series(progress.map { (y, $0) }) } }
        return out
    }
}
