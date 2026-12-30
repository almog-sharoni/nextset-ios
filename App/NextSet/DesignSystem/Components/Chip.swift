import SwiftUI

/// A selectable capsule, at least 44 pt high: RIR values, filters, set types (docs/DESIGN.md section 2).
///
/// A selected chip is filled with the ink colour and carries the VoiceOver "selected" trait; an
/// unselected chip has a quiet fill. The difference is one of contrast, not of hue.
struct Chip: View {
    private let title: Text
    private let systemImage: String?
    private let isSelected: Bool
    private let action: () -> Void

    /// Creates a chip with a localized title.
    /// - Parameters:
    ///   - title: The label; the English text is the String Catalog key.
    ///   - systemImage: An optional SF Symbol shown before the title.
    ///   - isSelected: Whether the chip is the chosen one.
    ///   - action: Called when the chip is tapped; the caller changes the selection.
    init(
        _ title: LocalizedStringResource,
        systemImage: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    /// Creates a chip whose title is data or a number and must not be translated ("2–3", an exercise name).
    /// The title is drawn left to right.
    init(
        verbatim title: String,
        systemImage: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = Text(verbatim: title)
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.xxs) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .accessibilityHidden(true)
                }
                title
                    .lineLimit(1)
            }
            .font(.subheadline.weight(isSelected ? .semibold : .regular))
            .padding(.horizontal, Theme.Spacing.m)
            .frame(minWidth: Theme.Size.minHitTarget, minHeight: Theme.Size.minHitTarget)
            .foregroundStyle(isSelected ? Theme.onInk : Theme.ink)
            .background(isSelected ? Theme.ink : Theme.fill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Chips") {
    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Spacing.xs) {
                ForEach(["0", "1", "2", "2–3", "3", "4+"], id: \.self) { value in
                    Chip(verbatim: value, isSelected: value == "2") {}
                }
            }
        }
        HStack(spacing: Theme.Spacing.xs) {
            Chip("Warm-up", isSelected: false) {}
            Chip("Working", isSelected: true) {}
        }
    }
    .padding()
    .screenBackground()
}
