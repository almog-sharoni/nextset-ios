import LiftCore
import LiftData
import SwiftUI

/// The finish sheet (docs/DESIGN.md 4.2): duration, sets done, volume and new records, an explicit
/// warning with the number of sets that are not marked done and will not be saved, and the buttons
/// **Finish workout** and **Keep logging**.
///
/// After finishing the sheet shows the same numbers as a success state and stays until the user closes
/// it; the workout screen then closes (`ActiveWorkoutCoordinator.close()`).
///
/// A workout with no done set and no cardio has nothing to save: the sheet says so and offers to
/// discard it instead.
///
/// Identifiers: `finish` (before), `finish.success` (after), `finish.duration`, `finish.sets`,
/// `finish.volume`, `finish.records`, `finish.warning`, `finish.confirm`, `finish.keepLogging`,
/// `finish.discard`, `finish.close`, `finish.record.<index>`.
struct WorkoutFinishSheet: View {
    let model: WorkoutScreenModel

    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    /// The numbers of the workout as it is now; read when the sheet appears.
    @State private var summary: FinishSummary?
    @State private var failure: (any Error)?
    @State private var confirmsDiscard = false

    var body: some View {
        NavigationStack {
            Group {
                if let finished = model.finished {
                    success(finished)
                } else if let failure {
                    ErrorState(failure) { load() }
                } else if let summary, let workout = model.workout {
                    review(summary, workout: workout)
                } else {
                    Color.clear
                }
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let workout = model.workout {
                        PlateBadge(workout.name, colorHex: workout.colorHex)
                            .lineLimit(1)
                    }
                }
            }
        }
        .onAppear(perform: load)
        .confirmationDialog(
            Text("Discard this workout?", comment: "Workout: title of the question before the open workout is deleted"),
            isPresented: $confirmsDiscard,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                if model.discard() {
                    dismiss()
                }
            } label: {
                Text("Discard workout", comment: "Button: delete the open workout with everything logged in it")
            }
            .accessibilityIdentifier("finish.discard.confirm")
            Button(role: .cancel) {} label: {
                Text("Keep logging", comment: "Button: go back to the open workout without finishing or discarding it")
            }
        } message: {
            Text(
                "Everything logged in this workout is deleted.",
                comment: "Workout: message of the question before the open workout is deleted"
            )
        }
    }

    // MARK: Before finishing

    private func review(_ summary: FinishSummary, workout: WorkoutRecord) -> some View {
        let canSave = WorkoutLogic.hasSomethingToSave(summary, workout: workout)
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                Text("Finish workout", comment: "Button and title: end the open workout and save it")
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                if canSave {
                    tiles(summary)
                    records(summary.newRecords)
                    if summary.notDoneSetCount > 0 {
                        warning(count: summary.notDoneSetCount)
                    }
                } else {
                    ReasonLine(.warning, text: "No set is marked done, so there is nothing to save.")
                        .accessibilityIdentifier("finish.nothingToSave")
                }
            }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // On the scroll view itself: put after the inset, it would replace the identifiers of the
        // buttons in the inset (seen in the UI hierarchy of CI).
        .accessibilityIdentifier("finish")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Spacing.xs) {
                if canSave {
                    PrimaryButton("Finish workout", systemImage: "flag.checkered") {
                        model.finish()
                    }
                    .accessibilityIdentifier("finish.confirm")
                } else {
                    SecondaryButton("Discard workout", systemImage: "trash", role: .destructive) {
                        confirmsDiscard = true
                    }
                    .accessibilityIdentifier("finish.discard")
                }
                SecondaryButton("Keep logging") {
                    dismiss()
                }
                .accessibilityIdentifier("finish.keepLogging")
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .workoutBarBackground()
        }
    }

    // MARK: After finishing

    private func success(_ finished: WorkoutScreenModel.Finished) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: Theme.Symbol.positive)
                        .font(.largeTitle)
                        .foregroundStyle(Theme.positive)
                        .accessibilityHidden(true)
                    Text("Workout saved", comment: "Finish workout: title of the success state after the workout was finished")
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("finish.success")
                }
                tiles(finished.summary)
                records(finished.summary.newRecords)
            }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton("Done", systemImage: "checkmark") {
                dismiss()
            }
            .accessibilityIdentifier("finish.close")
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .workoutBarBackground()
        }
    }

    // MARK: Parts

    private func tiles(_ summary: FinishSummary) -> some View {
        VStack(spacing: Theme.Spacing.s) {
            AdaptiveStack(spacing: Theme.Spacing.s) {
                StatTile(value: DurationText.clock(summary.duration), caption: "Duration", systemImage: "clock")
                    .accessibilityIdentifier("finish.duration")
                StatTile(value: String(summary.doneSets.total), caption: "Sets", systemImage: "checkmark.circle")
                    .accessibilityIdentifier("finish.sets")
            }
            AdaptiveStack(spacing: Theme.Spacing.s) {
                StatTile(value: volumeText(summary.volumeKg), caption: "Volume", systemImage: "scalemass")
                    .accessibilityIdentifier("finish.volume")
                StatTile(value: String(summary.newRecords.count), caption: "Records", systemImage: Theme.Symbol.record)
                    .accessibilityIdentifier("finish.records")
            }
        }
    }

    /// The volume in the display unit, in whole units: "8420 kg".
    private func volumeText(_ volumeKg: Double) -> String {
        let unit = settings.weightUnit
        let value = Units.convert(volumeKg, from: .kg, to: unit)
        return "\(Formatting.number(value, maxDecimals: 0)) \(unit.symbol)"
    }

    @ViewBuilder
    private func records(_ events: [PersonalRecordEvent]) -> some View {
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                ForEach(Array(events.enumerated()), id: \.offset) { index, event in
                    let exercise = model.library[event.exerciseID]
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                        Image(systemName: Theme.Symbol.record)
                            .foregroundStyle(Theme.positive)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            // An exercise name is data: shown as typed, in any language.
                            Text(verbatim: exercise?.name ?? String(localized: "Exercise not found", comment: "Shown instead of the name of an exercise that is not in the library"))
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: "\(RecordPresenter.newRecordLine(for: event, loadType: exercise?.loadType ?? .total)) \u{00B7} \(RecordPresenter.valueText(for: event, unit: settings.weightUnit))")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("finish.record.\(index)")
                }
            }
            .padding(Theme.Spacing.s)
            .background(
                Theme.cardBackground,
                in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            )
        }
    }

    private func warning(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Image(systemName: Theme.Symbol.warning)
                .foregroundStyle(Theme.warning)
                .accessibilityHidden(true)
            NotDoneWarning.text(count: count)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.cardBackground,
            in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finish.warning")
    }

    private func load() {
        guard model.finished == nil else { return }
        do {
            summary = try model.finishSummary()
            failure = nil
        } catch {
            failure = error
        }
    }
}
