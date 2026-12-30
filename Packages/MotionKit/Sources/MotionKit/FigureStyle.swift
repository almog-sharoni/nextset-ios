import Foundation

/// A look. Turns a posed body and its equipment into flat shapes.
///
/// Return one ``DrawItem`` for each thing that can be in front of or behind another thing (a forearm, the trunk, a
/// plate). Shapes inside an item keep their order, so highlights belong into the item of the limb they lie on. The
/// engine finds the drawing order of the items for any angle.
public protocol FigureStyle: Sendable {
    /// Short lower-case name, used by `motion-render --style`.
    var name: String { get }
    func items(for scene: MotionScene, in view: Projector) -> [DrawItem]
}

/// A flat shape of an item, in viewport points.
public struct Shape2D: Sendable {
    public var path: VectorPath
    public var role: FillRole
    public var opacity: Double
    public var stroke: Double?
    /// Set on the area of a working muscle.
    public var muscle: Muscle?
    public init(_ path: VectorPath, _ role: FillRole, opacity: Double = 1, stroke: Double? = nil, muscle: Muscle? = nil) {
        self.path = path; self.role = role; self.opacity = opacity; self.stroke = stroke; self.muscle = muscle
    }
}

/// Shapes that are drawn together, and where they are in space.
public struct DrawItem: Sendable {
    public var id: String
    public var shapes: [Shape2D]
    /// The space the item fills; used only to decide what is in front.
    public var volume: [DepthVolume]
    /// Metres the item is pulled towards the viewer when it is compared with others (a fist around a bar: 0.04).
    public var lift: Double
    /// Where the item grows out of another item (the shoulder out of the trunk). Close to that point the two run through each
    /// other, so the free part decides which one is in front.
    public var joint: (at: V3, on: String)?
    /// Which layer of the picture the item belongs to.
    public enum Layer: Sendable {
        /// Drawn before everything else, in the order given: the floor and shadows on it.
        case backdrop
        /// Drawn just before the first part of the lifter: the outline around the whole figure.
        case underFigure
        /// Sorted by depth. The equipment goes first where the order does not matter.
        case figure, equipment
    }
    public var layer: Layer
    public init(_ id: String, volume: [DepthVolume] = [], lift: Double = 0, joint: (at: V3, on: String)? = nil, layer: Layer, shapes: [Shape2D]) {
        self.id = id; self.volume = volume; self.lift = lift; self.joint = joint; self.layer = layer; self.shapes = shapes
    }
}

public enum MotionRenderer {
    /// The finished picture: shapes from back to front.
    public static func primitives(_ scene: MotionScene, style: some FigureStyle, in view: Projector) -> [Primitive] {
        let items = style.items(for: scene, in: view).filter { !$0.shapes.isEmpty }
        let sorted = items.filter { $0.layer == .figure || $0.layer == .equipment }
        let (order, depth) = DepthSorter.order(sorted, in: view)
        func flat(_ i: DrawItem, _ d: Double) -> [Primitive] {
            i.shapes.filter { !$0.path.isEmpty && $0.opacity > 0.001 }.map {
                Primitive(path: $0.path, role: $0.role, opacity: $0.opacity, stroke: $0.stroke, depth: d, item: i.id, muscle: $0.muscle)
            }
        }
        var out = items.filter { $0.layer == .backdrop }.flatMap { flat($0, -.infinity) }, started = false
        for i in order {
            if !started, sorted[i].layer == .figure {
                started = true
                out += items.filter { $0.layer == .underFigure }.flatMap { flat($0, depth[i]) }
            }
            out += flat(sorted[i], depth[i])
        }
        return out
    }
}

/// Every look that can be rendered. Add a new style here; `motion-render --style name` finds it.
public enum FigureStyles {
    public static let all: [any FigureStyle] = [CapsuleStyle(), EditorialStyle()]
    public static func named(_ name: String) -> (any FigureStyle)? { all.first { $0.name == name } }
}
