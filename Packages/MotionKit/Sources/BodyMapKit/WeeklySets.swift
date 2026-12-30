/// Weekly working sets per muscle as a few steps. A set counts for its exercise's muscle group only
/// (helping muscles and warm-ups are not counted); say so next to the map. Always show the number and the legend next to the tint.
public enum WeeklySetsStep: Int, Sendable, CaseIterable, Comparable {
    case none, low, medium, high, veryHigh

    public init(sets: Int) {
        switch sets {
        case ..<1: self = .none
        case 1...5: self = .low
        case 6...9: self = .medium
        case 10...15: self = .high
        default: self = .veryHigh
        }
    }

    /// Range label for the legend (digits only, so it needs no translation).
    public var label: String {
        switch self {
        case .none: "0"
        case .low: "1–5"
        case .medium: "6–9"
        case .high: "10–15"
        case .veryHigh: "16+"
        }
    }

    /// Fill as 0xRRGGBB: a teal that is no plate colour. In dark mode the top step is held back so that a
    /// busy muscle does not glare; "none" is the neutral colour of an untrained muscle.
    public func rgb(dark: Bool) -> UInt32 {
        let ramp: [UInt32] = dark
            ? [0x57575F, 0x1D6670, 0x24808B, 0x2F9CA8, 0x55BCC6]
            : [0xD1D1D8, 0xA5DBDD, 0x5CBAC0, 0x16909A, 0x075A66]
        return ramp[rawValue]
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}
