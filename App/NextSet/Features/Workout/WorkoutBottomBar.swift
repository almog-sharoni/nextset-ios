import LiftCore
import LiftData
import SwiftUI

/// What is pinned to the bottom of the workout screen (docs/DESIGN.md 4.2), from top to bottom:
///
/// 1. **"Reps in reserve?"** after a set was marked done without RIR: one optional tap.
/// 2. While a rest runs: the **rest timer**. When no timer runs, and again once the rest is over: the
///    **next set** that is not done, with a done button. When every set is done: **Finish workout**.
///
/// A finished workout that is edited has no timer and no next set; only the RIR question appears.
/// While the Undo toast is on screen the bar leaves room for it, so the toast never covers a control.
struct WorkoutBottomBar: View {
    let model: WorkoutScreenModel
    let workout: WorkoutRecord
    let unit: WeightUnit

    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The room the Undo toast of the shell needs at the bottom of the screen.
    @ScaledMetric(relativeTo: .subheadline) private var toastRoom: CGFloat = 64

    /// A fixed start for the ticks, so the schedule is the same value every time the body is built.
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    var body: some View {
        let next = model.isEditing ? nil : WorkoutLogic.nextUndoneSet(in: workout)
        VStack(spacing: 0) {
            if let prompt = model.rirPrompt {
                WorkoutRIRPrompt(model: model, location: prompt, name: model.name(of: prompt.entry), unit: unit)
                    .id(prompt.set.id)
                    .transition(Theme.Motion.slide(from: .bottom, reduceMotion: reduceMotion))
            }
            if !model.isEditing {
                if let state = services.restTimer.state, !state.wasSkipped {
                    if let next {
                        // The rest is defined by its end date: look at the clock once a second and
                        // offer the next set as soon as the rest is over.
                        TimelineView(.periodic(from: Self.tickAnchor, by: 1)) { _ in
                            if state.isFinished(at: services.now()) {
                                nextSetBar(next)
                            }
                        }
                    }
                    RestTimerBar()
                } else if let next {
                    nextSetBar(next)
                } else if workout.doneSetCount > 0 {
                    finishBar
                }
            }
            if services.undo.pending != nil {
                // Room for the undo toast, on the bar's own background: left clear, the list showed
                // through around the toast (seen in the screenshots of CI).
                Color.clear
                    .frame(height: toastRoom)
                    .frame(maxWidth: .infinity)
                    .workoutBarBackground()
                    .accessibilityHidden(true)
            }
        }
        .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: model.rirPrompt?.set.id)
        .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: services.undo.pending?.id)
    }

    private func nextSetBar(_ next: WorkoutLogic.SetLocation) -> some View {
        WorkoutNextSetBar(
            model: model,
            setID: next.set.id,
            entryID: next.entry.id,
            name: model.name(of: next.entry),
            setName: next.set.type.spokenName(number: next.number),
            summary: SetPresenter.summary(of: next.set, unit: unit),
            spokenSet: SetPresenter.spoken(of: next.set, number: next.number, includesDoneState: false, unit: unit),
            logsWithOneTap: WorkoutLogic.canLogWithOneTap(next.set)
        )
    }

    private var finishBar: some View {
        PrimaryButton("Finish workout", systemImage: "flag.checkered") {
            model.sheet = .finish
        }
        .accessibilityIdentifier("workout.finishBar")
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity)
        .workoutBarBackground()
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Next set

