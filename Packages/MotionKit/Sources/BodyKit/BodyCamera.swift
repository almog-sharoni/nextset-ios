import Foundation
import MotionKit

/// The camera of the 3D view: which points a picture has to hold, and where it stands for an angle. The angle is not
/// limited here: `Movement.turn` is the range of the flat figure only.
public struct BodyFraming: Sendable {
    /// Points of body and equipment at the start, half way and at the turning point.
    public let all: [SIMD3<Double>]
    /// The points of the lowest moment, which the camera of a squat follows.
    public let low: [SIMD3<Double>]
    public let follows: Bool

    public struct Shot: Sendable, Equatable {
        /// The point looked at.
        public var at: SIMD3<Double>
        /// Height of the picture in metres at that point (the width when the view is narrower than high).
        public var size: Double
        public init(at: SIMD3<Double>, size: Double) { self.at = at; self.size = size }
    }

    public init(_ all: [SIMD3<Double>], low: [SIMD3<Double>], follows: Bool) {
        self.all = all; self.low = low; self.follows = follows
    }

    /// `moments`: body points and equipment at the places 0, 0.5 and 1 of the path.
    public init(_ moments: [(points: [SIMD3<Float>], equipment: [Equipment])], follows: Bool) {
        let tall: Set<Equipment.Kind> = [.frame, .pad, .stack, .pulley, .cable]
        let sets = moments.map { moment -> [SIMD3<Double>] in
            var list: [SIMD3<Double>] = [], high = 0.0
            for i in stride(from: 0, to: moment.points.count, by: 21) {
                let p = SIMD3<Double>(moment.points[i])
                list.append(p)
                high = max(high, p.y)
            }
            for part in moment.equipment where part.kind != .cable {
                var own = Self.outline(part.solid)
                // A tall machine may leave the picture; the person decides the size.
                if tall.contains(part.kind) { for i in own.indices { own[i].y = min(own[i].y, high + 0.03) } }
                list += own
            }
            return list
        }
        self.init(sets.flatMap { $0 }, low: sets[follows ? 2 : 0], follows: follows)
    }

    private static func outline(_ solid: Solid) -> [SIMD3<Double>] {
        switch solid {
        case let .box(f, half, _):
            // Small typed steps here and below: in one expression the compiler for iOS gives up.
            let x: SIMD3<Double> = f.side * half.x, y: SIMD3<Double> = f.up * half.y, z: SIMD3<Double> = f.front * half.z
            return (0..<8).map { (k: Int) -> SIMD3<Double> in
                var corner: SIMD3<Double> = f.origin
                corner += k & 1 != 0 ? x : -x
                corner += k & 2 != 0 ? y : -y
                corner += k & 4 != 0 ? z : -z
                return corner
            }
        case let .rod(a, b, r), let .disc(a, b, r):
            let around: [SIMD3<Double>] = [SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, -1, 0), SIMD3(0, 0, 1),
                                           SIMD3(0, 0, -1), SIMD3(0, 0.7, 0.7), SIMD3(0, 0.7, -0.7), SIMD3(0, -0.7, 0.7), SIMD3(0, -0.7, -0.7)]
            let d: SIMD3<Double> = b - a
            var l: Double = dot(d, d)
            if l == 0 { l = 1 }
            // The ring around the middle line, then the same at both ends.
            let ring = around.map { (q: SIMD3<Double>) -> SIMD3<Double> in
                let along: Double = dot(q, d) / l
                let across: SIMD3<Double> = q - d * along
                return across * r
            }
            return ring.map { a + $0 } + ring.map { b + $0 }
        }
    }

    /// Middle and size that hold all `points`, seen from an angle in degrees with a field of view in degrees.
    public static func fit(_ points: [SIMD3<Double>], yaw: Double, pitch: Double, fieldOfView: Double, aspect: Double, margin: Double = 1.07) -> Shot {
        let y = yaw * .pi / 180, p = pitch * .pi / 180
        let toward = SIMD3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
        let right = SIMD3(cos(y), 0, -sin(y))
        let up = SIMD3(-sin(y) * sin(p), cos(p), -cos(y) * sin(p))
        let t = tan(fieldOfView * .pi / 180 / 2)
        var at = SIMD3(0, 0.9, 0), distance = 6.0
        for _ in 0..<6 {
            var left = 9.0, farRight = -9.0, bottom = 9.0, top = -9.0
            for point in points {
                let q = point - at, w = distance - dot(q, toward)
                let x = (q.x * right.x + q.z * right.z) / w, h = dot(q, up) / w
                left = min(left, x); farRight = max(farRight, x); bottom = min(bottom, h); top = max(top, h)
            }
            let middle: SIMD3<Double> = right * (left + farRight) + up * (bottom + top)
            at += middle * (distance / 2)
            distance *= max((farRight - left) / 2 / t / aspect, (top - bottom) / 2 / t) * margin
        }
        return Shot(at: at, size: distance * 2 * t * min(1, aspect))
    }

    /// The shots that hold everything and, in the squat, the lowest moment. They change only with the angle and the view,
    /// so a view keeps them from picture to picture.
    public struct Fits: Sendable, Equatable { public var all: Shot; public var low: Shot? }
    public func fits(yaw: Double, pitch: Double, fieldOfView: Double, aspect: Double) -> Fits {
        Fits(all: Self.fit(all, yaw: yaw, pitch: pitch, fieldOfView: fieldOfView, aspect: aspect),
             low: follows ? Self.fit(low, yaw: yaw, pitch: pitch, fieldOfView: fieldOfView, aspect: aspect) : nil)
    }

    /// The shot at an angle. In the squat the camera goes down with the lifter and a little closer: `deep` is the place
    /// on the path (0...1), eased by the caller so the camera moves slowly.
    public func shot(yaw: Double, pitch: Double, fieldOfView: Double, aspect: Double, deep: Double = 0, zoom: Double = 1) -> Shot {
        shot(fits(yaw: yaw, pitch: pitch, fieldOfView: fieldOfView, aspect: aspect), deep: deep, zoom: zoom)
    }
    public func shot(_ fits: Fits, deep: Double = 0, zoom: Double = 1) -> Shot {
        var a = fits.all
        if let b = fits.low {
            a.at += (b.at - a.at) * (deep * 0.8)
            a.size *= 1 - 0.03 * deep
            if b.size < a.size { a.size += (b.size - a.size) * 0.42 * deep }
        }
        a.size /= zoom
        return a
    }
}
