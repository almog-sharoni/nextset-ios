/// Weekly working sets per muscle as a few steps. Always show the number and the legend next to the tint.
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

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}
