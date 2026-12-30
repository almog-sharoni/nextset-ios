import Foundation

/// How much of every working muscle the user really sees, counted on the finished picture. A jump from one degree or one
/// moment to the next is what the eye notices as a flicker.
enum Coverage {
    /// Cells of the grid that can hold a muscle: x0..<x1, y0..<y1. Nothing outside it is counted, so nothing outside
    /// it has to be drawn.
    private struct Window { var x0 = Int.max, y0 = Int.max, x1 = 0, y1 = 0 }

    /// Visible points per muscle, on a grid of `step` points.
    static func areas(_ prims: [Primitive], size: V2, step: Double = 1) -> [Muscle: Double] {
        let w = Int(size.x / step), h = Int(size.y / step), all = Muscle.allCases
        let seen = prims.filter { $0.opacity > 0.5 && $0.item != "track" }
        var box = Window()
        for p in seen where p.muscle != nil {
            let b = cells(p, step)
            box = Window(x0: max(0, min(box.x0, b.x0)), y0: max(0, min(box.y0, b.y0)), x1: min(w, max(box.x1, b.x1)), y1: min(h, max(box.y1, b.y1)))
        }
        guard box.x0 < box.x1, box.y0 < box.y1 else { return [:] }
        var grid = [UInt8](repeating: 0, count: w * h), started = false
        for p in seen {
            // Before the first muscle there is nothing to hide.
            if p.muscle != nil { started = true } else if !started { continue }
            let b = cells(p, step)
            if b.x0 >= box.x1 || b.x1 <= box.x0 || b.y0 >= box.y1 || b.y1 <= box.y0 { continue }
            let mark = p.muscle.flatMap { all.firstIndex(of: $0) }.map { UInt8($0 + 1) } ?? 0
            fill(p.path, step, line: p.stroke, box) { y, from, to in for i in (y * w + from)..<(y * w + to) { grid[i] = mark } }
        }
        var count = [Int](repeating: 0, count: all.count + 1)
        for y in box.y0..<box.y1 { for i in (y * w + box.x0)..<(y * w + box.x1) { count[Int(grid[i])] += 1 } }
        var out: [Muscle: Double] = [:]
        for (i, m) in all.enumerated() where count[i + 1] > 0 { out[m] = Double(count[i + 1]) * step * step }
        return out
    }

    /// The cells a shape can touch (curves stay inside their control points).
    private static func cells(_ p: Primitive, _ step: Double) -> Window {
        var lo = V2(.infinity, .infinity), hi = V2(-.infinity, -.infinity)
        func see(_ q: V2) { lo = V2(min(lo.x, q.x), min(lo.y, q.y)); hi = V2(max(hi.x, q.x), max(hi.y, q.y)) }
        for e in p.path.elements {
            switch e {
            case .move(let a), .line(let a): see(a)
            case .quad(let a, let c): see(a); see(c)
            case .cubic(let c, let d, let a): see(c); see(d); see(a)
            case .close: break
            }
        }
        guard lo.x <= hi.x else { return Window(x0: 0, y0: 0, x1: 0, y1: 0) }
        let r = (p.stroke ?? 0) / 2
        return Window(x0: Int(((lo.x - r) / step).rounded(.down)), y0: Int(((lo.y - r) / step).rounded(.down)),
                      x1: Int(((hi.x + r) / step).rounded(.up)) + 1, y1: Int(((hi.y + r) / step).rounded(.up)) + 1)
    }

    private typealias Span = (_ y: Int, _ from: Int, _ to: Int) -> Void

    private static func fill(_ path: VectorPath, _ step: Double, line: Double?, _ box: Window, _ set: Span) {
        var edges: [(a: V2, b: V2)] = [], at = V2.zero, first = V2.zero
        edges.reserveCapacity(path.elements.count * 4)
        func to(_ q: V2) { edges.append((at / step, q / step)); at = q }
        // A filled shape is always closed, a line only where it says so.
        func close() { if line == nil, at.x != first.x || at.y != first.y { to(first) } }
        for e in path.elements {
            switch e {
            case .move(let p): close(); at = p; first = p
            case .line(let p): to(p)
            case .quad(let p, let c):
                let a = at
                var i = 1
                while i <= 3 { let t = Double(i) / 3, s = 1 - t; to(a * (s * s) + c * (2 * s * t) + p * (t * t)); i += 1 }
            case .cubic(let c, let d, let p):
                let a = at
                var i = 1
                while i <= 6 {
                    let t = Double(i) / 6, s = 1 - t
                    let u = a * (s * s * s) + c * (3 * s * s * t), v = d * (3 * s * t * t) + p * (t * t * t)
                    to(u + v); i += 1
                }
            case .close: to(first)
            }
        }
        close()
        guard let line else { return rows(edges, box, set) }
        // A line covers what is under it: every piece is a small rectangle.
        for e in edges where length(e.b - e.a) > 1e-9 {
            let d = e.b - e.a, n = V2(-d.y, d.x) * (line / step / 2 / length(d)), c = [e.a + n, e.b + n, e.b - n, e.a - n]
            rows([(c[0], c[1]), (c[1], c[2]), (c[2], c[3]), (c[3], c[0])], box, set)
        }
    }

