import Foundation
import MotionKit

/// A limb as a round rod: it takes light away from the floor, the equipment and the body itself.
public struct BodyCapsule: Sendable, Equatable {
    public var a, b: SIMD3<Double>
    public var radius: Double
    /// Room for them in the shader.
    public static let count = 16
}

extension BodyCapsule {
    static func all(_ pose: Pose) -> [BodyCapsule] {
        func at(_ bone: Bone, _ x: Double, _ y: Double, _ z: Double) -> V3 { pose[bone: bone].point(V3(x, y, z)) }
        var out = [
            BodyCapsule(a: at(.head, 0, 0.03, 0), b: at(.head, 0, 0.11, 0.01), radius: 0.085),
            BodyCapsule(a: at(.thorax, -0.075, 0.10, -0.005), b: at(.thorax, 0.075, 0.10, -0.005), radius: 0.115),
            BodyCapsule(a: at(.lumbar, -0.05, 0.06, 0.01), b: at(.lumbar, 0.05, 0.06, 0.01), radius: 0.105),
            BodyCapsule(a: at(.pelvis, -0.065, -0.02, -0.01), b: at(.pelvis, 0.065, -0.02, -0.01), radius: 0.115),
        ]
        for s in Side.allCases {
            let low = V3(0, -0.05, 0), up = V3(0, 0.02, 0)
            out.append(BodyCapsule(a: pose[.shoulder(s)], b: pose[.elbow(s)], radius: 0.047))
            out.append(BodyCapsule(a: pose[.elbow(s)], b: pose[.wrist(s)], radius: 0.038))
            out.append(BodyCapsule(a: pose[.wrist(s)], b: at(.hand(s), 0, 0.08, 0), radius: 0.042))
            out.append(BodyCapsule(a: pose[.hip(s)], b: pose[.knee(s)], radius: 0.074))
            out.append(BodyCapsule(a: pose[.knee(s)], b: pose[.ankle(s)], radius: 0.05))
            out.append(BodyCapsule(a: pose[.ankle(s)] + low, b: pose[.toe(s)] + up, radius: 0.045))
        }
        return out
    }
}

/// Everything one picture needs beside the points: eye, lamps, colours. One block of `float4` for the shader (`Studio` in
/// ``BodyShaders``).
public struct BodyStudio: Sendable {
    public var eye: BodyEye
    /// World to the shadow map.
    public var sun: Mat4
    public let hasFloor: Bool
    public let numbers: [SIMD4<Float>]

    /// - Parameters:
    ///   - middle: The middle of everything that is drawn, and `reach`: metres from there to the farthest point.
    ///   - yaw: The lamps turn with the eye.
    ///   - floor: False when the eye is at the height of the floor or the picture shows the person alone.
    public init(eye: BodyEye, yaw: Double, middle: SIMD3<Double>, reach: Double, capsules: [BodyCapsule], light: BodyLight, colours: BodyColours, floor: Bool, hasEdge: Bool) {
        self.eye = eye
        hasFloor = floor
        let y = yaw * .pi / 180, c = cos(y), s = sin(y)
        func turned(_ x: Double, _ h: Double, _ z: Double) -> SIMD3<Double> { RigMath.norm(SIMD3(x * c + z * s, h, z * c - x * s)) }
        let key = turned(-1.75, 3.3, 2.0), back = turned(1.6, 0.9, -1.5), side = turned(1, 0.2, 0.6)
        // The lamp of the shadow: its picture holds the whole scene, so it is as sharp as the scene allows.
        let right = RigMath.norm(RigMath.cross(SIMD3(0, 1, 0), key)), up = RigMath.cross(key, right), half = min(max(reach, 0.9), 2.2)
        sun = Mat4.parallel(half: half, near: 0.1, far: 2 * half + 1.2) * Mat4.look(from: middle + key * (half + 0.6), right: right, up: up, toward: key)

        func row(_ v: SIMD3<Double>, _ w: Double = 0) -> SIMD4<Float> { SIMD4(Float(v.x), Float(v.y), Float(v.z), Float(w)) }
        func row(_ v: SIMD3<Float>, _ w: Float = 0) -> SIMD4<Float> { SIMD4(v, w) }
        func colour(_ rgb: UInt32) -> SIMD4<Float> { SIMD4(BodyColours.linear(rgb), 1) }
        let view = eye.view
        var n: [SIMD4<Float>] = [view.c0, view.c1, view.c2, view.c3, sun.c0, sun.c1, sun.c2, sun.c3]
        n += [row(eye.position), row(key), row(back), row(side)]
        n += [row(light.key), row(light.sky), row(light.ground), row(light.rim)]
        n.append(SIMD4(light.shine, light.edge, light.shadow, hasEdge ? 0 : 1))
        n.append(row(BodyColours.linear(light.floor), floor ? light.floorDark : 0))
        n.append(row(middle, half))
        n += [colours.body, colours.shade, colours.shorts, colours.top, colours.hair, colours.sock, colours.shoe, colours.sole, colours.main, colours.helping].map(colour)
        n += colours.gear.map(colour)
        let far = BodyCapsule(a: SIMD3(0, -9, 0), b: SIMD3(0, -9, 0), radius: 0.01)
        let rods = (0..<BodyCapsule.count).map { $0 < capsules.count ? capsules[$0] : far }
        n += rods.map { row($0.a, $0.radius) }
        n += rods.map { row($0.b) }
        numbers = n
    }
}
