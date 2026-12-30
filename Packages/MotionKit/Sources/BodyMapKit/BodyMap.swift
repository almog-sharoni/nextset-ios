import Foundation
import LiftCore
@_exported import MuscleKit

public enum BodyView: String, Sendable, CaseIterable {
    case front, back
}

/// The regions of the drawing: finer than LiftCore's `MuscleGroup`, so a pulldown need not claim the lower back.
public enum BodyMuscle: String, Sendable, CaseIterable {
    case chest, lats, upperBack, lowerBack, frontDelts, sideDelts, rearDelts
    case biceps, triceps, forearms, quads, hamstrings, glutes, calves, abs

    /// The logged muscle group a region belongs to.
    public var group: MuscleGroup {
        switch self {
        case .chest: .chest
        case .lats, .upperBack, .lowerBack: .back
        case .frontDelts: .shoulders
        case .sideDelts: .sideDelts
        case .rearDelts: .rearDelts
        case .biceps: .biceps
        case .triceps: .triceps
        case .forearms: .forearms
        case .quads: .quads
        case .hamstrings: .hamstrings
        case .glutes: .glutes
        case .calves: .calves
        case .abs: .abs
        }
    }

    /// The region that shows a muscle: the middle back and the traps are one "upper back" on the map.
    public init(_ muscle: Muscle) {
        self = switch muscle {
        case .chest: .chest
        case .lats: .lats
        case .midBack, .traps: .upperBack
        case .lowerBack: .lowerBack
        case .frontDelts: .frontDelts
        case .sideDelts: .sideDelts
        case .rearDelts: .rearDelts
        case .biceps: .biceps
        case .triceps: .triceps
        case .forearms: .forearms
        case .abs: .abs
        case .glutes: .glutes
        case .quads: .quads
        case .hamstrings: .hamstrings
        case .calves: .calves
        }
    }

    /// The regions that sets logged for `group` light up. "Back" is lats and upper back only: a row or a
    /// pulldown does not train the lower back directly.
    public static func lit(by group: MuscleGroup) -> [BodyMuscle] {
        allCases.filter { $0.group == group && $0 != .lowerBack }
    }
}

/// What one exercise lights: the muscles it is for, and the ones that help. The regions of ``MuscleUse``, the table
/// that the exercise figures read too.
public struct MuscleFocus: Sendable, Hashable {
    public let main: [BodyMuscle]
    public let helping: [BodyMuscle]

    public init(main: [BodyMuscle], helping: [BodyMuscle] = []) {
        self.main = main
        self.helping = helping
    }

    /// For a movement that a user picked for an own exercise, pass its muscles.
    public init(_ use: MuscleUse) {
        var seen: Set<BodyMuscle> = []
        func regions(_ muscles: [Muscle]) -> [BodyMuscle] { muscles.map(BodyMuscle.init).filter { seen.insert($0).inserted } }
        let main = regions(use.main)
        self.init(main: main, helping: regions(use.helping))
    }

    /// Built-in exercises by ID; custom ones by their group.
    public static func of(exerciseID: UUID?, group: MuscleGroup) -> MuscleFocus {
        MuscleFocus(.of(exerciseID: exerciseID, group: group))
    }
}

/// Every outline of one muscle on one view, both sides of the body.
public struct BodyRegion: Sendable {
    public let muscle: BodyMuscle
    public var group: MuscleGroup { muscle.group }
    public let view: BodyView
    public let paths: [VectorPath]

    public var bounds: VectorRect {
        paths.dropFirst().reduce(paths[0].bounds) { $0.union($1.bounds) }
    }
}

/// A front and a back drawing of a neutral adult body, with a named region per muscle.
/// Coordinates: `width` x `height` units, origin top-left, midline at `width / 2`. Scale uniformly.
public enum BodyMap {
    public static let width = 100.0
    public static let height = 200.0

    /// The body outline (the same for both views).
    public static let silhouette = VectorPath(closed: Figure.outline.map(place))

    /// Muscle regions of a view, in ``BodyMuscle`` declaration order.
    public static func regions(_ view: BodyView) -> [BodyRegion] {
        view == .front ? frontRegions : backRegions
    }

