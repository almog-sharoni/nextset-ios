import Foundation
import LiftCore

public enum BodyView: String, Sendable, CaseIterable {
    case front, back
}

/// Every outline of one muscle group on one view, both sides of the body.
public struct BodyRegion: Sendable {
    public let group: MuscleGroup
    public let view: BodyView
    public let paths: [VectorPath]

    public var bounds: VectorRect {
        paths.dropFirst().reduce(paths[0].bounds) { $0.union($1.bounds) }
    }
}

/// A front and a back drawing of a neutral adult body, with a named region per muscle group.
/// Coordinates: `width` x `height` units, origin top-left, midline at `width / 2`. Scale uniformly.
public enum BodyMap {
    public static let width = 100.0
    public static let height = 200.0

    /// The body outline (the same for both views).
    public static let silhouette = VectorPath(closed: Figure.outline.map(place))

    /// Muscle regions of a view, in `MuscleGroup` declaration order.
    public static func regions(_ view: BodyView) -> [BodyRegion] {
        view == .front ? frontRegions : backRegions
    }

    /// Neutral anatomy (neck, shins, ...): draw it like an untrained muscle; it is never highlighted.
    public static func details(_ view: BodyView) -> [VectorPath] {
        view == .front ? frontDetails : backDetails
    }

    public static func region(_ group: MuscleGroup, _ view: BodyView) -> BodyRegion? {
        regions(view).first { $0.group == group }
    }

    /// The view that shows most of the group, for badges. `nil` for ``MuscleGroup/other``.
    public static func primaryView(of group: MuscleGroup) -> BodyView? {
        switch group {
        case .chest, .shoulders, .sideDelts, .biceps, .forearms, .quads, .abs: .front
        case .back, .rearDelts, .triceps, .hamstrings, .glutes, .calves: .back
        case .other: nil
        }
    }

    /// A square crop around the group (one side only for arms and shoulders, so the muscle stays large).
    public static func badgeFrame(for group: MuscleGroup) -> (view: BodyView, frame: VectorRect)? {
        guard let view = primaryView(of: group), let region = region(group, view) else { return nil }
        var box = region.bounds
        let oneSide: Set<MuscleGroup> = [.shoulders, .sideDelts, .rearDelts, .biceps, .triceps, .forearms]
        if oneSide.contains(group) {
            let right = region.paths.filter { $0.bounds.minX >= width / 2 }
            if let first = right.first {
                box = right.dropFirst().reduce(first.bounds) { $0.union($1.bounds) }
            }
        }
        let side = max(40, max(box.width, box.height) * 1.3)
        let midX = (box.minX + box.maxX) / 2, midY = (box.minY + box.maxY) / 2
        return (view, VectorRect(minX: midX - side / 2, minY: midY - side / 2,
                                 maxX: midX + side / 2, maxY: midY + side / 2))
    }

    /// The muscle group under `point`. With a `tolerance` (in units; about half a finger at the drawn
    /// scale) a near miss picks the closest region.
    public static func group(at point: VectorPoint, in view: BodyView, tolerance: Double = 0) -> MuscleGroup? {
        let all = regions(view)
        if let hit = all.first(where: { region in region.paths.contains { $0.contains(point) } }) {
            return hit.group
        }
        guard tolerance > 0 else { return nil }
        let near = all.flatMap { region in region.paths.map { (region.group, $0.edgeDistance(to: point)) } }
            .min { $0.1 < $1.1 }
        return near.flatMap { $0.1 <= tolerance ? $0.0 : nil }
    }

    // MARK: - Building

    private static let frontRegions = build(Figure.front, .front)
    private static let backRegions = build(Figure.back, .back)
    private static let frontDetails = paths(Figure.front.filter { $0.group == nil })
    private static let backDetails = paths(Figure.back.filter { $0.group == nil })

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
        MuscleGroup.allCases.compactMap { group in
            let own = paths(shapes.filter { $0.group == group })
            return own.isEmpty ? nil : BodyRegion(group: group, view: view, paths: own)
        }
    }
}
