import Foundation
import LiftCore

/// The muscles a figure can show. Finer than `MuscleGroup`: a pulldown works the lats, not the whole "back".
public enum Muscle: String, CaseIterable, Sendable, Hashable {
    case chest, lats, midBack, traps, lowerBack, frontDelts, sideDelts, rearDelts
    case biceps, triceps, forearms, abs, glutes, quads, hamstrings, calves

    /// The group of the exercise catalogue that counts this muscle.
    public var group: MuscleGroup {
        switch self {
        case .chest: .chest
        case .lats, .midBack, .traps, .lowerBack: .back
        case .frontDelts: .shoulders
        case .sideDelts: .sideDelts
        case .rearDelts: .rearDelts
        case .biceps: .biceps
        case .triceps: .triceps
        case .forearms: .forearms
        case .abs: .abs
        case .glutes: .glutes
        case .quads: .quads
        case .hamstrings: .hamstrings
        case .calves: .calves
        }
    }
    /// The skin of this muscle on one side of the body.
    public func regions(on side: Side) -> [SkinRegion] { MuscleMap.regions[MuscleMap.Key(muscle: self, side: side)] ?? [] }
}

/// An area on the skin of a ``Loft``: rows along the part, each with the angles where it begins and ends.
/// Degrees: 0 = front, 90 = lateral, 180 = back, -90 or 270 = medial. On the trunk lateral is the lifter's left.
public struct SkinRegion: Sendable {
    public typealias Row = (t: Double, from: Double, to: Double)
    public var part: BodyPart
    public var rows: [Row]
    public init(_ part: BodyPart, _ rows: [Row]) { self.part = part; self.rows = rows }

    /// The middle of the area on the skin, and the direction it faces.
    public func place(on body: BodyForm) -> (point: V3, normal: V3) {
        let r = edges(at: (rows[0].t + rows[rows.count - 1].t) / 2)
        return body[part].surface((rows[0].t + rows[rows.count - 1].t) / 2, (r.from + r.to) / 2)
    }
    /// Smooth edges between the rows.
    func edges(at t: Double) -> (from: Double, to: Double) {
        let i = clampIndex((rows.lastIndex { $0.t <= t } ?? 0), rows.count - 2), a = rows[i], b = rows[i + 1]
        let h = b.t - a.t, x = clamp((t - a.t) / h, 0, 1)
        func col(_ g: (Row) -> Double) -> Double {
            let s = (g(b) - g(a)) / h
            let ma = i > 0 ? (g(b) - g(rows[i - 1])) / (b.t - rows[i - 1].t) : s
            let mb = i + 2 < rows.count ? (g(rows[i + 2]) - g(a)) / (rows[i + 2].t - a.t) : s
            let x2 = x * x, x3 = x2 * x
            return (2 * x3 - 3 * x2 + 1) * g(a) + (x3 - 2 * x2 + x) * h * ma + (3 * x2 - 2 * x3) * g(b) + (x3 - x2) * h * mb
        }
        return (col { $0.from }, col { $0.to })
    }
}

private func clampIndex(_ i: Int, _ top: Int) -> Int { max(0, min(i, top)) }

/// Where every muscle lies. One table for all exercises and styles: change a muscle here and nowhere else.
public enum MuscleMap {
    struct Key: Hashable, Sendable { var muscle: Muscle; var side: Side }
    static let regions: [Key: [SkinRegion]] = {
        var out: [Key: [SkinRegion]] = [:]
        for m in Muscle.allCases { for s in Side.allCases { out[Key(muscle: m, side: s)] = make(m, s) } }
        return out
    }()
    /// The regions on one part of the body.
    public static func on(_ part: BodyPart) -> [(muscle: Muscle, side: Side, region: SkinRegion)] { byPart[part] ?? [] }
    private static let byPart: [BodyPart: [(muscle: Muscle, side: Side, region: SkinRegion)]] = {
        var out: [BodyPart: [(muscle: Muscle, side: Side, region: SkinRegion)]] = [:]
        for m in Muscle.allCases { for s in Side.allCases { for r in m.regions(on: s) { out[r.part, default: []].append((m, s, r)) } } }
        return out
    }()

