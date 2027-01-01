import LiftCore
import SwiftUI
import UIKit

/// The colour of a workout (drawing 51b): the ten plate colours with their names, and **Another colour** with the
/// system picker. A colour that other workouts use says so to VoiceOver.
///
/// Identifiers for UI tests: `plateColor.<slug>` (`plateColor.red` …), `plateColor.other`, `sheet.close`.
struct PlanColorSheet: View {
    let name: String
    let selection: String
    /// The names of the workouts of the plan that use a colour, by normalized hex.
    let usedBy: [String: [String]]
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isPickingAnother = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                SheetHeader("Colour of \(name)") { dismiss() }
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: dynamicTypeSize.isAccessibilitySize ? 2 : 5),
                    spacing: 22
                ) {
                    ForEach(SeedData.defaultPlateColors, id: \.self) { hex in
                        option(hex)
                    }
                }
                .padding(.top, 28)
                QuietButton("Another colour") { isPickingAnother = true }
                    .padding(.top, 36)
                    .accessibilityIdentifier("plateColor.other")
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        .presentationDetents([.height(500), .large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isPickingAnother) {
            SystemColorPicker(hex: selection) { hex in
                onPick(hex)
            }
            .ignoresSafeArea()
        }
    }

    private func option(_ hex: String) -> some View {
        let colors = WorkoutColors(hex: hex)
        let isSelected = selection.caseInsensitiveCompare(hex) == .orderedSame
        let users = usedBy[hex.uppercased()] ?? []
        let colorName = PlanText.colorName(hex: hex)
        return Button {
            onPick(hex)
            dismiss()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(colors.plate)
                        .overlay { Circle().strokeBorder(colors.plateEdge, lineWidth: 1.5) }
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(colors.onPlate)
                    } else {
                        Circle().fill(Theme.page).frame(width: 15, height: 15)
                    }
                }
                .frame(width: 56, height: 56)
                .padding(5)
                .overlay {
                    if isSelected { Circle().strokeBorder(Theme.ink, lineWidth: 2) }
                }
                Text(verbatim: colorName)
                    .typeStyle(.small)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(Text(verbatim: ([colorName] + users).joined(separator: ", ")))
        .accessibilityIdentifier("plateColor.\(PlanText.colorSlug(hex: hex))")
    }
}

/// The system's colour picker as a sheet of its own, so that the button that opens it can look like the others.
private struct SystemColorPicker: UIViewControllerRepresentable {
    let hex: String
    let onPick: (String) -> Void

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let controller = UIColorPickerViewController()
        controller.supportsAlpha = false
        var number: UInt64 = 0
        if Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&number) {
            controller.selectedColor = UIColor(
                red: CGFloat((number >> 16) & 255) / 255,
                green: CGFloat((number >> 8) & 255) / 255,
                blue: CGFloat(number & 255) / 255,
                alpha: 1
            )
        }
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIColorPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        private let onPick: (String) -> Void

        init(onPick: @escaping (String) -> Void) {
            self.onPick = onPick
        }

        func colorPickerViewController(
            _ controller: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool
        ) {
            guard !continuously else { return }
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return }
            func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
            onPick(String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue)))
        }
    }
}
