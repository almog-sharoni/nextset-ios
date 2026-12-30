import LiftCore
import LiftData
import SwiftUI

/// One set of the workout (docs/DESIGN.md 4.2): the type badge, weight × reps, the RIR and the done
/// button.
///
/// - **One tap on the done button logs the set** when weight and reps are filled in; with a blank value
///   it opens the set editor. A tap on a done set takes it back.
/// - A tap on the values or the RIR opens the set editor. A tap on the badge changes the set type.
/// - Swipe, long press or the VoiceOver action deletes the set; the Undo toast brings it back.
///
/// A done set shows a filled check mark and its values are dimmed: two signs, neither of them a colour
/// alone. For VoiceOver the row is one element ("Set 2, 45 kilograms, 12 reps, RIR 2", value "not
/// done") whose activation is the done button, with the actions Edit and Delete.
///
/// The row is built from values and compares them, so only a row whose set changed is drawn again.
struct WorkoutSetRow: View, Equatable {
    let model: WorkoutScreenModel
    let set: SetRecord
    /// For a working set, its number among the working sets of the exercise.
    let number: Int?
    /// The accessibility identifier of the row: `workout.set.<exercise>.<set>`, counted from 0.
    let identifier: String
    let unit: WeightUnit

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated static func == (lhs: WorkoutSetRow, rhs: WorkoutSetRow) -> Bool {
        lhs.set == rhs.set
            && lhs.number == rhs.number
            && lhs.identifier == rhs.identifier
            && lhs.unit == rhs.unit
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // One line: badge · 45 kg × 12 · RIR · done.
            HStack(spacing: Theme.Spacing.xs) {
                badge
                editButton {
                    // No spacing besides the spacer: with both, the row needed 16 pt more than it
                    // shows and "42.5 kg × 10 · RIR 1–2" fell to two lines on a 402 pt wide screen.
                    HStack(spacing: 0) {
                        values(scales: false)
                        Spacer(minLength: Theme.Spacing.xs)
                        rirLabel
                    }
                }
                doneButton
            }
            // Two lines: the RIR moves under the values.
            HStack(spacing: Theme.Spacing.xs) {
                badge
                editButton {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        values(scales: false)
                        rirLabel
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                doneButton
            }
            // The largest text sizes: badge, weight, reps and RIR under each other. Numbers may shrink
            // a little but are never cut off.
            HStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    badge
                    editButton {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                            values(scales: true)
                            rirLabel
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                doneButton
            }
        }
        .frame(minHeight: Theme.Size.setRowMinHeight)
        .animation(Theme.Motion.emphasis(reduceMotion: reduceMotion), value: set.isDone)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                model.removeSet(set.id)
            } label: {
                Label {
                    Text("Delete", comment: "Button: delete an item")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .accessibilityIdentifier("workout.set.delete")
        }
        .contextMenu {
            Button {
                model.sheet = .setEditor(setID: set.id)
            } label: {
                Label {
                    Text("Edit set", comment: "Workout: open the editor of a set")
                } icon: {
                    Image(systemName: "pencil")
                }
            }
            Button(role: .destructive) {
                model.removeSet(set.id)
            } label: {
                Label {
                    Text("Delete set", comment: "Workout: delete one set of an exercise")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .accessibilityIdentifier("workout.set.contextDelete")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: SetPresenter.spoken(
            of: set,
            number: number,
            includesDoneState: false,
            unit: unit
        )))
        .accessibilityValue(doneStateText)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(doneHint)
        .accessibilityAction {
            model.toggleDone(setID: set.id)
        }
        .accessibilityAction(named: Text("Edit set", comment: "Workout: open the editor of a set")) {
            model.sheet = .setEditor(setID: set.id)
        }
        .accessibilityAction(named: Text("Delete set", comment: "Workout: delete one set of an exercise")) {
            model.removeSet(set.id)
        }
        .accessibilityIdentifier(identifier)
    }

    // MARK: Parts

    /// The badge is a menu: a tap chooses the type of the set.
    private var badge: some View {
        Menu {
            Picker(selection: typeBinding) {
                ForEach(SetType.allCases, id: \.self) { type in
                    Text(SetTypeBadge.name(of: type)).tag(type)
                }
            } label: {
                Text("Set type", comment: "Workout: caption of the choice between warm-up, working, drop and failure set")
            }
        } label: {
            SetTypeBadge(type: set.type, number: number)
                .minimumHitTarget()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var typeBinding: Binding<SetType> {
        Binding(
            get: { set.type },
            set: { model.setType($0, forSet: set.id) }
        )
    }

    /// Everything between the badge and the done button opens the set editor.
    private func editButton<Content: View>(@ViewBuilder label: () -> Content) -> some View {
        Button {
            model.sheet = .setEditor(setID: set.id)
        } label: {
            label()
                .frame(minHeight: Theme.Size.minHitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "45 kg × 12", left to right in every language. A blank value is "–", never 0.
    private func values(scales: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            WeightText(kilograms: set.weightKg, style: .large, unit: unit)
            Text(verbatim: Formatting.timesSign)
                .font(.body)
                .foregroundStyle(.secondary)
            Text(verbatim: RepsText.value(set.reps))
                .font(.numberL)
        }
        .lineLimit(1)
        .minimumScaleFactor(scales ? 0.5 : 1)
        .numbersLeftToRight()
        .opacity(set.isDone ? 0.55 : 1)
    }

    /// "RIR 2", "RIR 2–3" or "RIR –".
    private var rirLabel: some View {
        Text(verbatim: set.rir == nil ? LTR.isolate("RIR \(Formatting.blank)") : RIRText.label(set.rir))
            .font(.subheadline.monospacedDigit())
            .lineLimit(1)
            .foregroundStyle(set.rir == nil ? .secondary : .primary)
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xxs + 2)
            .background(Theme.fill, in: Capsule())
            .opacity(set.isDone ? 0.7 : 1)
    }

    /// The done button: an empty circle, or a filled check mark once the set is done. 52 pt.
    private var doneButton: some View {
        Button {
            model.toggleDone(setID: set.id)
        } label: {
            Image(systemName: set.isDone ? Theme.Symbol.done : Theme.Symbol.open)
                .font(.system(size: 34, weight: set.isDone ? .semibold : .regular))
                .foregroundStyle(set.isDone ? Theme.positive : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: Theme.Size.primaryControl, height: Theme.Size.primaryControl)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: VoiceOver

    private var doneStateText: Text {
        self.set.isDone
            ? Text("done", comment: "VoiceOver: state of a set that is marked done")
            : Text("not done", comment: "VoiceOver: state of a set that is not marked done")
    }

    private var doneHint: Text {
        if set.isDone {
            return Text("Marks the set as not done", comment: "VoiceOver hint of a set row that is done")
        }
        if WorkoutLogic.canLogWithOneTap(set) {
            return Text("Marks the set as done", comment: "VoiceOver hint of a set row whose weight and reps are filled in")
        }
        return Text("Opens the set editor", comment: "VoiceOver hint of a set row with a blank weight or blank reps")
    }
}
