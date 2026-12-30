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
    public enum Kind: String, Sendable { case bar, plate, weight, pad, frame, cable, pulley, handle }
    public var kind: Kind
    public var solid: Solid
    public init(_ kind: Kind, _ solid: Solid) { self.kind = kind; self.solid = solid }
}

extension Array where Element == Equipment {
    /// A barbell with its middle at `center`. The sleeves are drawn shorter than on a real bar (0.84 m from the middle
    /// instead of 1.10 m), so the lifter stays large in the picture; grip and collars are true to size.
    public static func barbell(at center: V3, axis: V3 = V3(1, 0, 0), plate: Double = 0.2) -> [Equipment] {
        let a = normalize(axis)
        func p(_ x: Double) -> V3 { center + a * x }
        var parts: [Equipment] = [.init(.bar, .rod(p(-0.655), p(0.655), radius: 0.014))]
        for s in [-1.0, 1.0] {
            parts.append(.init(.bar, .disc(p(s * 0.655), p(s * 0.84), radius: 0.025)))
            parts.append(.init(.plate, .disc(p(s * 0.675), p(s * 0.72), radius: plate)))
            parts.append(.init(.plate, .disc(p(s * 0.725), p(s * 0.76), radius: plate * 0.72)))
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
    /// A pad: `half` sizes along the frame's side, up and front.
    public static func pad(_ frame: Frame, half: V3) -> [Equipment] {
        [.init(.pad, .box(frame, half: half, round: Swift.min(half.x, half.y, half.z) * 0.85))]
    }
    /// A flat bench along Z with its top at `top`.
    public static func bench(x: Double, from z0: Double, to z1: Double, top: Double, halfWidth: Double = 0.14) -> [Equipment] {
        let mid = (z0 + z1) / 2
        var parts = pad(Frame(origin: V3(x, top - 0.035, mid)), half: V3(halfWidth, 0.035, (z1 - z0) / 2))
        for z in [z0 + 0.16, z1 - 0.16] {
            parts.append(.beam(V3(x, 0.06, z), V3(x, top - 0.07, z)))
            parts.append(.beam(V3(x - halfWidth - 0.05, 0.028, z), V3(x + halfWidth + 0.05, 0.028, z)))
        }
        parts.append(.beam(V3(x, 0.028, z0 + 0.16), V3(x, 0.028, z1 - 0.16)))
        return parts
    }
}

extension Equipment {
    /// A square frame tube.
    public static func beam(_ a: V3, _ b: V3, half: Double = 0.026) -> Equipment {
        let axis = normalize(b - a)
        let f = Frame(origin: (a + b) / 2, along: axis, front: abs(axis.z) > 0.9 ? V3(0, 1, 0) : V3(0, 0, 1))
        return .init(.frame, .box(f, half: V3(half, length(b - a) / 2, half), round: 0.008))
    }
    public static func cable(_ a: V3, _ b: V3) -> Equipment { .init(.cable, .rod(a, b, radius: 0.004)) }
    /// A pulley wheel that turns around `axis`.
    public static func pulley(at c: V3, axis: V3 = V3(1, 0, 0), radius: Double = 0.055) -> Equipment {
        .init(.pulley, .disc(c - axis * 0.014, c + axis * 0.014, radius: radius))
    }
}