    private static func make(_ m: Muscle, _ s: Side) -> [SkinRegion] {
        // The table is written for the left side; on the trunk the right side is its mirror image.
        func trunk(_ rows: SkinRegion.Row...) -> SkinRegion {
            SkinRegion(.trunk, s == .left ? rows : rows.map { ($0.t, -$0.to, -$0.from) })
        }
        func on(_ p: BodyPart, _ rows: SkinRegion.Row...) -> SkinRegion { SkinRegion(p, rows) }
        switch m {
        case .chest:
            return [trunk((0.312, 14, 26), (0.322, 5, 42), (0.342, 3, 56), (0.38, 3, 68), (0.42, 3, 73), (0.448, 4, 69), (0.468, 7, 56), (0.482, 16, 40))]
        case .lats:
            return [trunk((0.085, 169, 174), (0.13, 155, 175), (0.19, 135, 174), (0.25, 113, 169), (0.31, 97, 156), (0.36, 88, 146), (0.40, 86, 140), (0.43, 96, 128))]
        case .midBack:
            return [trunk((0.262, 173, 177), (0.31, 162, 177), (0.36, 152, 177), (0.41, 146, 177), (0.45, 147, 177), (0.48, 156, 177), (0.505, 166, 176))]
        case .traps:
            return [on(.yoke(s), (-0.01, -150, -70), (0.05, -160, -55), (0.11, -150, -60), (0.15, -125, -80))]
        case .lowerBack:
            return [trunk((0.0, 166, 176), (0.04, 152, 176), (0.11, 152, 176), (0.17, 162, 176), (0.21, 171, 176))]
        case .frontDelts:
            return [on(.deltoid(s), (-0.038, 14, 32), (-0.015, -18, 40), (0.03, -30, 44), (0.075, -8, 46), (0.115, 26, 50), (0.135, 42, 52))]
        case .sideDelts:
            return [on(.deltoid(s), (-0.045, 72, 108), (-0.015, 47, 133), (0.03, 50, 130), (0.075, 52, 128), (0.115, 58, 122), (0.150, 80, 100))]
        case .rearDelts:
            return [on(.deltoid(s), (-0.038, 148, 166), (-0.015, 140, 198), (0.03, 136, 210), (0.075, 134, 188), (0.115, 130, 154), (0.135, 128, 138))]
        case .biceps:
            return [on(.upperArm(s), (0.080, -12, 12), (0.105, -40, 40), (0.15, -58, 56), (0.20, -58, 54), (0.24, -42, 38), (0.272, -14, 12))]
        case .triceps:
            return [on(.upperArm(s), (0.045, 166, 196), (0.075, 130, 226), (0.12, 112, 246), (0.17, 108, 250), (0.21, 122, 236), (0.24, 146, 212), (0.258, 166, 194))]
        case .forearms:
            return [on(.forearm(s), (0.0, -25, 25), (0.025, -72, 72), (0.07, -87, 87), (0.12, -80, 80), (0.17, -52, 52), (0.21, -18, 18)),
                    on(.forearm(s), (0.0, 155, 205), (0.025, 108, 252), (0.07, 93, 267), (0.12, 100, 260), (0.17, 128, 232), (0.21, 162, 198))]
        case .abs:
            return [trunk((0.005, 4, 12), (0.04, 4, 20), (0.10, 4, 25), (0.20, 4, 28), (0.27, 4, 27), (0.305, 6, 20))]
        case .glutes:
            return [on(.glute(s), (-0.045, 150, 200), (-0.02, 112, 236), (0.03, 92, 256), (0.08, 92, 256), (0.125, 112, 236), (0.150, 146, 206))]
        case .quads:
            // Outer, front and inner head, down to the knee cap; the inner head reaches lowest.
            return [on(.thigh(s), (0.035, -24, 26), (0.075, -56, 58), (0.14, -78, 80), (0.22, -86, 86), (0.29, -90, 82), (0.34, -92, 66), (0.375, -86, 40), (0.402, -68, 8))]
        case .hamstrings:
            return [on(.thigh(s), (0.075, 160, 200), (0.11, 126, 232), (0.17, 108, 250), (0.25, 106, 254), (0.32, 108, 250), (0.365, 118, 238), (0.40, 138, 224))]
        case .calves:
            return [on(.shin(s), (0.018, 150, 172), (0.045, 118, 178), (0.09, 102, 178), (0.14, 100, 178), (0.185, 116, 178), (0.215, 146, 177)),
                    on(.shin(s), (0.018, 188, 210), (0.045, 182, 244), (0.09, 182, 260), (0.15, 182, 262), (0.20, 182, 246), (0.235, 184, 214))]
        }
    }
}
