import Foundation
import MotionKit

/// A 4x4 matrix, column by column, as `float4x4` in a shader.
public struct Mat4: Sendable, Equatable {
    public var c0, c1, c2, c3: SIMD4<Float>

    public init(_ c0: SIMD4<Float>, _ c1: SIMD4<Float>, _ c2: SIMD4<Float>, _ c3: SIMD4<Float>) {
        self.c0 = c0; self.c1 = c1; self.c2 = c2; self.c3 = c3
    }
    public static let identity = Mat4(SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1))

    public static func * (m: Mat4, v: SIMD4<Float>) -> SIMD4<Float> {
        let a: SIMD4<Float> = m.c0 * v.x + m.c1 * v.y
        let b: SIMD4<Float> = m.c2 * v.z + m.c3 * v.w
        return a + b
    }
    public static func * (a: Mat4, b: Mat4) -> Mat4 { Mat4(a * b.c0, a * b.c1, a * b.c2, a * b.c3) }

    /// World to eye: `toward` points from the thing that is looked at to the eye.
    static func look(from eye: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>, toward: SIMD3<Double>) -> Mat4 {
        func column(_ x: Double, _ y: Double, _ z: Double, _ w: Double) -> SIMD4<Float> { SIMD4(Float(x), Float(y), Float(z), Float(w)) }
        return Mat4(column(right.x, up.x, toward.x, 0), column(right.y, up.y, toward.y, 0), column(right.z, up.z, toward.z, 0),
                    column(-dot(right, eye), -dot(up, eye), -dot(toward, eye), 1))
    }
    /// The eye looks along -z; depth goes from 0 (near) to 1 (far), as Metal wants it.
    static func perspective(fieldOfView: Double, aspect: Double, near: Double, far: Double) -> Mat4 {
        let y = 1 / tan(fieldOfView * .pi / 360), x = y / aspect, z = far / (near - far)
        return Mat4(SIMD4(Float(x), 0, 0, 0), SIMD4(0, Float(y), 0, 0), SIMD4(0, 0, Float(z), -1), SIMD4(0, 0, Float(z * near), 0))
    }
    static func parallel(half: Double, near: Double, far: Double) -> Mat4 {
        let z = 1 / (near - far)
        return Mat4(SIMD4(Float(1 / half), 0, 0, 0), SIMD4(0, Float(1 / half), 0, 0), SIMD4(0, 0, Float(z), 0), SIMD4(0, 0, Float(z * near), 1))
    }
}

/// The eye of one picture.
public struct BodyEye: Sendable, Equatable {
    /// World to the picture.
    public var view: Mat4
    public var position: SIMD3<Double>

    /// - Parameters:
    ///   - yaw: Degrees around the lifter, 0 = from the front, 90 = the lifter's left side.
    ///   - aspect: Width by height.
    public init(_ shot: BodyFraming.Shot, yaw: Double, pitch: Double, fieldOfView: Double, aspect: Double) {
        let axes = Self.axes(yaw: yaw, pitch: pitch)
        let distance = shot.size / 2 / tan(fieldOfView * .pi / 360) / min(1, aspect)
        position = shot.at + axes.toward * distance
        let lens = Mat4.perspective(fieldOfView: fieldOfView, aspect: aspect, near: max(distance - 3, 0.1), far: distance + 5)
        view = lens * Mat4.look(from: position, right: axes.right, up: axes.up, toward: axes.toward)
    }

    static func axes(yaw: Double, pitch: Double) -> (right: SIMD3<Double>, up: SIMD3<Double>, toward: SIMD3<Double>) {
        let y = yaw * .pi / 180, p = pitch * .pi / 180
        return (SIMD3(cos(y), 0, -sin(y)), SIMD3(-sin(y) * sin(p), cos(p), -cos(y) * sin(p)), SIMD3(sin(y) * cos(p), sin(p), cos(y) * cos(p)))
    }
}
