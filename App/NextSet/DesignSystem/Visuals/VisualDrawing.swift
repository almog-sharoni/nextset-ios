import BodyMapKit
import MotionKit
import SwiftUI

/// One finished picture of an exercise figure: shapes from back to front, ready to fill. Made away from the main thread.
struct FigureFrame: Sendable {
    struct Shape: Sendable {
        var path: Path
        var role: FillRole
        var opacity: Double
        /// `nil`: filled. A number: a line of this width.
        var stroke: Double?
    }

    /// The size in points the shapes were made for.
    let size: CGSize
    let shapes: [Shape]

    /// Computes the picture of `movement` at a place on its path (0 = start, 1 = turning point).
    /// - Parameters:
    ///   - yaw: Degrees around the lifter; `nil` is the resting angle of the movement.
    ///   - size: The size of the picture in points. Below 90 pt it shows the lifter only.
    ///   - personOnly: Leaves out the floor and the line that shows the way of the weight: the person on a plate.
    init(_ movement: Movement, progress: Double, yaw: Double? = nil, size: CGSize, personOnly: Bool = false) {
        let camera = yaw.map { movement.camera(yaw: $0) } ?? movement.view
        let view = Projector(fitting: movement, camera: camera, size: V2(Double(size.width), Double(size.height)))
        self.size = size
        var style = EditorialStyle()
        style.showsTrack = !personOnly
        shapes = MotionRenderer.primitives(movement.scene(atProgress: progress), style: style, in: view)
            .filter { !(personOnly && $0.role == .floor) }
            .map { Shape(path: Path($0.path), role: $0.role, opacity: $0.opacity, stroke: $0.stroke) }
    }

    /// The rectangle around everything drawn, inside the picture.
    var bounds: CGRect {
        shapes.reduce(CGRect.null) { all, shape in
            all.union(shape.path.boundingRect.insetBy(dx: -(shape.stroke ?? 0) / 2, dy: -(shape.stroke ?? 0) / 2))
        }
        .intersection(CGRect(origin: .zero, size: size))
    }

    /// Draws into a SwiftUI canvas. `background` is what lies behind the canvas: it separates limbs that cross.
    func draw(in context: GraphicsContext, colors: VisualColors, background: Color) {
        for shape in shapes {
            let color = (shape.role == .gap ? background : Color(rgb: colors.rgb(shape.role))).opacity(shape.opacity)
            if let width = shape.stroke {
                context.stroke(shape.path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            } else {
                context.fill(shape.path, with: .color(color))
            }
        }
    }

    /// Draws into a bitmap, on any thread.
    func draw(in context: CGContext, colors: VisualColors, background: UInt32) {
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for shape in shapes {
            let color = CGColor.rgb(shape.role == .gap ? background : colors.rgb(shape.role), opacity: shape.opacity)
            context.addPath(shape.path.cgPath)
            if let width = shape.stroke {
                context.setStrokeColor(color)
                context.setLineWidth(width)
                context.strokePath()
            } else {
                context.setFillColor(color)
                context.fillPath()
            }
        }
    }
}

/// The front or back view of the body with coloured muscles.
struct BodyPicture: Sendable {
    /// One view of the body, its outlines as SwiftUI paths in map units (100 × 200).
    private struct Outlines: Sendable {
        let silhouette = Path(BodyMap.silhouette)
        let hair: [Path]
        let details: [Path]
        let muscles: [(muscle: BodyMuscle, path: Path)]

        init(_ view: BodyView) {
            hair = BodyMap.hair(view).map { Path($0) }
            details = BodyMap.details(view).map { Path($0) }
            muscles = BodyMap.regions(view).map { region in
                (region.muscle, region.paths.reduce(into: Path()) { $0.addPath(Path($1)) })
            }
        }
    }

    private static let front = Outlines(.front)
    private static let back = Outlines(.back)

    let view: BodyView
    let colors: VisualColors
    /// The colour of a muscle as 0xRRGGBB; muscles that are not named are resting.
    let fills: [BodyMuscle: UInt32]
    /// Muscles with an outline: the selection.
    var outlined: Set<BodyMuscle> = []

    /// Every shape in drawing order, in map units.
    private var shapes: [(path: Path, rgb: UInt32)] {
        let body = view == .front ? Self.front : Self.back
        return [(body.silhouette, colors.skin)]
            + body.hair.map { ($0, colors.hair) }
            + body.details.map { ($0, colors.anatomy) }
            + body.muscles.map { ($0.path, fills[$0.muscle] ?? colors.restingMuscle) }
    }

    func draw(in context: GraphicsContext, transform: CGAffineTransform, ink: Color) {
        for shape in shapes {
            context.fill(shape.path.applying(transform), with: .color(Color(rgb: shape.rgb)))
        }
        let body = view == .front ? Self.front : Self.back
        // The hair is two halves: without this a light line runs down the middle.
        for half in body.hair {
            context.stroke(half.applying(transform), with: .color(Color(rgb: colors.hair)), lineWidth: 0.6)
        }
        // In a small picture (the strip) lines would cover the muscles.
        let outlinesFills = colors.increasedContrast && transform.a > 1.2
        for (muscle, path) in body.muscles where outlined.contains(muscle) || outlinesFills && fills[muscle] != nil {
            let width: CGFloat = outlined.contains(muscle) ? 2 : 1
            context.stroke(path.applying(transform), with: .color(ink), style: StrokeStyle(lineWidth: width, lineJoin: .round))
        }
    }

    func draw(in context: CGContext, transform: CGAffineTransform) {
        for shape in shapes {
            context.addPath(shape.path.applying(transform).cgPath)
            context.setFillColor(.rgb(shape.rgb))
            context.fillPath()
        }
    }
}

extension Path {
    /// A shape of an exercise figure.
    init(_ vector: MotionKit.VectorPath) {
        self.init { path in
            for element in vector.elements {
                switch element {
                case .move(let p): path.move(to: CGPoint(x: p.x, y: p.y))
                case .line(let p): path.addLine(to: CGPoint(x: p.x, y: p.y))
                case .quad(let p, let c): path.addQuadCurve(to: CGPoint(x: p.x, y: p.y), control: CGPoint(x: c.x, y: c.y))
                case .cubic(let a, let b, let p):
                    path.addCurve(to: CGPoint(x: p.x, y: p.y), control1: CGPoint(x: a.x, y: a.y), control2: CGPoint(x: b.x, y: b.y))
                case .close: path.closeSubpath()
                }
            }
        }
    }

    /// An outline of the muscle map.
    init(_ vector: BodyMapKit.VectorPath) {
        self.init { path in
            for element in vector.elements {
                switch element {
                case .move(let p): path.move(to: CGPoint(x: p.x, y: p.y))
                case .line(let p): path.addLine(to: CGPoint(x: p.x, y: p.y))
                case .cubic(let a, let b, let p):
                    path.addCurve(to: CGPoint(x: p.x, y: p.y), control1: CGPoint(x: a.x, y: a.y), control2: CGPoint(x: b.x, y: b.y))
                case .close: path.closeSubpath()
                }
            }
        }
    }
}
