import LiftCore
import LiftData
import SwiftUI

/// The exercises of a workout that was not started yet: for each one the last result and the suggested
/// weight and reps with a one-line reason (docs/DESIGN.md 4.1 "Due card"). The values are exactly what
/// **Start workout** would store (`WorkoutStore.previews`).
///
/// Above the rows, once per workout, the notice of progression rule 7 when more than the recommended
/// number of increases is suggested.
///
/// Identifiers: `<prefix>.exercise.<index>.<increase|hold|decrease|firstTime|none>` for each row and
/// `<prefix>.increaseNotice`; the prefix is `today` on the screen and `today.preview` in the sheet.
struct TodayExerciseList: View {
    /// What starting the plan day would give.
    let preview: PlanDayPreview
    /// The current time, for "Yesterday" and dates.
    let now: Date
    /// The start of the accessibility identifiers.
    let identifierPrefix: String

    @Environment(SharedSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let notice = TodayContent.increaseBeyondRecommendation(in: preview)
                .flatMap({ SuggestionPresenter.increaseNotice(for: $0) }) {
                ReasonLine(.warning, verbatim: notice)
                    .padding(.vertical, Theme.Spacing.s)
                    .accessibilityIdentifier("\(identifierPrefix).increaseNotice")
                Divider()
            }
            if !preview.missingExerciseItemIDs.isEmpty {
                ReasonLine(.warning, text: "Some exercises of this workout are no longer in the library")
                    .padding(.vertical, Theme.Spacing.s)
                Divider()
            }
            if preview.items.isEmpty {
                Text("No exercises in this workout yet", comment: "Today: a workout day of the plan without exercises")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, Theme.Spacing.s)
                    .accessibilityIdentifier("\(identifierPrefix).noExercises")
            }
            ForEach(Array(preview.items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                }
                TodayExerciseRow(item: item, unit: settings.weightUnit, now: now)
                    .accessibilityIdentifier("\(identifierPrefix).exercise.\(index).\(TodayText.directionName(of: item))")
            }
        }
    }
}

/// One exercise of a workout that was not started yet.
///
/// ```
/// Chest Press Machine
/// Last time: 37.5 kg × 11, 11, 11 · RIR 1 · 8 Mar
/// =  37.5 kg × 10–12
/// Too hard for an increase · RIR 1
/// ```
///
/// The direction of the suggestion is an icon next to the numbers and a word for VoiceOver; the
/// colour only supports it. The row is one accessibility element: the name, then last result and
/// suggestion in sentences.
struct TodayExerciseRow: View {
    /// The plan item with its last result and suggestion.
    let item: PlanItemPreview
    /// The unit weights are shown in.
    let unit: WeightUnit
    /// The current time.
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(verbatim: item.exercise.name)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if let last = TodayText.lastLine(for: item, unit: unit, now: now) {
                Text(verbatim: last)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let suggestion = item.suggestion {
                suggestionLines(suggestion)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Theme.Spacing.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: item.exercise.name))
        .accessibilityValue(Text(verbatim: TodayText.spoken(for: item, unit: unit, now: now)))
    }

    @ViewBuilder
    private func suggestionLines(_ suggestion: Suggestion) -> some View {
        let direction = SuggestionDirection(suggestion)
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Image(systemName: direction.symbolName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(direction == .increase ? Theme.positive : Color.secondary)
            Text(verbatim: SuggestionPresenter.headline(for: suggestion, unit: unit))
                .font(.numberBody)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let reason = SuggestionPresenter.reason(for: suggestion) {
            Text(verbatim: reason)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let alternative = SuggestionPresenter.alternativeLabel(for: suggestion, unit: unit) {
            Text(verbatim: alternative)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
