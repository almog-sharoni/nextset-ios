import LiftCore
import LiftData
import SwiftUI

/// One finished workout in the history list and under the calendar: the plate colour as a bar along
/// the leading edge, the name, the day and duration, sets and volume, and a trophy with the number of
/// records when the workout set any (docs/DESIGN.md 4.3).
///
/// The colour never stands alone (the name is next to it) and the trophy always has its number. The
/// row is drawn only; the caller makes it a link and gives it the VoiceOver label
/// (`HistoryText.spoken(_:unit:calendar:language:)`).
struct HistoryWorkoutRow: View {
    /// The workout.
    let workout: HistoryWorkoutSummary
    /// The current time, for "Today" and "Yesterday".
    let now: Date
    /// The unit volumes are shown in.
    let unit: WeightUnit
    /// The user's calendar.
    var calendar: Calendar = .current

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var barWidth: CGFloat = 5

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.s) {
            Capsule()
                .fill(PlateColor(hex: workout.colorHex).fill)
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1))
                .frame(width: barWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                // A workout name is data: shown as typed, in any language.
                Text(verbatim: workout.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(verbatim: HistoryText.whenLine(of: workout, now: now, calendar: calendar))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(verbatim: HistoryText.workLine(of: workout, unit: unit))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if workout.hasRecords && dynamicTypeSize.isAccessibilitySize {
                    // At the accessibility sizes the trophy gets a line of its own, with words.
                    HistoryRecordBadge(count: workout.recordCount, showsWords: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if workout.hasRecords && !dynamicTypeSize.isAccessibilitySize {
                HistoryRecordBadge(count: workout.recordCount, showsWords: false)
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }
}

/// The trophy of a workout that set records, with their number: never the symbol or a colour alone.
struct HistoryRecordBadge: View {
    /// How many records the workout set.
    let count: Int
    /// `true` writes "2 records" next to the trophy, `false` the number alone.
    let showsWords: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            Image(systemName: Theme.Symbol.record)
            Text(verbatim: showsWords ? HistoryText.records(count) : LTR.isolate(String(count)))
                .monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .padding(.horizontal, showsWords ? 0 : Theme.Spacing.xs)
        .padding(.vertical, showsWords ? 0 : Theme.Spacing.xxs)
        .background {
            if !showsWords {
                Capsule().fill(Theme.fill)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: HistoryText.records(count)))
    }
}

/// One cardio entry that belongs to no workout, in the history list and under the calendar. It has a
/// symbol of its own instead of a plate colour, so it cannot be taken for a workout.
struct HistoryCardioRow: View {
    /// The entry.
    let cardio: CardioRecord
    /// The current time, for "Today" and "Yesterday".
    let now: Date
    /// The user's calendar.
    var calendar: Calendar = .current

    @ScaledMetric(relativeTo: .headline) private var symbolWidth: CGFloat = 28

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.s) {
            Image(systemName: HistoryCardioSymbol.name(for: cardio))
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: HistoryText.cardioName(cardio))
                    .font(.headline)
                    .lineLimit(2)
                Text(verbatim: HistoryText.cardioLine(of: cardio, now: now, calendar: calendar))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !cardio.notes.isEmpty {
                    Text(verbatim: cardio.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }
}

/// The SF Symbol of a cardio entry.
enum HistoryCardioSymbol {
    /// The symbol of every cardio entry whose type has none of its own, and of cardio in general.
    static let general = "figure.walk"

    /// The symbol of an entry: by its known type, the general one for a type the user typed.
    static func name(for cardio: CardioRecord) -> String {
        guard let type = cardio.knownType else { return general }
        switch type {
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .treadmill: return "figure.walk.treadmill"
        case .bike: return "bicycle"
        case .elliptical: return "figure.elliptical"
        case .stairs: return "figure.stairs"
        case .rower: return "figure.rower"
        case .swim: return "figure.pool.swim"
        case .other: return general
        }
    }
}
