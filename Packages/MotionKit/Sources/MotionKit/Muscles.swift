import Foundation
import LiftCore

/// One muscle area: which part it lies on and where.
public struct MuscleAnchor: Sendable {
    public var group: MuscleGroup
    public var side: Side
    public var part: BodyPart
    public var area: SkinArea

    /// The middle of the muscle on the skin, and the direction it faces.
    public func place(on body: BodyForm) -> (point: V3, normal: V3) {
        body[part].surface((area.t.lowerBound + area.t.upperBound) / 2, (area.center + area.centerEnd) / 2)
    }
    /// The visible area on the screen; empty when it faces away.
    public func path(on body: BodyForm, in view: Projector) -> VectorPath {
        .smooth(body[part].patch(area, in: view))
    }
}

/// Where every LiftCore muscle group lies on the body.
public enum MuscleMap {
    /// All areas. `.other` has none.
    public static let anchors: [MuscleAnchor] = MuscleGroup.allCases.flatMap { g in Side.allCases.flatMap { s in areas(g, s) } }

    public static func anchors(on part: BodyPart) -> [MuscleAnchor] { anchors.filter { $0.part == part } }

    private static func areas(_ g: MuscleGroup, _ s: Side) -> [MuscleAnchor] {
        func a(_ p: BodyPart, _ t: ClosedRange<Double>, _ c: Double, end: Double? = nil, _ half: Double, _ r: Double = 2.6) -> MuscleAnchor {
            // On the trunk "lateral" is always the left, so the right side is mirrored here.
            let m = p == .trunk ? s.sign : 1
            return MuscleAnchor(group: g, side: s, part: p, area: SkinArea(t, center: c * m, end: end.map { $0 * m }, half: half, roundness: r))
        }
        switch g {
        case .chest: return [a(.trunk, 0.325...0.462, 33, 29, 3.2)]
        case .back: return [a(.trunk, 0.13...0.415, 160, end: 125, 26, 2.8), a(.trunk, 0.29...0.515, 168, end: 160, 13, 3)]
        case .shoulders: return [a(.deltoid(s), -0.045...0.13, 25, end: 45, 33)]
        case .sideDelts: return [a(.deltoid(s), -0.05...0.15, 90, 36)]
        case .rearDelts: return [a(.deltoid(s), -0.045...0.13, 155, end: 135, 33)]
        case .biceps: return [a(.upperArm(s), 0.085...0.275, 0, 52, 2.2)]
        case .triceps: return [a(.upperArm(s), 0.06...0.265, 180, 62, 2.4)]
        case .forearms: return [a(.forearm(s), 0.0...0.19, 0, 178, 12)]
        case .quads: return [a(.thigh(s), 0.05...0.405, 12, 66, 2.6)]
        case .hamstrings: return [a(.thigh(s), 0.10...0.40, 180, 58, 2.8)]
        case .glutes: return [a(.trunk, -0.105...0.075, 142, 34, 2.8), a(.thigh(s), -0.07...0.085, 170, 62, 3)]
        case .calves: return [a(.shin(s), 0.03...0.235, 180, 66, 2.4)]
        case .abs: return [a(.trunk, 0.045...0.315, 13, 12, 4)]
        case .other: return []
        }
    }
}
