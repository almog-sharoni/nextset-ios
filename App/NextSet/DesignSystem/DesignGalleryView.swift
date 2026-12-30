import LiftCore
import LiftData
import SwiftUI

/// Every design-system component on one screen. Not part of the product: it is reachable only when the
/// app is launched by the UI tests with `-uiTestingGallery` (a row in the More tab), so that the
/// screenshot tour shows the components in English and Hebrew, light and dark, and at the largest
/// text size.
struct DesignGalleryView: View {
    @Environment(AppServices.self) private var services
    @State private var selectedType: SetType = .working
    /// How many body measurements the store holds: what the delete demo below leaves behind.
    @State private var measurementCount = 0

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
                        .numbersLeftToRight()
                        WeightText(kilograms: nil, style: .large)
                        ReasonLine(.increase, verbatim: LTR.isolate("42.5 kg \(Formatting.timesSign) 10"))
                        ReasonLine(.hold, text: "No history yet · start light")
                    }
                }

                AdaptiveStack {
                    StatTile(value: "52:10", caption: "Duration", systemImage: "clock")
                    StatTile(value: "18", caption: "Sets")
                    StatTile(value: nil, caption: "Volume")
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    ForEach(PlateColor.specColors, id: \.self) { plate in
                        AdaptiveStack {
                            PlateBadge("Upper A", plate: plate)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            PlateBadge("Lower B", plate: plate, style: .bar)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            PlateBadge(plate.hex, plate: plate, style: .filled)
                                .frame(maxWidth: .infinity, alignment: .leading)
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
                    // A stock prominent button draws a white label on the accent. The accent is ink, which
                    // is near white in dark mode, so the label needs `Theme.onInk` to stay readable
                    // (docs/decisions/shell.md, "Neutral accent"). Features use `PrimaryButton` instead.
                    Button {} label: {
                        Text("Continue")
                            .foregroundStyle(Theme.onInk)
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

                // The real delete-and-undo path, on the throw-away store of a UI-test launch: a body
                // weight is logged and deleted at once through `BodyStore` with the app's `UndoService`.
                // The toast is the shell's; Undo puts the measurement back, so the count goes up by one.
                SecondaryButton("Delete", systemImage: "trash", role: .destructive) {
                    deleteAMeasurement()
                }
                .accessibilityIdentifier("gallery.showToast")
                Text(verbatim: "measurements=\(measurementCount)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("gallery.measurementCount")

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
        .task(id: services.changes.body) {
            measurementCount = (try? services.body.measurements().count) ?? 0
        }
        .toolbar {
            // Shows how the system draws a confirmation action with the neutral accent, in light and dark.
            ToolbarItem(placement: .confirmationAction) {
                Button {} label: {
                    Text("Continue")
                }
                .accessibilityIdentifier("gallery.confirm")
            }
        }
    }
}

private extension DesignGalleryView {
    /// Logs a body weight and deletes it again, undoably.
    func deleteAMeasurement() {
        do {
            let measurement = try services.body.logWeight(80)
            try services.body.delete(measurement.id, undo: services.undo)
        } catch {
            assertionFailure("The gallery's delete demo failed: \(error)")
        }
    }
}

#Preview("Gallery") {
    NavigationStack {
        DesignGalleryView()
    }
    .shellPreviewEnvironment()
}
