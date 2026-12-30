import SwiftUI

/// One figure with its caption: duration, sets, volume on the finish screen and in workout details
/// (docs/DESIGN.md section 2).
///
/// The value is text that the caller has already formatted (LiftCore `Formatting`); it is drawn left to
/// right in every language. An unknown value is passed as `nil` and shown as "–", never as 0.
struct StatTile: View {
    private let value: String?
    private let caption: Text
    private let systemImage: String?

    /// Creates a tile.
    /// - Parameters:
    ///   - value: The formatted figure, for example `"1:05:30"` or `"12"`; `nil` when it is not known.
    ///   - caption: What the figure is; the English text is the String Catalog key.
    ///   - systemImage: An optional SF Symbol shown before the caption.
    init(value: String?, caption: LocalizedStringResource, systemImage: String? = nil) {
        self.value = value
        self.caption = Text(caption)
        self.systemImage = systemImage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(verbatim: LTR.isolate(value ?? "–"))
                .font(.numberL)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: Theme.Spacing.xxs) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .accessibilityHidden(true)
                }
                caption
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(Theme.Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.cardBackground,
            in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(value.map { Text(verbatim: $0) } ?? Text("Not recorded", comment: "VoiceOver: a value that is unknown"))
    }
}

#Preview("Stat tiles") {
    VStack(spacing: Theme.Spacing.s) {
        HStack(spacing: Theme.Spacing.s) {
            StatTile(value: "1:05:30", caption: "Duration", systemImage: "clock")
            StatTile(value: "17", caption: "Sets", systemImage: "checkmark.circle")
        }
        HStack(spacing: Theme.Spacing.s) {
            StatTile(value: "8,420", caption: "Volume", systemImage: "scalemass")
            StatTile(value: nil, caption: "Records", systemImage: "trophy")
        }
    }
    .padding()
    .screenBackground()
}
