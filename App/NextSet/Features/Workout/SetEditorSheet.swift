import LiftCore
import LiftData
import SwiftUI

/// The set editor (docs/DESIGN.md 4.2): weight and reps with − and + and direct typing, the RIR, the set
/// type and a big **Done**.
///
/// Every tap and every keystroke is saved at once through the model; nothing waits for a Save button.
/// **Done** marks the set done and closes; closing the sheet any other way keeps the values and leaves
/// the set as it was.
///
/// Weights are stored in kg. In lb mode the field shows and takes pounds, and − and + move by a pound
/// step (``WorkoutLogic/displayStep(stepKg:unit:)``).
struct SetEditorSheet: View {
    let model: WorkoutScreenModel
    let setID: UUID

    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// What the weight field shows, in the display unit. The stored value is the truth; the text is
    /// only what is being typed.
    @State private var weightText = ""
    @State private var repsText = ""
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case weight
        case reps
    }

    private var unit: WeightUnit { settings.weightUnit }

    var body: some View {
        let location = model.location(ofSet: setID)
        NavigationStack {
            Group {
                if let location {
                    editor(location)
                } else {
                    EmptyState(systemImage: "tray", title: "Nothing here yet")
                }
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    title(location)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Label {
                            Text("Close", comment: "Button: close a sheet; what was entered stays saved")
                        } icon: {
                            Image(systemName: "xmark")
                        }
                    }
                    .accessibilityIdentifier("setEditor.close")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        focus = nil
                    } label: {
                        Text("Hide keyboard", comment: "Set editor: button above the keyboard that puts it away")
                    }
                    .accessibilityIdentifier("setEditor.hideKeyboard")
                }
            }
        }
        // Three quarters and not `.medium`: at half height the second row of RIR values was cut and the
        // set type was hidden behind Done. Everything is visible and within reach of the thumb.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.fraction(0.75), .large])
        .presentationBackground(Theme.background)
        .presentationDragIndicator(.visible)
        .onAppear {
            syncWeight(force: true)
            syncReps(force: true)
        }
        .onChange(of: weightText) { _, text in weightTyped(text) }
        .onChange(of: repsText) { _, text in repsTyped(text) }
        // A value changed by − or +, by an undo or by another screen: the field follows, unless the
        // user is typing in it.
        .onChange(of: location?.set.weightKg) { _, _ in syncWeight(force: false) }
        .onChange(of: location?.set.reps) { _, _ in syncReps(force: false) }
        .onChange(of: focus) { _, _ in
            syncWeight(force: false)
            syncReps(force: false)
        }
        // The set was deleted somewhere else: nothing left to edit.
        .onChange(of: location == nil) { _, isGone in
            if isGone {
                dismiss()
            }
        }
    }

    // MARK: Layout

    private func title(_ location: WorkoutLogic.SetLocation?) -> some View {
        VStack(spacing: 0) {
            if let location {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: model.name(of: location.entry))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(verbatim: location.set.type.spokenName(number: location.number))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("setEditor.title")
    }

    private func editor(_ location: WorkoutLogic.SetLocation) -> some View {
        let set = location.set
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                weightBlock(location)
                repsBlock(location)
                rirBlock(set)
                typeBlock(set)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
        }
        .scrollDismissesKeyboard(.interactively)
        // On the scroll view itself: put after the inset, it would replace the identifier of the
        // Done button in the inset (seen in the UI hierarchy of CI).
        .accessibilityIdentifier("setEditor")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton("Done", systemImage: "checkmark") {
                focus = nil
                // Stays open when the set could not be saved: the alert says why.
                if set.isDone || model.markDone(setID: setID) {
                    dismiss()
                }
            }
            .accessibilityHint(
                set.isDone
                    ? Text(verbatim: "")
                    : Text("Marks the set as done", comment: "VoiceOver hint of a set row whose weight and reps are filled in")
            )
            .accessibilityIdentifier("setEditor.done")
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .workoutBarBackground()
        }
    }

    private func weightBlock(_ location: WorkoutLogic.SetLocation) -> some View {
        let step = WorkoutLogic.displayStep(stepKg: location.entry.stepKg, unit: unit)
        let stepText = LTR.isolate("\(Formatting.number(step)) \(unit.symbol)")
        var caption = unit.symbol
        if let loadType = model.exercise(of: location.entry)?.loadType.shortCaption() {
            caption += " \u{00B7} \(loadType)"
        }
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            blockTitle(Text("Weight", comment: "Caption of a weight value"), detail: caption)
            HStack(spacing: Theme.Spacing.s) {
                stepButton(
                    systemImage: "minus",
                    label: Text("Decrease weight by \(stepText)", comment: "Set editor: VoiceOver label of the minus button of the weight; the placeholder is the step, for example 2.5 kg"),
                    value: WeightDisplay.spoken(location.set.weightKg, unit: unit),
                    identifier: "setEditor.weight.minus"
                ) {
                    model.stepWeight(up: false, forSet: setID)
                    syncWeight(force: true)
                }
                TextField(text: $weightText, prompt: Text(verbatim: Formatting.blank)) {
                    Text("Weight", comment: "Caption of a weight value")
                }
                .keyboardType(.decimalPad)
                .focused($focus, equals: .weight)
                .modifier(NumberFieldStyle())
                .accessibilityIdentifier("setEditor.weight")
                stepButton(
                    systemImage: "plus",
                    label: Text("Increase weight by \(stepText)", comment: "Set editor: VoiceOver label of the plus button of the weight; the placeholder is the step, for example 2.5 kg"),
                    value: WeightDisplay.spoken(location.set.weightKg, unit: unit),
                    identifier: "setEditor.weight.plus"
                ) {
                    model.stepWeight(up: true, forSet: setID)
                    syncWeight(force: true)
                }
            }
            .numbersLeftToRight()
        }
    }

    private func repsBlock(_ location: WorkoutLogic.SetLocation) -> some View {
        let target = location.entry.repMin > 0 || location.entry.repMax > 0
            ? RepsText.target(
                low: location.entry.repMin > 0 ? location.entry.repMin : nil,
                high: location.entry.repMax > 0 ? location.entry.repMax : nil
            )
            : ""
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            blockTitle(Text("Reps", comment: "Caption of the number of repetitions of a set"), detail: target)
            HStack(spacing: Theme.Spacing.s) {
                stepButton(
                    systemImage: "minus",
                    label: Text("One rep less", comment: "Set editor: VoiceOver label of the minus button of the reps"),
                    value: RepsText.spoken(location.set.reps),
                    identifier: "setEditor.reps.minus"
                ) {
                    model.stepReps(up: false, forSet: setID)
                    syncReps(force: true)
                }
                TextField(text: $repsText, prompt: Text(verbatim: Formatting.blank)) {
                    Text("Reps", comment: "Caption of the number of repetitions of a set")
                }
                .keyboardType(.numberPad)
                .focused($focus, equals: .reps)
                .modifier(NumberFieldStyle())
                .accessibilityIdentifier("setEditor.reps")
                stepButton(
                    systemImage: "plus",
                    label: Text("One rep more", comment: "Set editor: VoiceOver label of the plus button of the reps"),
                    value: RepsText.spoken(location.set.reps),
                    identifier: "setEditor.reps.plus"
                ) {
                    model.stepReps(up: true, forSet: setID)
                    syncReps(force: true)
                }
            }
            .numbersLeftToRight()
        }
    }

    private func rirBlock(_ set: SetRecord) -> some View {
        let current = RIR.normalized(set.rir)
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            blockTitle(Text("Reps in reserve (RIR)", comment: "Set editor: caption of the RIR choice"), detail: "")
            WorkoutFlowLayout(spacing: Theme.Spacing.xs) {
                Chip(verbatim: Formatting.blank, isSelected: current == nil) {
                    model.setRIR(nil, forSet: setID)
                }
                .accessibilityLabel(Text("Not recorded", comment: "VoiceOver: a value that is unknown"))
                .accessibilityIdentifier("setEditor.rir.none")
                ForEach(RIR.allowedValues, id: \.self) { value in
                    Chip(verbatim: RIR.display(value), isSelected: current == value) {
                        model.setRIR(value, forSet: setID)
                    }
                    .accessibilityLabel(Text(verbatim: RIRText.spoken(value)))
                    .accessibilityIdentifier("setEditor.rir.\(WorkoutLogic.rirToken(value))")
                }
            }
        }
    }

    private func typeBlock(_ set: SetRecord) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            blockTitle(
                Text("Set type", comment: "Workout: caption of the choice between warm-up, working, drop and failure set"),
                detail: ""
            )
            WorkoutFlowLayout(spacing: Theme.Spacing.xs) {
                ForEach(SetType.allCases, id: \.self) { type in
                    Chip(SetTypeBadge.name(of: type), isSelected: set.type == type) {
                        model.setType(type, forSet: setID)
                    }
                    .accessibilityIdentifier("setEditor.type.\(type.rawValue)")
                }
            }
        }
    }

    private func blockTitle(_ title: Text, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            title
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if !detail.isEmpty {
                Text(verbatim: detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func stepButton(
        systemImage: String,
        label: Text,
        value: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .roundButtonSymbol()
                .foregroundStyle(Theme.ink)
                .frame(width: Theme.Size.primaryControl, height: Theme.Size.primaryControl)
                .background(Theme.fill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value))
        .accessibilityIdentifier(identifier)
    }

    // MARK: Typing

    /// The set as stored right now.
    private var stored: SetRecord? {
        model.location(ofSet: setID)?.set
    }

    /// Makes the weight field show the stored weight. While the user types in the field it is left
    /// alone (`force` is for − and +, which always show their result).
    private func syncWeight(force: Bool) {
        guard force || focus != .weight else { return }
        let stored = stored?.weightKg
        if force || !WorkoutLogic.fieldText(weightText, shows: stored, unit: unit) {
            let text = WorkoutLogic.weightFieldText(stored, unit: unit)
            if text != weightText {
                weightText = text
            }
        }
    }

    private func syncReps(force: Bool) {
        guard force || focus != .reps else { return }
        let text = WorkoutLogic.repsFieldText(stored?.reps)
        if text != repsText, force || Int(repsText) != stored?.reps {
            repsText = text
        }
    }

    /// Saves what was typed into the weight field. A weight is never written back from its own
    /// display text.
    private func weightTyped(_ text: String) {
        let clean = WorkoutLogic.sanitizedDecimal(text)
        guard clean == text else {
            weightText = clean
            return
        }
        guard let stored else { return }
        if !WorkoutLogic.fieldText(clean, shows: stored.weightKg, unit: unit) {
            model.setWeight(WorkoutLogic.weightKg(fromFieldText: clean, unit: unit), forSet: setID)
        }
    }

    private func repsTyped(_ text: String) {
        let clean = WorkoutLogic.sanitizedInteger(text)
        guard clean == text else {
            repsText = clean
            return
        }
        guard let stored else { return }
        let reps = Int(clean)
        if reps != stored.reps {
            model.setReps(reps, forSet: setID)
        }
    }
}

/// The look of the two number fields of the set editor: a big centred number on a quiet fill.
private struct NumberFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.numberXL)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.primaryControl)
            .padding(.horizontal, Theme.Spacing.xs)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// Lays chips out in rows and starts a new row when the width is used up, so that every chip is visible
/// at every text size. Follows the layout direction: in Hebrew the rows start on the right.
struct WorkoutFlowLayout: Layout {
    var spacing: CGFloat = Theme.Spacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = makeRows(for: subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width.map { min($0, max(width, 0)) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in makeRows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(width: size.width, height: size.height)
                )
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func makeRows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, needed > width {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty {
            rows.append(current)
        }
        return rows
    }
}
