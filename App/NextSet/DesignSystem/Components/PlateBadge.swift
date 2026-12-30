import SwiftUI

/// The name of a workout with its plate colour (docs/DESIGN.md section 2).
///
/// The colour never stands alone: the badge always shows the name next to it, and VoiceOver reads the name.
struct PlateBadge: View {
    /// How the colour is shown next to the name.
    enum Style: Sendable {
        /// A small coloured dot before the name: lists, toolbars, the mini bar.
        case dot
        /// A coloured bar along the leading edge of the name: week tiles, history rows.
        case bar
        /// The name on a capsule filled with the plate colour: card headers.
        case filled
    }

    private let name: String
    private let plate: PlateColor
    private let style: Style

    @ScaledMetric(relativeTo: .headline) private var dotSize: CGFloat = 12
    @ScaledMetric(relativeTo: .headline) private var barWidth: CGFloat = 5

    /// Creates a badge.
    /// - Parameters:
    ///   - name: The workout's name as the user entered it (not translated).
    ///   - plate: The workout's plate colour.
    ///   - style: Dot (default), bar or filled.
    init(_ name: String, plate: PlateColor, style: Style = .dot) {
        self.name = name
        self.plate = plate
        self.style = style
    }

    /// Creates a badge from a stored colour (`colorHex` of a plan day or workout).
    init(_ name: String, colorHex: String, style: Style = .dot) {
        self.init(name, plate: PlateColor(hex: colorHex), style: style)
    }

    var body: some View {
        Group {
            switch style {
            case .dot:
                HStack(spacing: Theme.Spacing.xs) {
                    Circle()
                        .fill(plate.fill)
                        .overlay(Circle().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1))
                        .frame(width: dotSize, height: dotSize)
                    nameText
                }
            case .bar:
                nameText
                    .padding(.leading, barWidth + Theme.Spacing.xs)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(plate.fill)
                            .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1))
                            .frame(width: barWidth)
                    }
            case .filled:
                nameText
                    .foregroundStyle(plate.onFill)
                    .padding(.horizontal, Theme.Spacing.s)
                    .padding(.vertical, Theme.Spacing.xxs + 2)
                    .background(plate.fill, in: Capsule())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
    }

    private var nameText: some View {
        Text(verbatim: name)
            .font(.headline)
            .lineLimit(2)
    }
}

#Preview("Plate badges") {
    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
        ForEach(PlateColor.palette, id: \.self) { plate in
            HStack(spacing: Theme.Spacing.l) {
                PlateBadge("Upper A", plate: plate)
                PlateBadge("Upper A", plate: plate, style: .bar)
                PlateBadge("Upper A", plate: plate, style: .filled)
            }
        }
    }
    .padding()
    .screenBackground()
}
