import LiftCore
import LiftData
import SwiftUI

/// The screens of the plan editor below ``PlanRootView``. Pushed with `NavigationLink(value:)`;
/// ``PlanRootView`` registers the destinations.
enum PlanRoute: Hashable, Sendable {
    /// The list of all plans.
    case plans
    /// One plan, active or not.
    case plan(UUID)
    /// One workout (plan day) of a plan.
    case day(UUID)
    /// One exercise (plan item) of a workout.
    case item(day: UUID, item: UUID)
}

/// A workout of the plan as a list row: plate colour and name, below it the weekday and the number of
/// exercises ("Sunday · 6 exercises"). One element for VoiceOver.
struct PlanDayLabel: View {
    let day: PlanDayRecord

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            PlateBadge(day.name, colorHex: day.colorHex, style: .dot)
            Text(verbatim: PlanText.daySubtitle(day))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(day.name), \(PlanText.daySubtitle(day))"))
    }
}

/// A row of a list in reorder mode: what the row shows, and next to it a button that moves it one
/// place up and one that moves it one place down. A way to change the order without dragging;
/// dragging a row works as well. At the accessibility text sizes the buttons sit below the text, so
/// the name keeps the full width.
///
/// The content keeps `identifier`; the buttons are `<identifier>.up` and `<identifier>.down`.
struct PlanReorderRow<Content: View>: View {
    /// The name of what is moved, for VoiceOver ("Move Upper A up").
    let name: String
    /// The identifier of the row.
    let identifier: String
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                content()
                    .accessibilityIdentifier(identifier)
                buttons
            }
        } else {
            HStack(spacing: Theme.Spacing.s) {
                content()
                    .accessibilityIdentifier(identifier)
                buttons
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: Theme.Spacing.xs) {
            PlanRoundButton(systemImage: "arrow.up", isEnabled: canMoveUp, action: onMoveUp)
                .accessibilityLabel(Text("Move \(name) up", comment: "VoiceOver: button that moves a workout or an exercise one place up; the placeholder is its name"))
                .accessibilityIdentifier("\(identifier).up")
            PlanRoundButton(systemImage: "arrow.down", isEnabled: canMoveDown, action: onMoveDown)
                .accessibilityLabel(Text("Move \(name) down", comment: "VoiceOver: button that moves a workout or an exercise one place down; the placeholder is its name"))
                .accessibilityIdentifier("\(identifier).down")
        }
    }
}

/// A square button with one symbol, for rows that hold more than one control: 44 pt, and larger with
/// the text size (up to 64 pt). The symbol stops growing before it would leave the button.
struct PlanRoundButton: View {
    let systemImage: String
    let isEnabled: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var scaledSide: CGFloat = Theme.Size.minHitTarget

    /// The side of the button: never below the minimum hit target, never above 64 pt.
    private var side: CGFloat {
        min(max(scaledSide, Theme.Size.minHitTarget), 64)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(Theme.ink)
                .frame(width: side, height: side)
                .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                .opacity(isEnabled ? 1 : 0.35)
                .contentShape(.rect)
        }
        // A row of a list with several buttons: each needs a style of its own to get its own taps.
        .buttonStyle(.borderless)
        .disabled(!isEnabled)
    }
}

