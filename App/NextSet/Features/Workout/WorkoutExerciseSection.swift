import LiftCore
import LiftData
import SwiftUI

/// One exercise of the workout as a section of the list: header, suggestion, machine setting and note,
/// the set rows and **Add set**.
///
/// The section is built from values only and compares them (`Equatable`), and every row inside does the
/// same, so a change to one set redraws that row and nothing else, also in a workout of ten exercises
/// with five sets each. The model is used for actions only and is never read while drawing.
struct WorkoutExerciseSection: View, Equatable {
    let model: WorkoutScreenModel
    /// The exercise entry of the workout.
    let entry: WorkoutExerciseRecord
    /// The position of the entry in the workout, counted from 0.
    let index: Int
    /// The number of exercise entries in the workout.
    let count: Int
    /// The exercise of the library; `nil` when the library no longer has it.
    let exercise: ExerciseRecord?
    let unit: WeightUnit
    /// `true` while a finished workout is edited: no suggestion is shown.
    let isEditing: Bool
    /// "Not feeling well" is on for this workout.
    let notFeelingWell: Bool

    nonisolated static func == (lhs: WorkoutExerciseSection, rhs: WorkoutExerciseSection) -> Bool {
        lhs.entry == rhs.entry
            && lhs.index == rhs.index
            && lhs.count == rhs.count
            && lhs.exercise == rhs.exercise
            && lhs.unit == rhs.unit
            && lhs.isEditing == rhs.isEditing
            && lhs.notFeelingWell == rhs.notFeelingWell
    }

    var body: some View {
        let sets = entry.orderedSets
        let numbers = WorkoutLogic.workingNumbers(of: entry)
        Section {
            WorkoutExerciseHeader(
                model: model,
                entryID: entry.id,
                exerciseID: entry.exerciseID,
                index: index,
                count: count,
                name: exercise?.name,
                caption: caption,
                done: sets.count(where: \.isDone),
                total: sets.count
            )
            .equatable()
            .id(entry.id)
            .listRowSeparator(.hidden, edges: .top)
            .fullWidthSeparator()

            if !isEditing, let suggestion = entry.suggestion {
                WorkoutSuggestionRow(
                    model: model,
                    entryID: entry.id,
                    index: index,
                    suggestion: suggestion,
                    canApply: suggestion.weightKg.map { WorkoutLogic.hasOpenWorkingSet(in: entry, notAt: $0) } ?? false,
                    canTakeAlternative: suggestion.alternativeWeightKg.map {
                        WorkoutLogic.hasOpenWorkingSet(in: entry, notAt: $0)
                    } ?? false,
                    unit: unit
                )
                .equatable()
                .fullWidthSeparator()
            }

            if !isEditing, notFeelingWell, exercise?.isFloorExercise == true {
                floorNotice
                    .fullWidthSeparator()
            }

            if let machine = entry.machine, !machine.isEmpty {
                WorkoutNoteRow(systemImage: "gearshape", text: machine, label: "Machine or seat setting") {
                    model.sheet = .machine(entryID: entry.id)
                }
                .accessibilityIdentifier("workout.exercise.\(index).machine")
                .fullWidthSeparator()
            }

            if !entry.notes.isEmpty {
                WorkoutNoteRow(systemImage: "note.text", text: entry.notes, label: "Exercise notes") {
                    model.sheet = .exerciseNotes(entryID: entry.id)
                }
                .accessibilityIdentifier("workout.exercise.\(index).notes")
                .fullWidthSeparator()
            }

            ForEach(Array(sets.enumerated()), id: \.element.id) { setIndex, set in
                WorkoutSetRow(
                    model: model,
                    set: set,
                    number: numbers[set.id],
                    identifier: "workout.set.\(index).\(setIndex)",
                    unit: unit
                )
                .equatable()
                .fullWidthSeparator()
            }

            Button {
                model.addSet(toEntry: entry.id)
            } label: {
                Label {
                    Text("Add set", comment: "Workout: button under the sets of an exercise that adds one more set")
                } icon: {
                    Image(systemName: "plus")
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .accessibilityIdentifier("workout.exercise.\(index).addSet")
            .fullWidthSeparator()
        }
    }

    /// "per hand · 8–12 reps": how the weight counts and the rep target.
    private var caption: String {
        var parts: [String] = []
        if let loadType = exercise?.loadType.shortCaption() {
            parts.append(loadType)
        }
        if entry.repMin > 0 || entry.repMax > 0 {
            parts.append(RepsText.target(
                low: entry.repMin > 0 ? entry.repMin : nil,
                high: entry.repMax > 0 ? entry.repMax : nil
            ))
        }
        return parts.joined(separator: " \u{00B7} ")
    }

    private var floorNotice: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.xs) {
                floorText
                swapButton
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                floorText
                swapButton
            }
        }
    }

    private var floorText: some View {
        ReasonLine(.warning, text: "Floor exercise: you can swap it while you are not feeling well.")
    }

    private var swapButton: some View {
        Chip("Swap", systemImage: "arrow.left.arrow.right", isSelected: false) {
            model.sheet = .swap(entryID: entry.id)
        }
        .accessibilityIdentifier("workout.exercise.\(index).floorSwap")
    }
}

