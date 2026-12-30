import Foundation

/// Shared by the leg curl and leg extension machines: a leg that swings from a resting thigh, and the roller lever on it.
enum LegLever {
    /// A free leg: the thigh points along `thigh` from the hip joint, the knee is bent by `flexion` degrees (the shin turns
    /// around the lifter's left-right axis) and the foot stands at a right angle to the shin, toes pulled up by `dorsi`.
    static func leg(_ side: Side, hips: V3, thigh: V3, flexion: Double, dorsi: Double = 5) -> LegSpec {
        let x = V3(1, 0, 0), shin = rotate(normalize(thigh), around: x, degrees: flexion)
        let foot = rotate(shin, around: x, degrees: -(90 + dorsi)), instep = rotate(foot, around: x, degrees: -90)
        let hip = hips + V3(side.sign * Proportions.hipHalfWidth, 0, 0)
        let ankle = hip + normalize(thigh) * Proportions.thigh + shin * Proportions.shin
        let ball = ankle + foot * Proportions.ankleToBall - instep * Proportions.ankleHeight
        return LegSpec(at: ball, toeOut: 0, slope: degrees(atan2(foot.y, foot.z)))
    }

    /// The padded roller across the lower shins and the two lever arms that carry it from the pivot beside the knees.
    /// `front` 1 = on the shin bone side (extension), -1 = behind the calf (curl). `side`: whose shin moves it.
    static func roller(_ pose: Pose, side: Side, front: Double, from x0: Double = -0.21, to x1: Double = 0.21, discs: [Double] = [-1, 1],
                       holds: [BodyPart]) -> [Equipment] {
        let knee = pose[.knee(side)], shin = normalize(pose[.ankle(side)] - knee)
        let out = rotate(shin, around: V3(1, 0, 0), degrees: -90)
        let c = knee + shin * 0.355 + out * (front * (front > 0 ? 0.078 : 0.082))
        func at(_ x: Double) -> V3 { V3(x, c.y, c.z) }
        var parts: [Equipment] = [.init(.pad, .disc(at(x0), at(x1), radius: 0.05), holds: holds),
                                  .init(.frame, .rod(at(-0.262), at(x0 - 0.002), radius: 0.016)),
                                  .init(.frame, .rod(at(x1 + 0.002), at(0.262), radius: 0.016))]
        for s in [-1.0, 1] {
            let pivot = V3(0.285 * s, knee.y, knee.z)
            parts.append(.beam(pivot, at(0.285 * s), half: 0.017))
            guard discs.contains(s) else { continue }
            parts.append(.init(.pulley, .disc(pivot + V3(0.02 * s, 0, 0), pivot + V3(0.055 * s, 0, 0), radius: 0.055)))
        }
        return parts
    }
}