/// A value with a minus and a plus button: planned sets, reps, rest, weight step.
///
/// The value is one accessibility element (`<identifier>.value`: the title as label, the spoken value
/// as value); the buttons are `<identifier>.decrement` and `<identifier>.increment`. At the
/// accessibility text sizes the title moves above the value, so a large number is never clipped.
struct PlanStepperRow: View {
    /// What the value is, already localized: "Sets".
    let title: String
    /// The value as shown: "3", "1:30", "2.5 kg".
    let value: String
    /// The value as VoiceOver says it.
    let spokenValue: String
    let identifier: String
    let canDecrement: Bool
    let canIncrement: Bool
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    titleText
                    HStack(spacing: Theme.Spacing.s) {
                        valueText
                        Spacer(minLength: Theme.Spacing.xs)
                        buttons
                    }
                }
            } else {
                HStack(spacing: Theme.Spacing.s) {
                    titleText
                    Spacer(minLength: Theme.Spacing.xs)
                    valueText
                    buttons
                }
            }
        }
        .frame(minHeight: Theme.Size.minHitTarget)
    }

    private var titleText: some View {
        Text(verbatim: title)
            .accessibilityHidden(true)
    }

    private var valueText: some View {
        Text(verbatim: value)
            .font(.numberL)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text(verbatim: spokenValue))
            .accessibilityIdentifier("\(identifier).value")
    }

    private var buttons: some View {
        HStack(spacing: Theme.Spacing.xs) {
            PlanRoundButton(systemImage: "minus", isEnabled: canDecrement, action: onDecrement)
                .accessibilityLabel(Text("Decrease \(title)", comment: "VoiceOver: minus button of a stepper; the placeholder is what it changes, e.g. Sets"))
                .accessibilityIdentifier("\(identifier).decrement")
            PlanRoundButton(systemImage: "plus", isEnabled: canIncrement, action: onIncrement)
                .accessibilityLabel(Text("Increase \(title)", comment: "VoiceOver: plus button of a stepper; the placeholder is what it changes, e.g. Sets"))
                .accessibilityIdentifier("\(identifier).increment")
        }
    }
}

/// The plate colour of a workout as a small swatch next to the colour's name. The name is always
/// there: a colour never stands alone.
struct PlateColorLabel: View {
    let hex: String

    @ScaledMetric(relativeTo: .body) private var swatchSize: CGFloat = 22

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(PlateColor(hex: hex).fill)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1)
                )
                .frame(width: swatchSize, height: swatchSize)
                .accessibilityHidden(true)
            Text(verbatim: PlanText.colorName(hex: hex))
        }
    }
}

/// A sheet to choose the plate colour of a workout: the ten colours of the palette, each with its
/// name, the chosen one with a checkmark. A colour that other workouts of the plan use says so.
///
/// Rows are `plateColor.<slug>` (`plateColor.red`, `plateColor.blue` …); the sheet closes after a choice.
struct PlateColorPickerSheet: View {
    /// The colour in use, as stored.
    let selection: String
    /// The names of the workouts of the plan that use a colour, by normalized hex (`PlateColor.hex`).
    let usedBy: [String: [String]]
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(options, id: \.self) { hex in
                    row(hex)
                }
            }
            .accessibilityIdentifier("plateColor.list")
            .navigationTitle(Text("Plate colour", comment: "Plan editor: title of the colour picker and of the colour row of a workout"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("plateColor.cancel")
                }
            }
        }
    }

    /// The palette, and before it the colour in use when it is not one of the palette.
    private var options: [String] {
        let palette = PlateColor.palette.map(\.hex)
        let current = PlateColor(hex: selection).hex
        return palette.contains(current) ? palette : [current] + palette
    }

    private func row(_ hex: String) -> some View {
        let isSelected = PlateColor(hex: selection).hex == hex
        let users = usedBy[hex] ?? []
        return Button {
            onPick(hex)
            dismiss()
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    PlateColorLabel(hex: hex)
                        .foregroundStyle(.primary)
                    if !users.isEmpty {
                        Text(verbatim: users.joined(separator: ", "))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: Theme.Spacing.xs)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .contentShape(.rect)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("plateColor.\(PlanText.colorSlug(hex: hex))")
    }
}

extension View {
    /// Shows why a change of the plan could not be saved. An error is always shown, never swallowed.
    /// - Parameter details: The technical reason; `nil` while there is nothing to show.
    func planSaveErrorAlert(_ details: Binding<String?>) -> some View {
        alert(
            Text("The change was not saved", comment: "Plan editor: title of the alert shown when a change could not be saved"),
            isPresented: Binding(
                get: { details.wrappedValue != nil },
                set: { isShown in
                    if !isShown {
                        details.wrappedValue = nil
                    }
                }
            )
        ) {
            Button(role: .cancel) {} label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: {
            Text(verbatim: details.wrappedValue ?? "")
        }
    }
}

/// The note under the lists of the plan editor: what an edit does not change.
struct PlanChangeNote: View {
    var body: some View {
        Text(
            "Changes apply from the next workout. Past workouts and a workout in progress stay as they are.",
            comment: "Plan editor: footer under the workouts and exercises of a plan"
        )
    }
}
