import SwiftUI

/// A row of filters that scrolls sideways to both edges of the screen (docs/DESIGN.md 4.2 Chip, drawing 53). Give the
/// row no side margin; the first chip stands on the margin of the screen.
///
/// ```swift
/// FilterChipRow {
///     FilterChip(BodyPart.chest.displayName(), isSelected: part == .chest, identifier: "library.filter.muscle.chest") { … }
/// }
/// ```
struct FilterChipRow<Chips: View>: View {
    @ViewBuilder let chips: Chips

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) { chips }
                .padding(.horizontal, Theme.Spacing.margin)
        }
        .scrollIndicators(.hidden)
    }
}

/// One filter: quiet, and tinted when it is chosen.
struct FilterChip: View {
    private let title: String
    private let isSelected: Bool
    private let identifier: String
    private let action: () -> Void

    init(_ title: String, isSelected: Bool, identifier: String, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.identifier = identifier
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .typeStyle(.second)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? WorkoutColors.plain.chosenText : Theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(isSelected ? WorkoutColors.plain.chosenFill : Theme.soft, in: Capsule())
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