private extension View {
    /// Starts the separator under a row at the edge of the row. By default it starts at the first text,
    /// which is at another place in every kind of row of an exercise.
    func fullWidthSeparator() -> some View {
        alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}

// MARK: - Header

/// The first row of an exercise: its name, how the weight counts, the rep target, how many sets are
/// done, and the menu of everything that can be done with the exercise.
struct WorkoutExerciseHeader: View, Equatable {
    let model: WorkoutScreenModel
    let entryID: UUID
    let exerciseID: UUID
    let index: Int
    let count: Int
    /// The name of the exercise; `nil` when the library no longer has it.
    let name: String?
    let caption: String
    let done: Int
    let total: Int

    nonisolated static func == (lhs: WorkoutExerciseHeader, rhs: WorkoutExerciseHeader) -> Bool {
        lhs.entryID == rhs.entryID
            && lhs.exerciseID == rhs.exerciseID
            && lhs.index == rhs.index
            && lhs.count == rhs.count
            && lhs.name == rhs.name
            && lhs.caption == rhs.caption
            && lhs.done == rhs.done
            && lhs.total == rhs.total
    }

    private var shownName: String {
        name ?? String(localized: "Exercise not found", comment: "Shown instead of the name of an exercise that is not in the library")
    }

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: shownName)
                    .font(.headline)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("workout.exercise.\(index).name")
                if !caption.isEmpty {
                    Text(verbatim: caption)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Theme.Spacing.xs)
            progress
            menu
        }
        .frame(minHeight: Theme.Size.minHitTarget)
    }

    /// "2/3", with a check mark once every set is done: the state is never shown by colour alone.
    private var progress: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            if total > 0, done == total {
                Image(systemName: Theme.Symbol.done)
                    .foregroundStyle(Theme.positive)
            }
            Text(verbatim: LTR.isolate("\(done)/\(total)"))
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(
            "\(done) of \(total) sets done",
            comment: "VoiceOver: progress of an exercise in the workout, for example 2 of 3 sets done"
        ))
        .accessibilityIdentifier("workout.exercise.\(index).progress")
    }

    private var menu: some View {
        Menu {
            Button {
                model.sheet = .swap(entryID: entryID)
            } label: {
                Label {
                    Text("Swap", comment: "Workout: replace an exercise with another one for this workout")
                } icon: {
                    Image(systemName: "arrow.left.arrow.right")
                }
            }
            .accessibilityIdentifier("workout.exercise.menu.swap")

            Button {
                model.sheet = .exerciseNotes(entryID: entryID)
            } label: {
                Label {
                    Text("Notes", comment: "Workout: write a note about one exercise of the workout")
                } icon: {
                    Image(systemName: "note.text")
                }
            }
            .accessibilityIdentifier("workout.exercise.menu.notes")

            Button {
                model.sheet = .machine(entryID: entryID)
            } label: {
                Label {
                    Text("Machine or seat", comment: "Workout: note the machine or seat setting of an exercise")
                } icon: {
                    Image(systemName: "gearshape")
                }
            }
            .accessibilityIdentifier("workout.exercise.menu.machine")

            Button {
                model.historyExerciseID = exerciseID
            } label: {
                Label {
                    Text("History", comment: "Tab and screen title: past workouts")
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
            }
            .accessibilityIdentifier("workout.exercise.menu.history")

            Divider()

            Button {
                model.move(entryID: entryID, up: true)
            } label: {
                Label {
                    Text("Move up", comment: "Workout: move an exercise one place earlier")
                } icon: {
                    Image(systemName: "arrow.up")
                }
            }
            .disabled(index == 0)
            .accessibilityIdentifier("workout.exercise.menu.moveUp")

            Button {
                model.move(entryID: entryID, up: false)
            } label: {
                Label {
                    Text("Move down", comment: "Workout: move an exercise one place later")
                } icon: {
                    Image(systemName: "arrow.down")
                }
            }
            .disabled(index >= count - 1)
            .accessibilityIdentifier("workout.exercise.menu.moveDown")

            Divider()

            Button(role: .destructive) {
                model.removeExercise(entryID)
            } label: {
                Label {
                    Text("Remove from workout", comment: "Workout: take an exercise out of this workout; the plan is not changed")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .accessibilityIdentifier("workout.exercise.menu.remove")
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .minimumHitTarget()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(
            "Options for \(shownName)",
            comment: "VoiceOver label of the menu button of an exercise in the workout; the placeholder is the exercise name"
        ))
        .accessibilityIdentifier("workout.exercise.\(index).menu")
    }
}

// MARK: - Suggestion

/// The suggestion of an exercise: what to lift and why, **Apply** when the sets do not already hold the
/// suggested weight, the previous weight as a second choice (rule 6) and the notice for an increase
/// beyond the recommended number (rule 7).
struct WorkoutSuggestionRow: View, Equatable {
    let model: WorkoutScreenModel
    let entryID: UUID
    let index: Int
    let suggestion: Suggestion
    /// A working set that is not done holds another weight than the suggested one.
    let canApply: Bool
    /// A working set that is not done holds another weight than the alternative.
    let canTakeAlternative: Bool
    let unit: WeightUnit

    nonisolated static func == (lhs: WorkoutSuggestionRow, rhs: WorkoutSuggestionRow) -> Bool {
        lhs.entryID == rhs.entryID
            && lhs.index == rhs.index
            && lhs.suggestion == rhs.suggestion
            && lhs.canApply == rhs.canApply
            && lhs.canTakeAlternative == rhs.canTakeAlternative
            && lhs.unit == rhs.unit
    }

    var body: some View {
        let direction = SuggestionDirection(suggestion)
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            ReasonLine(direction.reasonKind, verbatim: line)
                .accessibilityLabel(Text(verbatim: SuggestionPresenter.spoken(for: suggestion, unit: unit)))
                .accessibilityIdentifier("workout.exercise.\(index).suggestion")
            if let notice = SuggestionPresenter.increaseNotice(for: suggestion) {
                ReasonLine(.warning, verbatim: notice)
            }
            if let note = SuggestionPresenter.comparisonNote(for: suggestion) {
                ReasonLine(.info, verbatim: note)
            }
            if canApply || (canTakeAlternative && alternativeLabel != nil) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Spacing.xs) { buttons }
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) { buttons }
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }

    /// "42.5 kg × 10 · All sets hit 12 with RIR 2+".
    private var line: String {
        let headline = SuggestionPresenter.headline(for: suggestion, unit: unit)
        guard let reason = SuggestionPresenter.reason(for: suggestion) else { return headline }
        return "\(headline) \u{00B7} \(reason)"
    }

    private var alternativeLabel: String? {
        SuggestionPresenter.alternativeLabel(for: suggestion, unit: unit)
    }

    @ViewBuilder private var buttons: some View {
        if canApply {
            Button {
                model.applySuggestion(toEntry: entryID)
            } label: {
                Label {
                    Text("Apply", comment: "Workout: button that writes the suggested weight into the sets of the exercise")
                } icon: {
                    Image(systemName: "checkmark")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Theme.Spacing.m)
                .frame(minHeight: Theme.Size.minHitTarget)
                .foregroundStyle(Theme.onInk)
                .background(Theme.ink, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("workout.exercise.\(index).apply")
        }
        if canTakeAlternative, let alternativeLabel {
            // Drawn like a `Chip`, but not one: a chip keeps its text on one line, and "Or go back to
            // 35 kg" was cut off at the largest text sizes (seen in the screenshots of CI). This wraps.
            Button {
                model.acceptAlternative(forEntry: entryID)
            } label: {
                Text(verbatim: alternativeLabel)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, Theme.Spacing.xxs)
                    .frame(minHeight: Theme.Size.minHitTarget)
                    .foregroundStyle(Theme.ink)
                    .background(
                        Theme.fill,
                        in: RoundedRectangle(cornerRadius: Theme.Size.minHitTarget / 2, style: .continuous)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("workout.exercise.\(index).alternative")
        }
    }
}