    private static func rows(_ edges: [(a: V2, b: V2)], _ box: Window, _ set: Span) {
        var rows = [[(x: Double, turn: Int)]](repeating: [], count: box.y1 - box.y0)
        for e in edges where e.a.y != e.b.y {
            let up = e.b.y < e.a.y, a = up ? e.b : e.a, b = up ? e.a : e.b
            var y = max(box.y0, Int((a.y - 0.5).rounded(.up)))
            while y < box.y1, Double(y) + 0.5 < b.y {
                rows[y - box.y0].append((a.x + (b.x - a.x) * (Double(y) + 0.5 - a.y) / (b.y - a.y), up ? -1 : 1)); y += 1
            }
        }
        for (k, cuts) in rows.enumerated() where !cuts.isEmpty {
            var turn = 0, from = 0.0
            for c in cuts.sorted(by: { $0.x < $1.x }) {
                if turn == 0 { from = c.x }
                turn += c.turn
                guard turn == 0 else { continue }
                let lo = max(box.x0, Int((from - 0.5).rounded(.up))), hi = min(box.x1, Int((c.x - 0.5).rounded(.up)))
                if lo < hi { set(box.y0 + k, lo, hi) }
            }
        }
    }
}

extension Inspector {
    /// The visible area of a working muscle may change fast (an arm swings in front of it) but never at once. A step that is
    /// much larger than its neighbours is looked at again in eight small steps: a real movement gets smaller with the step,
    /// a mistake in the drawing order does not.
    ///
    /// With `stride` 1 every frame is drawn (`motion-render --only check`). The tests pass a larger one: only every
    /// `stride`th frame is drawn first, and the frames between two of them only where the area changes there: by more
    /// than the step before or after, or by twice the limit. The limits are the same. What this can miss is a muscle
    /// that goes and comes back between two drawn frames.
    public static func steady(_ m: Movement, style: some FigureStyle, yaws: [Double], progress: [Double], stride: Int = 1) -> [String] {
        typealias Moment = (yaw: Double, u: Double)
        var out: [String] = []
        func areas(_ f: Moment) -> [Muscle: Double] {
            let view = Projector(fitting: m, camera: Camera(yaw: f.yaw, pitch: m.view.pitch), size: V2(300, 300))
            return Coverage.areas(MotionRenderer.primitives(m.scene(atProgress: f.u), style: style, in: view), size: view.size)
        }
        func series(_ frames: [Moment]) {
            let muscles = m.primary + m.secondary, n = frames.count
            var drawn = [[Muscle: Double]?](repeating: nil, count: n)
            func draw(_ i: Int) -> [Muscle: Double] {
                if let a = drawn[i] { return a }
                let a = areas(frames[i]); drawn[i] = a; return a
            }
            var marks = Array(Swift.stride(from: 0, to: n, by: max(stride, 1)))
            if marks.last != n - 1 { marks.append(n - 1) }
            let coarse = marks.map(draw)
            let limits = muscles.map { muscle in max(50, (coarse.map { $0[muscle] ?? 0 }.max() ?? 0) * 0.05) }
            /// The change per step between two marks.
            func slope(_ k: Int, _ muscle: Muscle) -> Double { ((coarse[k + 1][muscle] ?? 0) - (coarse[k][muscle] ?? 0)) / Double(marks[k + 1] - marks[k]) }
            for k in 0..<max(marks.count - 1, 0) {
                let width = Double(marks[k + 1] - marks[k])
                let changes = zip(muscles, limits).contains { muscle, limit in
                    let s = slope(k, muscle), near = [k - 1, k + 1].filter { $0 >= 0 && $0 < marks.count - 1 }
                    return near.isEmpty || abs(s) * width > 2 * limit || near.contains { abs(s - slope($0, muscle)) * width > limit / 2 }
                }
                if changes { for i in marks[k]...marks[k + 1] { _ = draw(i) } }
            }
            // Frames that were not drawn lie on a straight line between their marks.
            var all = drawn.map { $0 ?? [:] }
            for k in 0..<max(marks.count - 1, 0) {
                for i in marks[k]...marks[k + 1] where drawn[i] == nil {
                    let t = Double(i - marks[k]) / Double(marks[k + 1] - marks[k])
                    all[i] = Dictionary(uniqueKeysWithValues: muscles.map { ($0, mix(coarse[k][$0] ?? 0, coarse[k + 1][$0] ?? 0, t)) })
                }
            }
            for muscle in muscles {
                var a = all.map { $0[muscle] ?? 0 }
                let top = a.max() ?? 0, limit = max(50, top * 0.05)
                func step(_ i: Int) -> Double { i >= 1 && i < n ? abs(a[i] - a[i - 1]) : 0 }
                for i in 1..<max(n, 1) where step(i) > limit {
                    // Judge the step on drawn frames only.
                    for k in max(i - 2, 0)...min(i + 1, n - 1) { a[k] = draw(k)[muscle] ?? 0 }
                    guard step(i) > limit, step(i) > 2.5 * max(step(i - 1), step(i + 1)) else { continue }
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
