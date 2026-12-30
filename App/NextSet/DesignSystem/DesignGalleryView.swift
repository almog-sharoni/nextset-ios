import LiftCore
import LiftData
import SwiftUI

/// Every design-system component on one screen. Not part of the product: it is reachable only when the
/// app is launched by the UI tests with `-uiTestingGallery` (a row in the More tab), so that the
/// screenshot tour shows the components in English and Hebrew, light and dark, and at the largest
/// text size.
struct DesignGalleryView: View {
    @Environment(UndoToastCenter.self) private var toasts
    @State private var selectedType: SetType = .working
    @State private var undoCount = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                SectionHeader("Records", actionTitle: "See all") {}

                Card {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        PlateBadge("Upper A", plate: .red, style: .filled)
                        HStack(spacing: Theme.Spacing.m) {
                            WeightText(kilograms: 42.5, style: .extraLarge)
                            Text(verbatim: LTR.isolate("\(Formatting.timesSign) 12"))
                                .font(.numberXL)
                        }
                        WeightText(kilograms: nil, style: .large)
                        ReasonLine(.increase, verbatim: LTR.isolate("42.5 kg \(Formatting.timesSign) 10"))
                        ReasonLine(.hold, text: "No history yet · start light")
                    }
                }

                HStack(spacing: Theme.Spacing.s) {
                    StatTile(value: "52:10", caption: "Duration", systemImage: "clock")
                    StatTile(value: "18", caption: "Sets")
                    StatTile(value: nil, caption: "Volume")
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    ForEach(PlateColor.specColors, id: \.self) { plate in
                        HStack(spacing: Theme.Spacing.s) {
                            PlateBadge("Upper A", plate: plate)
                            Spacer(minLength: 0)
                            PlateBadge("Lower B", plate: plate, style: .bar)
                            Spacer(minLength: 0)
                            PlateBadge(plate.hex, plate: plate, style: .filled)
                        }
                    }
                }

                HStack(spacing: Theme.Spacing.s) {
                    SetTypeBadge(type: .warmup)
                    SetTypeBadge(type: .working, number: 2)
                    SetTypeBadge(type: .drop)
                    SetTypeBadge(type: .failure)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.xs) {
                        ForEach(SetType.allCases, id: \.self) { type in
                            Chip(SetTypeBadge.name(of: type), isSelected: selectedType == type) {
                                selectedType = type
                            }
                        }
                    }
                }

                VStack(spacing: Theme.Spacing.s) {
                    PrimaryButton("Start workout", systemImage: "play.fill") {}
                    PrimaryButton("Finish workout", plate: .yellow) {}
                    PrimaryButton("Start workout", plate: .blue) {}
                    SecondaryButton("Keep logging") {}
                    SecondaryButton("Discard workout", systemImage: "trash", role: .destructive) {}
                    Button {} label: {
                        Text("Continue")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    ReasonLine(.positive, text: "Records")
                    ReasonLine(.warning, text: "Before you reinstall the app, save a copy of the data files. They hold everything you logged.")
                    ReasonLine(.decrease, text: "You can change this later in Settings.")
                }

                SecondaryButton("Delete set", systemImage: "trash", role: .destructive) {
                    toasts.show(String(localized: "Set deleted", comment: "Undo toast after deleting a set")) {
                        undoCount += 1
                    }
                }
                .accessibilityIdentifier("gallery.showToast")
                Text(verbatim: "undo=\(undoCount)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("gallery.undoCount")

                EmptyState(
                    systemImage: "list.bullet.clipboard",
                    title: "No plan yet",
                    message: "Create a plan to see your workouts here.",
                    actionTitle: "Create a plan"
                ) {}
            }
            .padding(Theme.Spacing.m)
        }
        .screenBackground()
        .navigationTitle(Text(verbatim: "Design system"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Gallery") {
    NavigationStack {
        DesignGalleryView()
    }
    .shellPreviewEnvironment()
}
