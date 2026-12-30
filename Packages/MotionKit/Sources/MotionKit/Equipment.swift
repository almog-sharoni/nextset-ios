import Foundation

/// A simple solid that equipment is built from.
public enum Solid: Sendable, Equatable {
    /// A round bar with round ends.
    case rod(V3, V3, radius: Double)
    /// A cylinder with flat ends (plates, dumbbell heads, pulleys, rollers).
    case disc(V3, V3, radius: Double)
    /// A box around the frame's origin with half sizes (side, up, front) and rounded edges.
    case box(Frame, half: V3, round: Double)
}

/// One part of the equipment. Styles draw by `kind`; the geometry is always one ``Solid``.
public struct Equipment: Sendable, Equatable {
    public enum Kind: String, Sendable { case bar, plate, weight, pad, frame, cable, pulley, handle, stack }
    public var kind: Kind
    public var solid: Solid
    /// The body parts that must rest on this piece during the whole repetition. ``Inspector`` checks that they touch it
    /// and that no other part goes into it.
    public var holds: [BodyPart]
    public init(_ kind: Kind, _ solid: Solid, holds: [BodyPart] = []) { self.kind = kind; self.solid = solid; self.holds = holds }
}

extension Array where Element == BodyPart {
    public static let back: [BodyPart] = [.trunk]
    public static let seat: [BodyPart] = [.glute(.left), .glute(.right)]
    public static let feet: [BodyPart] = [.foot(.left), .foot(.right)]
}

extension Array where Element == Equipment {
    /// A barbell with its middle at `center`. The sleeves are drawn shorter than on a real bar (0.84 m from the middle
    /// instead of 1.10 m), so the lifter stays large in the picture; grip and collars are true to size.
    public static func barbell(at center: V3, axis: V3 = V3(1, 0, 0), plate: Double = 0.2, holds: [BodyPart] = []) -> [Equipment] {
        let a = normalize(axis)
        func p(_ x: Double) -> V3 { center + a * x }
        var parts: [Equipment] = [.init(.bar, .rod(p(-0.655), p(0.655), radius: 0.014), holds: holds)]
        for s in [-1.0, 1.0] {
            // Collar, plates and the end of the sleeve lie side by side: pieces that go through each other have no order.
            parts.append(.init(.plate, .disc(p(s * 0.655), p(s * 0.674), radius: 0.028)))
            parts.append(.init(.plate, .disc(p(s * 0.675), p(s * 0.72), radius: plate)))
            parts.append(.init(.plate, .disc(p(s * 0.725), p(s * 0.76), radius: plate * 0.72)))
            parts.append(.init(.plate, .disc(p(s * 0.761), p(s * 0.84), radius: 0.025)))
        }
        return parts
    }
    /// A dumbbell in the fist of one hand; it follows the handle direction of the pose.
    public static func dumbbell(in side: Side, of pose: Pose, radius: Double = 0.062) -> [Equipment] {
        let c = pose[.grip(side)], a = pose.handle[side] ?? V3(1, 0, 0)
        func p(_ x: Double) -> V3 { c + a * x }
        return [.init(.handle, .rod(p(-0.07), p(0.07), radius: 0.016)),
                .init(.weight, .disc(p(-0.155), p(-0.065), radius: radius)),
                .init(.weight, .disc(p(0.065), p(0.155), radius: radius))]
    }
    /// A pad: `half` sizes along the frame's side, up and front. `holds`: the body parts that rest on it.
    public static func pad(_ frame: Frame, half: V3, holds: [BodyPart] = []) -> [Equipment] {
        [.init(.pad, .box(frame, half: half, round: Swift.min(half.x, half.y, half.z) * 0.85), holds: holds)]
    }
    /// A flat bench along Z with its top at `top`.
    public static func bench(x: Double = 0, from z0: Double, to z1: Double, top: Double, halfWidth: Double = 0.14,
                             holds: [BodyPart] = []) -> [Equipment] {
        let mid = (z0 + z1) / 2
        var parts = pad(Frame(origin: V3(x, top - 0.035, mid)), half: V3(halfWidth, 0.035, (z1 - z0) / 2), holds: holds)
        for z in [z0 + 0.16, z1 - 0.16] {
            parts.append(.beam(V3(x, 0.06, z), V3(x, top - 0.07, z)))
            parts.append(.beam(V3(x - halfWidth - 0.05, 0.028, z), V3(x + halfWidth + 0.05, 0.028, z)))
        }
        parts.append(.beam(V3(x, 0.028, z0 + 0.16), V3(x, 0.028, z1 - 0.16)))
        return parts
    }
    /// A weight stack between two guide rods. `base` is the middle of its foot on the floor. The upper part travels up by
    /// `lift` metres, as the cable pulls it.
    public static func weightStack(at base: V3, lift: Double, height: Double = 1.25, halfWidth: Double = 0.13, halfDepth: Double = 0.06) -> [Equipment] {
        func block(_ lo: Double, _ hi: Double) -> Equipment {
            .init(.stack, .box(Frame(origin: base + V3(0, (lo + hi) / 2, 0)), half: V3(halfWidth, (hi - lo) / 2, halfDepth), round: 0.01))
        }
        let rods = [-1.0, 1].map { Equipment.beam(base + V3($0 * (halfWidth + 0.014), 0.05, 0), base + V3($0 * (halfWidth + 0.014), height, 0), half: 0.012) }
        return rods + [block(0.06, 0.29), block(0.30 + lift, 0.50 + lift), .cable(base + V3(0, 0.50 + lift, 0), base + V3(0, height, 0)),
                       .beam(base + V3(-halfWidth - 0.03, height, 0), base + V3(halfWidth + 0.03, height, 0)),
                       .beam(base + V3(-halfWidth - 0.03, 0.028, 0), base + V3(halfWidth + 0.03, 0.028, 0))]
    }
    /// A pulley wheel that hangs under a beam on a bracket; `top` is the underside of the beam.
    public static func hangingPulley(under top: V3, drop: Double = 0.08, axis: V3 = V3(1, 0, 0), radius: Double = 0.05) -> [Equipment] {
        let c = top - V3(0, drop, 0)
        return [.pulley(at: c, axis: axis, radius: radius), .beam(c + axis * 0.026, top + axis * 0.026, half: 0.009), .beam(c - axis * 0.026, top - axis * 0.026, half: 0.009)]
    }
}

