import Foundation

/// An orbit camera around the figure.
public struct Camera: Sendable, Equatable {
    /// Degrees around the lifter: 0 = from the front, 90 = the lifter's left side, 180 = from behind.
    public var yaw: Double
    /// Degrees above the horizon.
    public var pitch: Double
    /// Distance in metres; a longer distance flattens the perspective.
    public var distance: Double
    public init(yaw: Double, pitch: Double = 8, distance: Double = 7) {
        self.yaw = yaw; self.pitch = pitch; self.distance = distance
    }
    var toward: V3 {
        let y = radians(yaw), p = radians(pitch)
        return V3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
    }
}

/// A projected point: screen position, depth in metres (greater = nearer to the viewer), points per metre there.
public struct Projected: Sendable, Equatable {
    public var xy: V2
    public var depth: Double
    public var scale: Double
}

/// Camera plus viewport: world metres to viewport points.
public struct Projector: Sendable {
    public let camera: Camera
    public let size: V2
    let target: V3
    let right: V3, up: V3, toward: V3
    let zoom: Double
    let shift: V2

    init(camera: Camera, size: V2, target: V3, zoom: Double, shift: V2 = .zero) {
        self.camera = camera; self.size = size; self.target = target; self.zoom = zoom; self.shift = shift
        toward = camera.toward
        right = normalize(cross(V3(0, 1, 0), toward))
        up = cross(toward, right)
    }

    /// What a picture shows: everything, or the lifter alone, as large as possible (list rows below ``smallSize``).
    public enum Crop: Sendable { case whole, lifter }
    /// Pictures smaller than this many points show the lifter only.
    public static let smallSize = 90.0

    /// A camera that shows the whole movement (every phase) in the viewport. The fit depends on the angle only, never
    /// on the phase, so the picture does not breathe; it changes smoothly while the user rotates. With ``Crop/lifter`` the
    /// picture fits the still picture and equipment runs over the edge: clip it.
    public init(fitting movement: Movement, camera: Camera, size: V2, crop: Crop? = nil) {
        let crop = crop ?? (min(size.x, size.y) < Self.smallSize ? .lifter : .whole)
        let raw = Projector(camera: camera, size: .zero, target: movement.framing.middle, zoom: 1)
        let points = crop == .lifter ? movement.framing.lifter : movement.framing.all + movement.track.placed(for: raw).points
        var lo = V2(1e9, 1e9), hi = V2(-1e9, -1e9)
        for p in points {
            let q = raw.project(p).xy
            lo = V2(min(lo.x, q.x), min(lo.y, q.y)); hi = V2(max(hi.x, q.x), max(hi.y, q.y))
        }
        // A small picture sits in a rounded tile: the lifter keeps a margin from its edge and corners.
        let inner = size * (crop == .lifter ? 0.88 : 0.93)
        let zoom = min(inner.x / max(hi.x - lo.x, 0.01), inner.y / max(hi.y - lo.y, 0.01))
        var shift = (lo + hi) * (-0.5 * zoom)
        if crop == .lifter {
            // Where the lifter leaves room, move him away from a machine that runs over one edge only a little, so that it
            // is cut on as few sides as possible.
            var from = lo, to = hi
            for p in movement.framing.gear {
                let q = raw.project(p).xy
                from = V2(min(from.x, q.x), min(from.y, q.y)); to = V2(max(to.x, q.x), max(to.y, q.y))
            }
            func nudge(_ lo: Double, _ hi: Double, _ from: Double, _ to: Double, _ size: Double, _ inner: Double) -> Double {
                let middle = (lo + hi) / 2, slack = max(0, inner - (hi - lo) * zoom) / 2
                // How far the picture has to move to show all of the machine on the near and on the far side.
                let near = (middle - from) * zoom - size / 2, far = (to - middle) * zoom - size / 2
                guard near > 0 || far > 0 else { return 0 }
                return clamp((near - far) / 2, -slack, slack)
            }
            shift = shift + V2(nudge(lo.x, hi.x, from.x, to.x, size.x, inner.x), nudge(lo.y, hi.y, from.y, to.y, size.y, inner.y))
        }
        self.init(camera: camera, size: size, target: raw.target, zoom: zoom, shift: shift)
    }

