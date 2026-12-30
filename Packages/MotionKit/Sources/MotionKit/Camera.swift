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

    /// A camera that shows the whole movement (every phase) in the viewport. The fit depends on the angle only, never
    /// on the phase, so the picture does not breathe; it changes smoothly while the user rotates.
    public init(fitting movement: Movement, camera: Camera, size: V2, margin: Double = 0.05) {
        self.init(fitting: movement.extent, camera: camera, size: size, margin: margin)
    }
    /// The same for a ``Movement/extent`` that was computed once and kept (cheaper while animating).
    public init(fitting extent: [V3], camera: Camera, size: V2, margin: Double = 0.05) {
        let mid = extent.isEmpty ? V3(0, 0.9, 0) : extent.reduce(V3.zero, +) / Double(extent.count)
        let raw = Projector(camera: camera, size: .zero, target: V3(mid.x, 0.9, mid.z), zoom: 1)
        var lo = V2(1e9, 1e9), hi = V2(-1e9, -1e9)
        for p in extent {
            let q = raw.project(p).xy
            lo = V2(min(lo.x, q.x), min(lo.y, q.y)); hi = V2(max(hi.x, q.x), max(hi.y, q.y))
        }
        let inner = size * (1 - 2 * margin)
        let zoom = min(inner.x / max(hi.x - lo.x, 0.01), inner.y / max(hi.y - lo.y, 0.01))
        self.init(camera: camera, size: size, target: raw.target, zoom: zoom, shift: (lo + hi) * (-0.5 * zoom))
    }

    public func project(_ p: V3) -> Projected {
        let q = p - target, z = dot(q, toward)
        let s = zoom * camera.distance / (camera.distance - z)
        return Projected(xy: V2(size.x / 2 + shift.x + dot(q, right) * s, size.y / 2 + shift.y - dot(q, up) * s), depth: z, scale: s)
    }
    public func callAsFunction(_ p: V3) -> V2 { project(p).xy }
    /// Unit direction from a point to the viewer. A surface is visible where `dot(normal, viewer(from: p)) > 0`.
    public func viewer(from p: V3) -> V3 { normalize(target + toward * camera.distance - p) }
    /// Screen right, screen up and towards the viewer, as world directions.
    public var axes: (right: V3, up: V3, toward: V3) { (right, up, toward) }
    /// Points per metre at the middle of the picture; line widths scale with it.
    public var pointsPerMetre: Double { zoom }
}

extension Movement {
    /// Points around everything the movement ever covers, for fitting a camera.
    public var extent: [V3] {
        var out: [V3] = []
        for i in 0...4 {
            let s = scene(atProgress: Double(i) / 4)
            for j in Joint.all {
                let r = switch j {
                case .ball, .heel, .toe, .crown: 0.03
                case .grip, .wrist: 0.05
                default: 0.09
                }
                let p = s.pose[j]
                out += [p + V3(r, 0, 0), p - V3(r, 0, 0), p + V3(0, 0, r), p - V3(0, 0, r), p + V3(0, j == .crown ? 0.01 : r, 0)]
            }
            if i == 0 { out += s.floorRing }
            for e in s.equipment { out += e.solid.corners }
        }
        return out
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
