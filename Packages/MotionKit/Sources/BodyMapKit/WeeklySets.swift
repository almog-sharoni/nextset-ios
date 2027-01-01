/// Weekly working sets per muscle as a few steps. A set counts for its exercise's muscle group only
/// (helping muscles and warm-ups are not counted); say so next to the map. Always show the number and the legend next to the tint.
public enum WeeklySetsStep: Int, Sendable, CaseIterable, Comparable {
    case none, low, medium, high, veryHigh

    public init(sets: Int) {
        switch sets {
        case ..<1: self = .none
        case 1...4: self = .low
        case 5...7: self = .medium
        case 8...10: self = .high
        default: self = .veryHigh
        }
    }

    /// Range label for the legend (digits only, so it needs no translation).
    public var label: String {
        switch self {
        case .none: "0"
        case .low: "1–4"
        case .medium: "5–7"
        case .high: "8–10"
        case .veryHigh: "11+"
        }
    }

    /// Fill as 0xRRGGBB (docs/DESIGN.md 2.3): the greens of a muscle without a workout. In dark mode the map gets lighter with more
    /// sets; "none" is the neutral colour of an untrained muscle.
    public func rgb(dark: Bool) -> UInt32 {
        let ramp: [UInt32] = dark
            ? [0x3A434F, 0x0E6F49, 0x159663, 0x1EC381, 0x5CF2B5]
            : [0xD3DAE2, 0x40C989, 0x0DA569, 0x058553, 0x00663E]
        return ramp[rawValue]
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}
