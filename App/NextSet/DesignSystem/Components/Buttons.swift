import SwiftUI

/// The main action of a screen: full width, at least 52 pt high, prominent (docs/DESIGN.md section 2).
///
/// Without a plate colour the button is drawn in the app's neutral ink; on the screens of a workout pass
/// the workout's ``PlateColor`` and the button takes that colour with a readable label.
///
/// ```swift
/// PrimaryButton("Start workout", systemImage: "play.fill", plate: PlateColor(hex: day.colorHex)) { start() }
/// ```
struct PrimaryButton: View {
    private let title: Text
    private let systemImage: String?
    private let plate: PlateColor?
    private let action: () -> Void

    /// Creates a primary button with a localized title.
    /// - Parameters:
    ///   - title: The label; the English text is the String Catalog key.
    ///   - systemImage: An optional SF Symbol shown before the title.
    ///   - plate: The plate colour of the workout the action belongs to; `nil` for the neutral ink.
    ///   - action: What the button does.
    init(
        _ title: LocalizedStringResource,
        systemImage: String? = nil,
        plate: PlateColor? = nil,
        action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.plate = plate
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ButtonLabel(title: title, systemImage: systemImage, minHeight: Theme.Size.primaryControl)
        }
        .buttonStyle(PrimaryButtonStyle(plate: plate))
    }
}

/// A second, quieter action next to or below a ``PrimaryButton``: full width, at least 44 pt high.
struct SecondaryButton: View {
    private let title: Text
    private let systemImage: String?
    private let role: ButtonRole?
    private let action: () -> Void

    /// Creates a secondary button with a localized title.
    /// - Parameters:
    ///   - title: The label; the English text is the String Catalog key.
    ///   - systemImage: An optional SF Symbol shown before the title.
    ///   - role: `.destructive` draws the label in ``Theme/negative``.
    ///   - action: What the button does.
    init(
        _ title: LocalizedStringResource,
        systemImage: String? = nil,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.role = role
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            ButtonLabel(title: title, systemImage: systemImage, minHeight: Theme.Size.minHitTarget)
        }
        .buttonStyle(SecondaryButtonStyle(isDestructive: role == .destructive))
    }
}

/// Symbol and title of a full-width button. The title wraps instead of truncating at large text sizes.
private struct ButtonLabel: View {
    let title: Text
    let systemImage: String?
    let minHeight: CGFloat

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            title
                .multilineTextAlignment(.center)
        }
        .font(.headline)
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: minHeight)
    }
}

/// The look of a ``PrimaryButton``. Use it directly for a button whose label is not a plain title.
struct PrimaryButtonStyle: ButtonStyle {
    /// The plate colour to fill the button with; `nil` for the neutral ink.
    var plate: PlateColor?

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(plate?.onFill ?? Theme.onInk)
            .background(
                plate?.fill ?? Theme.ink,
                in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(.rect)
    }
}

/// The look of a ``SecondaryButton``.
struct SecondaryButtonStyle: ButtonStyle {
    /// Draws the label in ``Theme/negative``.
    var isDestructive = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isDestructive ? Theme.negative : Theme.ink)
            .background(
                Theme.fill,
                in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(.rect)
    }
}

#Preview("Buttons") {
    VStack(spacing: Theme.Spacing.s) {
        PrimaryButton("Start workout", systemImage: "play.fill") {}
        PrimaryButton("Start workout", systemImage: "play.fill", plate: .yellow) {}
        PrimaryButton("Finish workout", plate: .red) {}
            .disabled(true)
        SecondaryButton("Keep logging") {}
        SecondaryButton("Discard workout", systemImage: "trash", role: .destructive) {}
    }
    .padding()
    .screenBackground()
}

#Preview("Buttons, Hebrew, large text") {
    VStack(spacing: Theme.Spacing.s) {
        PrimaryButton("Start workout", systemImage: "play.fill", plate: .blue) {}
        SecondaryButton("Keep logging") {}
    }
    .padding()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
    .dynamicTypeSize(.accessibility3)
}