extension Equipment {
    /// A square frame tube.
    public static func beam(_ a: V3, _ b: V3, half: Double = 0.022) -> Equipment {
        let axis = normalize(b - a)
        let f = Frame(origin: (a + b) / 2, along: axis, front: abs(axis.z) > 0.9 ? V3(0, 1, 0) : V3(0, 0, 1))
        return .init(.frame, .box(f, half: V3(half, length(b - a) / 2, half), round: min(half * 0.4, 0.008)))
    }
    public static func cable(_ a: V3, _ b: V3) -> Equipment { .init(.cable, .rod(a, b, radius: 0.004)) }
    public static func handle(_ a: V3, _ b: V3, radius: Double = 0.016) -> Equipment { .init(.handle, .rod(a, b, radius: radius)) }
    /// A pulley wheel that turns around `axis`.
    public static func pulley(at c: V3, axis: V3 = V3(1, 0, 0), radius: Double = 0.055) -> Equipment {
        .init(.pulley, .disc(c - axis * 0.014, c + axis * 0.014, radius: radius))
    }
}

extension Solid {
    /// Metres from a point to the surface; negative inside.
    public func distance(to p: V3) -> Double {
        switch self {
        case .rod(let a, let b, let r):
            let d = b - a, t = clamp(dot(p - a, d) / max(dot(d, d), 1e-12), 0, 1)
            return length(p - a - d * t) - r
        case .disc(let a, let b, let r):
            let u = normalize(b - a), h = length(b - a) / 2, q = p - (a + b) / 2, y = dot(q, u)
            let dx = length(q - u * y) - r, dy = abs(y) - h
            return min(max(dx, dy), 0) + length(V2(max(dx, 0), max(dy, 0)))
        case .box(let f, let h, let round):
            let q = f.local(p), d = V3(abs(q.x) - h.x + round, abs(q.y) - h.y + round, abs(q.z) - h.z + round)
            return min(max(d.x, d.y, d.z), 0) + length(V3(max(d.x, 0), max(d.y, 0), max(d.z, 0))) - round
        }
    }
}
