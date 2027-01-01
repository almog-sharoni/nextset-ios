import SwiftUI

/// The one main action of a screen: a capsule in the colour of the workout, petrol without one.
///
/// ```swift
/// MainButton("Start") { start() }
/// MainButton("Add \(name)") { … }.disabled(name.isEmpty)
/// ```
///
/// One per screen. Disable it only while a required field is empty.
struct MainButton: View {
    private let title: Text
    private let systemImage: String?
    private let action: () -> Void

    init(_ title: LocalizedStringResource, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            CapsuleLabel(title: title, systemImage: systemImage, style: .button, minHeight: Theme.Size.mainButton)
        }
        .buttonStyle(MainButtonStyle())
    }
}

/// The second choice beside or below a ``MainButton``.
///
/// ```swift
/// QuietButton("Build my own") { … }
/// QuietButton("Delete set", systemImage: "trash", role: .destructive, height: Theme.Size.quietButton) { … }   // in a sheet
/// ```
struct QuietButton: View {
    private let title: Text
    private let systemImage: String?
    private let role: ButtonRole?
    private let height: CGFloat
    private let action: () -> Void

    init(
        _ title: LocalizedStringResource, systemImage: String? = nil, role: ButtonRole? = nil,
        height: CGFloat = Theme.Size.mainButton, action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.role = role
        self.height = height
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            CapsuleLabel(title: title, systemImage: systemImage, style: .body, minHeight: height)
        }
        .buttonStyle(QuietButtonStyle(isDestructive: role == .destructive))
    }
}

/// A button without a fill: a link in the colour of the workout, or `ink` for a neutral one (Swap, +30 s, Skip rest).
///
/// ```swift
/// TextButton("Add exercise", systemImage: "plus") { … }
/// TextButton("Swap", systemImage: "arrow.right.arrow.left", kind: .neutral) { … }
/// TextButton(verbatim: LTR.isolate("+30 s"), kind: .neutral) { … }
/// ```
struct TextButton: View {
    enum Kind: Sendable {
        /// In the colour of the workout, semibold.
        case link
        /// In `ink`, medium.
        case neutral
        /// Delete and discard: red, always with a symbol.
        case destructive
    }

    private let title: Text
    private let systemImage: String?
    private let kind: Kind
    private let action: () -> Void

    @Environment(\.workoutColors) private var colors

    init(_ title: LocalizedStringResource, systemImage: String? = nil, kind: Kind = .link, action: @escaping () -> Void) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.kind = kind
        self.action = action
    }

    /// For a text that is data or was put together before.
    init(verbatim title: String, systemImage: String? = nil, kind: Kind = .link, action: @escaping () -> Void) {
        self.title = Text(verbatim: title)
        self.systemImage = systemImage
        self.kind = kind
        self.action = action
    }

    var body: some View {
        Button(role: kind == .destructive ? .destructive : nil, action: action) {
            HStack(spacing: 7) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .imageScale(kind == .neutral ? .small : .medium)
                        .foregroundStyle(kind == .link ? colors.text : kind == .neutral ? Theme.sub : Theme.destructive)
                        .accessibilityHidden(true)
                }
                title
            }
            .typeStyle(kind == .neutral ? .body : .link)
            .foregroundStyle(kind == .link ? colors.text : kind == .neutral ? Theme.ink : Theme.destructive)
            .multilineTextAlignment(.leading)
            .minimumHitTarget()
        }
        .buttonStyle(FadingButtonStyle())
    }
}

/// A round button of 44 or 60 with a symbol: the cross of a sheet, "…" beside the main button.
///
/// ```swift
/// RoundButton("Close", systemImage: "xmark") { dismiss() }
/// Menu { … } label: { RoundButtonLabel(systemImage: "ellipsis", size: 60) }.accessibilityLabel("More")
/// ```
struct RoundButton: View {
    private let label: LocalizedStringResource
    private let systemImage: String
    private let size: CGFloat
    private let action: () -> Void

    /// - Parameter label: What VoiceOver reads.
    init(_ label: LocalizedStringResource, systemImage: String, size: CGFloat = 44, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            RoundButtonLabel(systemImage: systemImage, size: size)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityLabel(Text(label))
    }
}

/// The look of a ``RoundButton``, for the label of a `Menu`.
struct RoundButtonLabel: View {
    let systemImage: String
    var size: CGFloat = 44
    /// Glass for a button in the corner of a page, like the buttons of the bar; soft everywhere else.
    var isGlass = false

    var body: some View {
        let symbol = Image(systemName: systemImage)
            .font(.system(size: size >= 60 ? 22 : 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .contentShape(Circle())
        if isGlass {
            symbol.glassEffect(.regular.interactive(), in: .circle)
        } else {
            symbol.background(Theme.soft, in: Circle())
        }
    }
}

/// Symbol and title of a full-width capsule. The title wraps at large text sizes.
private struct CapsuleLabel: View {
    let title: Text
    let systemImage: String?
    let style: TypeStyle
    let minHeight: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            title
                .multilineTextAlignment(.center)
        }
        .typeStyle(style)
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Theme.Spacing.m : Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: minHeight)
    }
}

/// The look of ``MainButton`` for a button with a label of your own.
struct MainButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration)
    }

    private struct Styled: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.workoutColors) private var colors
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .foregroundStyle(isEnabled ? colors.onPlate : Theme.sub)
                .background(isEnabled ? colors.plate : Theme.soft, in: Capsule())
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
                .animation(Theme.Motion.setLogged(reduceMotion: reduceMotion), value: configuration.isPressed)
                .onChange(of: configuration.isPressed) { _, pressed in TapLog.note("MainButtonStyle pressed=\(pressed)") }
        }
    }
}

/// The look of ``QuietButton`` for a button with a label of your own.
struct QuietButtonStyle: ButtonStyle {
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isDestructive ? Theme.destructive : Theme.ink)
            .background(Theme.soft, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A button without a fill: half as strong while it is pressed.
struct FadingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .onChange(of: configuration.isPressed) { _, pressed in TapLog.note("FadingButtonStyle pressed=\(pressed)") }
    }
}
