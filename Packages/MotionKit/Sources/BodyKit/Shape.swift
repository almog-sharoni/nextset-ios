import Foundation

// Corrections of the skin: what an elastic simulation of the flesh does better than plain skinning, learned once and
// replayed as a weighted sum of small offsets. The weights are simple functions of the joint angles. Muscles that
// shorten grow a little thicker.

public enum BodyShape {
    /// The joints in the order of the correction tables.
    public static let joints = ["shoulderL", "hipL", "elbowL", "kneeL", "wristL", "shoulderR", "hipR", "elbowR", "kneeR", "wristR", "spine"]
    /// Numbers per joint, in the order of ``joints``.
    public static let featureCounts = [13, 13, 3, 3, 4, 13, 13, 3, 3, 4, 3]

    /// Numbers that describe the bend of every joint, all 0 in the rest pose, in the order of ``joints``.
    static func features(_ a: BodyRig.Angles) -> [[Double]] {
        var out = [[Double]](repeating: [], count: joints.count)
        let degree = Double.pi / 180
        for s in 0..<2 {
            let side = a[s], sign = s == 0 ? 1.0 : -1.0, base = s * 5
            // Direction of a limb against the trunk: the limb's turn applied to the axes, mirrored for the right side,
            // so both sides speak the same language.
            func limb(_ q0: SIMD4<Double>, _ t: Double) -> [Double] {
                let q = q0.w < 0 ? q0 * -1 : q0
                let X = 2 * q.w * q.x, Y = 2 * q.w * q.y * sign, Z = 2 * q.w * q.z * sign, c = 1 - (2 * q.w * q.w - 1)
                return [X, Y, Z, c, X * X, Z * Z, X * Z, c * c, X * c, Z * c, t, t * t, t * c]
            }
            out[base] = limb(side.arm, side.armTwist * sign)
            out[base + 1] = limb(side.leg, side.legTwist * sign)
            let e = max(side.elbow - 44 * degree, -44 * degree), k = side.knee
            out[base + 2] = [e, e * e, e * e * e]
            out[base + 3] = [k, k * k, k * k * k]
            let w = side.twist * sign
            out[base + 4] = [w, w * w, side.wrist, side.wrist * side.wrist]
        }
        out[10] = [a.spine, a.spine * a.spine, 0]
        return out
    }

    /// The muscles that swell, and by how many metres at most.
    public static let swelling: [(muscle: String, size: Double)] = [("biceps", 0.0055), ("triceps", 0.004), ("hamstrings", 0.004), ("forearms", 0.0015)]

    /// How far each of ``swelling`` is swollen on one side, 0...1.
    static func swell(_ a: BodyRig.SideAngles) -> [Float] {
        [a.elbow / 2.3, 1 - a.elbow / 1.2, a.knee / 2 - 0.1, a.elbow / 2.3].map { Float(min(max($0, 0), 1)) }
    }
}
