import Foundation

/// A plain test reference, not used in the app: plain rounded limbs in one tone, a soft shade side, working muscles as flat areas.
public struct CapsuleStyle: FigureStyle {
    public let name = "capsule"
    public var equipment = EquipmentPainter()
    public var showsShade = true
    public init() {}

    public func items(for scene: MotionScene, in view: Projector) -> [DrawItem] {
        let body = BodyForm(scene.pose)
        var out = [Self.floor(scene, in: view)]
        out += equipment.items(for: scene.equipment, in: view)
        // Parts that always move as one block are one item.
        out.append(item("trunk", [.yoke(.left), .yoke(.right), .trunk], body, scene, view, gap: { _, _ in 0 }))
        for s in Side.allCases { out.append(item("\(s.rawValue)-glute", [.glute(s)], body, scene, view, lift: 0.022 + 0.022 * smoothstep(20, 90, scene.pose.flexion(hip: s))) { _, _ in 0 }) }
        out.append(item("neck", [.neck], body, scene, view, gap: { _, _ in 0 }))
        out.append(item("head", [.head], body, scene, view) { _, t in 0.008 * smoothstep(0.03, 0.08, t) })
        for s in Side.allCases {
            let n = s.rawValue
            out.append(item("\(n)-upperArm", [.upperArm(s), .deltoid(s)], body, scene, view) { _, t in 0.008 * smoothstep(0.05, 0.14, t) * smoothstep(0.30, 0.24, t) })
            out.append(item("\(n)-forearm", [.forearm(s)], body, scene, view) { _, t in 0.008 * smoothstep(0.02, 0.09, t) })
            out.append(item("\(n)-hand", [.hand(s)], body, scene, view, lift: 0.045) { _, _ in 0 })
            out.append(item("\(n)-thigh", [.thigh(s)], body, scene, view) { _, t in 0.008 * smoothstep(0.10, 0.2, t) * smoothstep(0.44, 0.36, t) })
            out.append(item("\(n)-shin", [.shin(s)], body, scene, view) { _, t in 0.008 * smoothstep(0.04, 0.12, t) * smoothstep(0.38, 0.30, t) })
            out.append(item("\(n)-foot", [.foot(s)], body, scene, view) { _, _ in 0 })
        }
        return out
    }

    private func item(_ id: String, _ parts: [BodyPart], _ body: BodyForm, _ scene: MotionScene, _ view: Projector,
                      lift: Double = 0, gap: (BodyPart, Double) -> Double) -> DrawItem {
        let lofts = parts.map { body[$0] }
        var shapes: [Shape2D] = []
        for l in lofts where l.sections.contains(where: { gap(l.part, $0.t) > 0.0005 }) {
            shapes.append(Shape2D(l.grown { gap(l.part, $0) - 0.002 }.outline(in: view), .gap))
        }
        shapes += lofts.map { Shape2D($0.outline(in: view), .body) }
        if showsShade {
            let a = view.axes, light = normalize(a.up * 0.75 - a.right * 0.55 + a.toward * 0.45)
            for l in lofts {
                switch l.part {
                case .neck, .yoke: continue // no shade where parts only fill a joint: it would draw a seam
                default: shapes.append(Shape2D(l.grown { _ in 0.002 }.shade(l.range, in: view, light: light, threshold: -0.1), .bodyShade))
                }
            }
        }
        for l in lofts {
            for m in MuscleMap.on(l.part) {
                if let role = scene.role(of: m.muscle, on: m.side) { shapes.append(Shape2D(l.visible(m.region, in: view), role, muscle: m.muscle)) }
            }
        }
        return DrawItem(id, volume: lofts.flatMap(\.volume), lift: lift, layer: .figure, shapes: shapes)
    }

    /// A soft patch of floor under the lifter.
    public static func floor(_ scene: MotionScene, in view: Projector) -> DrawItem {
        let p = scene.floorRing.map { view($0) }
        return DrawItem("floor", layer: .backdrop, shapes: [Shape2D(.smooth(p), .floor)])
    }
}