    /// The haircut of a view, both halves.
    public static func hair(_ view: BodyView) -> [VectorPath] {
        paths([Shape(nil, view == .front ? Figure.frontHair : Figure.backHair)])
    }

    /// Neutral anatomy (neck, shins, ...): draw it like an untrained muscle; it is never highlighted.
    public static func details(_ view: BodyView) -> [VectorPath] {
        view == .front ? frontDetails : backDetails
    }

    public static func region(_ muscle: BodyMuscle, _ view: BodyView) -> BodyRegion? {
        regions(view).first { $0.muscle == muscle }
    }

    /// The view that shows most of the muscle, for badges.
    public static func primaryView(of muscle: BodyMuscle) -> BodyView {
        switch muscle {
        case .chest, .frontDelts, .sideDelts, .biceps, .forearms, .quads, .abs: .front
        case .lats, .upperBack, .lowerBack, .rearDelts, .triceps, .hamstrings, .glutes, .calves: .back
        }
    }

    /// A square crop around the muscles, seen from the view of the first one. Arms and shoulders show
    /// one side only, so that they stay readable at 32 pt. `nil` for an empty list.
    public static func badgeFrame(for muscles: [BodyMuscle]) -> (view: BodyView, frame: VectorRect)? {
        guard let first = muscles.first else { return nil }
        let view = primaryView(of: first)
        let limb: Set<BodyMuscle> = [.frontDelts, .sideDelts, .rearDelts, .biceps, .triceps, .forearms]
        let oneSide = muscles.allSatisfy(limb.contains)
        let boxes = muscles.compactMap { region($0, view) }.flatMap(\.paths).map(\.bounds)
            .filter { !oneSide || $0.minX >= width / 2 }
        guard let start = boxes.first else { return nil }
        let box = boxes.dropFirst().reduce(start) { $0.union($1) }
        let side = max(oneSide ? 31 : 40, max(box.width, box.height) * 1.25)
        let midX = (box.minX + box.maxX) / 2, midY = (box.minY + box.maxY) / 2
        return (view, VectorRect(minX: midX - side / 2, minY: midY - side / 2,
                                 maxX: midX + side / 2, maxY: midY + side / 2))
    }

    /// The muscle under `point`. With a `tolerance` (in units; about half a finger at the drawn
    /// scale) a near miss picks the closest region.
    public static func muscle(at point: VectorPoint, in view: BodyView, tolerance: Double = 0) -> BodyMuscle? {
        let all = regions(view)
        if let hit = all.first(where: { region in region.paths.contains { $0.contains(point) } }) {
            return hit.muscle
        }
        guard tolerance > 0 else { return nil }
        let near = all.flatMap { region in region.paths.map { (region.muscle, $0.edgeDistance(to: point)) } }
            .min { $0.1 < $1.1 }
        return near.flatMap { $0.1 <= tolerance ? $0.0 : nil }
    }

    // MARK: - Building

    private static let frontRegions = build(Figure.front, .front)
    private static let backRegions = build(Figure.back, .back)
    private static let frontDetails = paths(Figure.front.filter { $0.muscle == nil })
    private static let backDetails = paths(Figure.back.filter { $0.muscle == nil })

    private static func place(_ node: Node) -> Node {
        Node(p: VectorPoint(width / 2 + node.p.x, node.p.y), sharp: node.sharp)
    }

    private static func paths(_ shapes: [Shape]) -> [VectorPath] {
        shapes.flatMap { shape in
            [1.0, -1.0].map { side in
                VectorPath(closed: shape.nodes.map {
                    place(Node(p: VectorPoint($0.p.x * side, $0.p.y), sharp: $0.sharp))
                })
            }
        }
    }

    private static func build(_ shapes: [Shape], _ view: BodyView) -> [BodyRegion] {
        BodyMuscle.allCases.compactMap { muscle in
            let own = paths(shapes.filter { $0.muscle == muscle })
            return own.isEmpty ? nil : BodyRegion(muscle: muscle, view: view, paths: own)
        }
    }
}
