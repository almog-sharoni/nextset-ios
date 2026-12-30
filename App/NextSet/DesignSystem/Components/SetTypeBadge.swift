import LiftCore
import SwiftUI

/// The badge at the start of a set row: the number of a working set, or a letter for a warm-up (W),
/// drop (D) or failure (F) set (docs/DESIGN.md section 4.2).
///
/// The letter and the ring around it carry the type; the badge has no colour of its own. VoiceOver reads
/// the full name ("Warm-up set", "Set 2"). The badge is 32 pt at the default text size and is not a
/// button: wrap it in one and add `minimumHitTarget()` to make it tappable.
struct SetTypeBadge: View {
    private let type: SetType
    private let number: Int?

    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = 32

    /// Creates a badge.
    /// - Parameters:
    ///   - type: The set's type.
    ///   - number: For a working set, its number among the working sets of the exercise, counting from 1.
    init(type: SetType, number: Int? = nil) {
        self.type = type
        self.number = number
    }

    var body: some View {
        symbol
            .font(.system(.headline, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Theme.fill, in: Circle())
            .overlay {
                if type != .working {
                    Circle().strokeBorder(Theme.ink.opacity(0.6), lineWidth: 1.5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityName)
    }

    /// What the badge shows: the set number, or the localized letter of the type.
    private var symbol: Text {
        switch type {
        case .working:
            if let number {
                return Text(verbatim: String(number))
            }
            return Text(verbatim: "•")
        case .warmup:
            return Text("W", comment: "One-letter badge of a warm-up set")
        case .drop:
            return Text("D", comment: "One-letter badge of a drop set")
        case .failure:
            return Text("F", comment: "One-letter badge of a set taken to failure")
        }
    }

    private var accessibilityName: Text {
        switch type {
        case .working:
            if let number {
                return Text("Set \(number)", comment: "VoiceOver: a working set and its number")
            }
            return Text("Working set", comment: "VoiceOver: a set that counts towards progression")
        case .warmup:
            return Text("Warm-up set", comment: "VoiceOver: set type")
        case .drop:
            return Text("Drop set", comment: "VoiceOver: set type")
        case .failure:
            return Text("Set to failure", comment: "VoiceOver: set type")
        }
    }

    /// The localized name of a set type, for pickers and menus: Warm-up, Working, Drop, Failure.
    static func name(of type: SetType) -> LocalizedStringResource {
        switch type {
        case .warmup: LocalizedStringResource("Warm-up", comment: "Set type")
        case .working: LocalizedStringResource("Working", comment: "Set type: a set that counts towards progression")
        case .drop: LocalizedStringResource("Drop", comment: "Set type: drop set")
        case .failure: LocalizedStringResource("Failure", comment: "Set type: a set taken to failure")
        }
    }
}

#Preview("Set type badges") {
    HStack(spacing: Theme.Spacing.m) {
        SetTypeBadge(type: .warmup)
        SetTypeBadge(type: .working, number: 1)
        SetTypeBadge(type: .working, number: 2)
        SetTypeBadge(type: .drop)
        SetTypeBadge(type: .failure)
    }
    .padding()
    .screenBackground()
}