    public func project(_ p: V3) -> Projected {
        let q = p - target, z = dot(q, toward)
        let s = zoom * camera.distance / (camera.distance - z)
        return Projected(xy: V2(size.x / 2 + shift.x + dot(q, right) * s, size.y / 2 + shift.y - dot(q, up) * s), depth: z, scale: s)
    }
    var eye: V3 { target + toward * camera.distance }
    public func callAsFunction(_ p: V3) -> V2 { project(p).xy }
    /// Unit direction from a point to the viewer. A surface is visible where `dot(normal, viewer(from: p)) > 0`.
    public func viewer(from p: V3) -> V3 { normalize(target + toward * camera.distance - p) }
    /// Screen right, screen up and towards the viewer, as world directions.
    public var axes: (right: V3, up: V3, toward: V3) { (right, up, toward) }
    /// Points per metre at the middle of the picture; line widths scale with it.
    public var pointsPerMetre: Double { zoom }
}

/// What a small picture is fitted to. The rest runs over its edge.
public enum SmallCrop: Sendable {
    /// The lifter and the weights in the hands.
    case lifter
    /// Also the plates on a machine, when they sit close by and would else be cut to loose pieces around the head.
    case withPlates
    /// Only from the hips up: for a standing lifter who holds the weight high and would else be a thin line.
    case fromHips
}

/// Points that cameras fit into the picture.
public struct Framing: Sendable {
    /// Everything the movement ever covers; the lifter in the still picture; the lifter and the moving weights, all phases.
    public var all: [V3] = [], lifter: [V3] = [], body: [V3] = []
    /// The equipment in the still picture.
    var gear: [V3] = []
    /// The plate under the feet, when there is one, all phases.
    var plate: [V3] = []
    var middle = V3(0, 0.9, 0)

    init() {}
    /// The last scene is the still picture.
    init(_ scenes: [MotionScene], small: SmallCrop = .lifter) {
        for (i, s) in scenes.enumerated() {
            var person: [V3] = []
            for j in Joint.all {
                let r = switch j {
                case .ball, .heel, .toe, .crown: 0.03
                case .grip, .wrist: 0.05
                case .elbow, .ankle: 0.05
                case .knee: 0.06
                default: 0.09
                }
                let p = s.pose[j]
                person += [p + V3(r, 0, 0), p - V3(r, 0, 0), p + V3(0, 0, r), p - V3(0, 0, r), p + V3(0, j == .crown ? 0.012 : r, 0), p - V3(0, r, 0)]
            }
            // The round of the head, below its top.
            let head = s.pose[bone: .head], brow = s.pose[.crown] - head.up * 0.10
            person += [head.side, head.side * -1, head.front, head.front * -1].map { brow + $0 * 0.115 }
            let weights = s.equipment.filter { [.bar, .plate, .weight, .handle].contains($0.kind) }.flatMap(\.solid.corners)
            body += person + weights
            plate += s.equipment.filter { $0.holds.contains(.foot(.left)) }.flatMap(\.solid.corners)
            if i == 0 { all += s.floorRing }
            all += person + s.equipment.flatMap(\.solid.corners)
            if i == scenes.count - 1 {
                gear = s.equipment.flatMap(\.solid.corners)
                // Plates of a machine may leave a small picture, plates on a bar in the hands may not.
                let free = small == .withPlates || s.equipment.contains { $0.kind == .bar }
                lifter = person + s.equipment.filter { [.bar, .weight, .handle].contains($0.kind) || free && $0.kind == .plate }.flatMap(\.solid.corners)
                if small == .fromHips { let low = s.pose.hips.origin.y - 0.12; lifter = lifter.filter { $0.y >= low } }
            }
        }
        let lo = all.reduce(all[0]) { V3(min($0.x, $1.x), min($0.y, $1.y), min($0.z, $1.z)) }
        let hi = all.reduce(all[0]) { V3(max($0.x, $1.x), max($0.y, $1.y), max($0.z, $1.z)) }
        middle = (lo + hi) / 2; middle.y = 0.9
    }
}

extension Solid {
    /// Points on the outside of the solid.
    var corners: [V3] {
        switch self {
        case .rod(let a, let b, _): return [a, b]
        case .disc(let a, let b, let r):
            let f = Frame(origin: a, along: b - a, front: V3(0, 1, 0))
            return [a, b].flatMap { c in [f.side, f.side * -1, f.front, f.front * -1].map { c + $0 * r } }
        case .box(let f, let h, _):
            return (0..<8).map { i in
                f.point(V3(i & 1 == 0 ? -h.x : h.x, i & 2 == 0 ? -h.y : h.y, i & 4 == 0 ? -h.z : h.z))
            }
        }
    }
}