/// "Next · Lat Pulldown · Set 2 · 45 kg × 12" with a done button: the set can be logged without
/// scrolling to its row. A tap on the text scrolls to the exercise.
private struct WorkoutNextSetBar: View {
    let model: WorkoutScreenModel
    let setID: UUID
    let entryID: UUID
    let name: String
    let setName: String
    let summary: String
    let spokenSet: String
    let logsWithOneTap: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Button {
                model.scrollTarget = entryID
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Next", comment: "Workout bottom bar: caption above the next set that is not done")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    // An exercise name is data: shown as typed, in any language.
                    Text(verbatim: name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    // The numbers are never cut off: when the line does not fit (largest text sizes,
                    // heavy weights), the set name goes and the numbers stay.
                    ViewThatFits(in: .horizontal) {
                        Text(verbatim: "\(setName) \u{00B7} \(summary)")
                            .lineLimit(1)
                        Text(verbatim: summary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Next", comment: "Workout bottom bar: caption above the next set that is not done"))
            .accessibilityValue(Text(verbatim: "\(name), \(spokenSet)"))
            .accessibilityHint(Text("Shows the exercise", comment: "VoiceOver hint of the next-set text in the workout bottom bar"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("workout.nextSet")

            Button {
                model.toggleDoneFromBar(setID: setID)
            } label: {
                Image(systemName: "checkmark")
                    .font(.title3.weight(.bold))
                    .roundButtonSymbol()
                    .foregroundStyle(Theme.onInk)
                    .frame(width: Theme.Size.primaryControl, height: Theme.Size.primaryControl)
                    .background(Theme.ink, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Mark the next set done", comment: "VoiceOver label of the done button in the workout bottom bar"))
            .accessibilityHint(
                logsWithOneTap
                    ? Text(verbatim: "")
                    : Text("Opens the set editor", comment: "VoiceOver hint of a set row with a blank weight or blank reps")
            )
            .accessibilityIdentifier("workout.nextSet.done")
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.setRowMinHeight)
        .workoutBarBackground()
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - RIR question

/// The quick question after a set was marked done without RIR: 0 · 1 · 2 · 3 · 4+ and a ½ switch for
/// the half steps (0–1, 1–2, 2–3, 3–4). One optional tap; the row can be closed without an answer and
/// goes away when the next set is marked done.
private struct WorkoutRIRPrompt: View {
    let model: WorkoutScreenModel
    let location: WorkoutLogic.SetLocation
    let name: String
    let unit: WeightUnit

    /// The chips show the half steps.
    @State private var showsHalfSteps = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(alignment: .center, spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Reps in reserve?", comment: "Workout: question above the bottom bar after a set was marked done without RIR")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    // The numbers are never cut off: when the line does not fit (largest text sizes,
                    // long names), the name goes and the numbers stay.
                    ViewThatFits(in: .horizontal) {
                        Text(verbatim: "\(name) \u{00B7} \(SetPresenter.summary(of: location.set, unit: unit))")
                            .lineLimit(1)
                        Text(verbatim: SetPresenter.summary(of: location.set, unit: unit))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: Theme.Spacing.xs)
                Button {
                    model.dismissRIRPrompt()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .minimumHitTarget()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now", comment: "Workout: close the question about reps in reserve without an answer"))
                .accessibilityIdentifier("workout.rirPrompt.dismiss")
            }
            WorkoutFlowLayout(spacing: Theme.Spacing.xs) {
                ForEach(showsHalfSteps ? WorkoutLogic.halfRIRValues : WorkoutLogic.wholeRIRValues, id: \.self) { value in
                    Chip(verbatim: RIR.display(value), isSelected: false) {
                        model.answerRIRPrompt(value)
                    }
                    .accessibilityLabel(Text(verbatim: RIRText.spoken(value)))
                    .accessibilityIdentifier("workout.rirPrompt.\(WorkoutLogic.rirToken(value))")
                }
                Chip(verbatim: "\u{00BD}", isSelected: showsHalfSteps) {
                    showsHalfSteps.toggle()
                }
                .accessibilityLabel(Text("Half steps", comment: "Workout: switch of the RIR question that shows the values between whole numbers"))
                .accessibilityIdentifier("workout.rirPrompt.half")
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .workoutBarBackground()
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout.rirPrompt")
    }
}

// MARK: - Bar background

extension View {
    /// The translucent background of a bar pinned to the bottom of the workout screen or of one of its
    /// sheets.
    ///
    /// Drawn as a view behind the bar and not with `background(.bar)`: with a material as background
    /// style the label colour is drawn vibrant, so the buttons filled with ``Theme/ink`` turned grey in
    /// the bar and looked disabled (seen in the screenshots of CI).
    func workoutBarBackground() -> some View {
        background {
            Rectangle()
                .fill(.bar)
                .ignoresSafeArea()
        }
    }
}
