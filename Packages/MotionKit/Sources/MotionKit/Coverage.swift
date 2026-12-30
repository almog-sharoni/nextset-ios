import Foundation

/// How much of every working muscle the user really sees, counted on the finished picture. A jump from one degree or one
/// moment to the next is what the eye notices as a flicker.
enum Coverage {
    /// Visible points per muscle, on a grid of `step` points.
    static func areas(_ prims: [Primitive], size: V2, step: Double = 1) -> [Muscle: Double] {
        let w = Int(size.x / step), h = Int(size.y / step), all = Muscle.allCases
        var grid = [UInt8](repeating: 0, count: w * h)
        for p in prims where p.stroke == nil && p.opacity > 0.5 && p.item != "track" {
            let mark = p.muscle.flatMap { all.firstIndex(of: $0) }.map { UInt8($0 + 1) } ?? 0
            fill(p.path, w, h, step) { grid[$0] = mark }
        }
        var out: [Muscle: Double] = [:]
        for g in grid where g > 0 { out[all[Int(g) - 1], default: 0] += step * step }
        return out
    }

    private static func fill(_ path: VectorPath, _ w: Int, _ h: Int, _ step: Double, _ set: (Int) -> Void) {
        var edges: [(a: V2, b: V2)] = [], at = V2.zero, first = V2.zero
        func to(_ q: V2) { edges.append((at / step, q / step)); at = q }
        for e in path.elements {
            switch e {
            case .move(let p): if at.x != first.x || at.y != first.y { to(first) }; at = p; first = p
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
    /// The visible area of a working muscle may change fast (a plate moves in front of it) but never at once: a step that is
    /// much larger than the steps before and after it is a mistake in the drawing order.
    public static func steady(_ m: Movement, style: some FigureStyle, yaws: [Double], progress: [Double]) -> [String] {
        var out: [String] = []
        func series(_ frames: [(yaw: Double, u: Double)], from first: Int = 1) {
            let areas = frames.map { f -> [Muscle: Double] in
                let view = Projector(fitting: m, camera: Camera(yaw: f.yaw, pitch: m.view.pitch), size: V2(300, 300))
                return Coverage.areas(MotionRenderer.primitives(m.scene(atProgress: f.u), style: style, in: view), size: view.size)
            }
            for muscle in m.primary + m.secondary {
                let a = areas.map { $0[muscle] ?? 0 }, top = a.max() ?? 0
                guard a.count > 2, top > 0 else { continue }
                func step(_ i: Int) -> Double { a.indices.contains(i) && a.indices.contains(i - 1) ? abs(a[i] - a[i - 1]) : 0 }
                for i in first..<a.count where step(i) > max(80, top * 0.08) && step(i) > 2.5 * max(step(i - 1), step(i + 1)) {
                    out.append("\(m.id): \(muscle) jumps from \(Int(a[i - 1])) to \(Int(a[i])) pt² (of \(Int(top))) at yaw \(short(frames[i].yaw)), \(Int((frames[i].u * 100).rounded())) %")
                }
            }
        }
        if yaws.count > 2 { for u in progress { series(yaws.map { ($0, u) }) } }
        // A straight leg or arm starts to bend at once, so the first step of the loop may be large.
        if progress.count > 2 { for y in yaws { series(progress.map { (y, $0) }, from: 2) } }
        return out
    }
}
