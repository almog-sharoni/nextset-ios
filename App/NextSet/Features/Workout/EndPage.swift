import LiftData
import SwiftUI

/// "End workout" while sets are open: what is saved, and the two ways on.
struct EndPage: View {
    let model: WorkoutModel
    /// Closes the sheet: back to the workout.
    let close: () -> Void
    /// Closes the sheet, then ends the workout without saving it.
    let discard: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.s) {
                Text("End here?", comment: "Question before the workout ends with open sets")
                    .typeStyle(.largeSheetTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: message)
                    .typeStyle(.largeSentence)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .accessibilityIdentifier("end.message")
                VStack(spacing: 10) {
                    MainButton("Keep going", action: close)
                        .accessibilityIdentifier("end.keepGoing")
                    if model.hasSomethingToSave {
                        QuietButton(saveTitle) {
                            model.services.undo.dismissChangesOfTheWorkout()
                            model.finish()
                        }
                        .accessibilityIdentifier("end.save")
                    } else {
                        QuietButton("End without saving", action: discard)
                        .accessibilityIdentifier("end.withoutSaving")
                    }
                }
                .padding(.top, Theme.Spacing.m)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.top, 40)
            .padding(.bottom, Theme.Spacing.xs)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .screenBackground()
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var message: String {
        let count = model.countedSets, open = count.all - count.done
        guard model.hasSomethingToSave else {
            return String(localized: "No set is ticked yet. There is nothing to save.", bundle: .appLanguage, comment: "End of a workout without a set")
        }
        guard count.done > 0 || !model.hasDoneWarmup else {
            return String(localized: "Only the warm-up is ticked, and only that is saved.", bundle: .appLanguage, comment: "End of a workout with a warm-up and no other set")
        }
        guard count.done > 0 else {
            return String(localized: "No set is ticked. Only the walk or run is saved.", bundle: .appLanguage, comment: "End of a workout with a walk or a run and no set")
        }
        let first = open == 1
            ? String(localized: "1 set is not ticked.", bundle: .appLanguage, comment: "End of a workout with open sets")
            : String(localized: "\(open) sets are not ticked.", bundle: .appLanguage, comment: "End of a workout with open sets")
        let second = count.done == 1
            ? String(localized: "Only the one you ticked is saved.", bundle: .appLanguage, comment: "End of a workout with open sets")
            : String(localized: "Only the \(count.done) you ticked are saved.", bundle: .appLanguage, comment: "End of a workout with open sets")
        return "\(first)\n\(second)"
    }

    private var saveTitle: LocalizedStringResource {
        switch model.countedSets.done {
        case 0: LocalizedStringResource("End and save", comment: "Button: ends the workout")
        case 1: LocalizedStringResource("End and save 1 set", comment: "Button: ends the workout and saves what is ticked")
        case let count: LocalizedStringResource("End and save \(count) sets", comment: "Button: ends the workout and saves what is ticked")
        }
    }
}
