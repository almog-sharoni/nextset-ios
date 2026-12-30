import LiftCore
import SwiftUI

/// The standing records of one exercise (docs/DESIGN.md 4.4): the heaviest weight, the best estimated
/// 1RM and the most reps at each weight, each with the day it was set.
///
/// For an assistance exercise "heaviest" is the least assistance and there is no estimate (LiftCore
/// decides both). The weights of the rep table start with the one whose record is the most recent;
/// the table shows `collapsedCount` of them until it is opened.
///
/// Identifiers for UI tests: `exerciseDetail.records` (the heading), `exerciseDetail.record.heaviestWeight`,
/// `exerciseDetail.record.bestE1RM`, `exerciseDetail.record.reps.<row>` (row from 0),
/// `exerciseDetail.records.toggle`, `exerciseDetail.records.empty`.
struct ExerciseRecordsCard: View {
    /// How many weights the rep table shows before it is opened.
    static let collapsedCount = 3

    let progress: ExerciseProgress
    /// The current time (`services.now()`).
    let now: Date
    let unit: WeightUnit

    @State private var showsAllWeights = false

    var body: some View {
        let records = progress.records
        let repRecords = progress.repRecords
        Card {
            Label {
                Text("Records", comment: "Heading of the personal records of an exercise")
            } icon: {
                Image(systemName: Theme.Symbol.record)
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("exerciseDetail.records")

            if records.isEmpty {
                Text("No records yet", comment: "Exercise detail: no set of the exercise has a weight and reps, so there is no record")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("exerciseDetail.records.empty")
            } else {
                if let heaviest = records.heaviestWeight {
                    row(heaviest, title: PersonalRecordKind.heaviestWeight.displayName(loadType: progress.loadType))
                        .accessibilityIdentifier("exerciseDetail.record.heaviestWeight")
                }
                if let estimate = records.bestE1RM {
                    Divider()
                    row(estimate, title: PersonalRecordKind.bestE1RM.displayName(loadType: progress.loadType))
                        .accessibilityIdentifier("exerciseDetail.record.bestE1RM")
                }
                if !repRecords.isEmpty {
                    Divider()
                    Text(verbatim: PersonalRecordKind.bestRepsAtWeight.displayName(loadType: progress.loadType))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    let shown = showsAllWeights ? repRecords : Array(repRecords.prefix(Self.collapsedCount))
                    ForEach(Array(shown.enumerated()), id: \.element.setID) { index, record in
                        row(record, title: nil)
                            .accessibilityIdentifier("exerciseDetail.record.reps.\(index)")
                    }
                    if repRecords.count > Self.collapsedCount {
                        toggle(count: repRecords.count)
                    }
                }
            }
        }
    }

    /// One record: what it is (or, in the rep table, nothing), its value and the day it was set.
    private func row(_ record: PersonalRecord, title: String?) -> some View {
        let value = ProgressText.value(of: record, unit: unit)
        let day = DateText.day(record.date, relativeTo: now)
        let spoken = [title, ProgressText.spokenValue(of: record, unit: unit), DateText.fullDay(record.date)]
            .compactMap { $0 }
            .joined(separator: ", ")
        return AdaptiveStack(spacing: Theme.Spacing.xxs, rowAlignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                if let title {
                    // In Hebrew the name of a record can start with "1RM".
                    Text(verbatim: ProgressText.inReadingDirection(title))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: value)
                    .font(title == nil ? .numberBody : .numberL)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: day)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private func toggle(count: Int) -> some View {
        Button {
            showsAllWeights.toggle()
        } label: {
            HStack(spacing: Theme.Spacing.xxs) {
                if showsAllWeights {
                    Text("Show fewer", comment: "Records of an exercise: button that folds the table of reps per weight")
                } else {
                    Text("Show all \(count) weights", comment: "Records of an exercise: button that opens the whole table of reps per weight; the number is how many weights it has")
                }
                Image(systemName: showsAllWeights ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .minimumHitTarget()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("exerciseDetail.records.toggle")
    }
}
