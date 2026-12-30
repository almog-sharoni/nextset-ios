import LiftCore
import LiftData
import SwiftUI

/// The month grid of the History calendar (docs/DESIGN.md 4.3): the title of the month with the
/// controls to move between months, the weekday initials and one cell per day.
///
/// - The week starts on `firstWeekday` (`SharedSettings.firstWeekday`). The rows are laid out in
///   reading order, so in Hebrew the first weekday is at the right.
/// - A day with a workout shows a marker in the workout's plate colour **with** the workout's first
///   letter (or the number of entries when there are several); a day with cardio only shows the cardio
///   symbol. The colour never stands alone.
/// - Today is a filled circle behind the day number, the selected day has an outline around its cell:
///   two shapes, not two colours.
/// - Every day is one VoiceOver element ("Sunday, 8 March, Upper A done") and a button of at least
///   44 pt. The numbers of the grid stop growing at the first accessibility text size, so that seven
///   columns still fit; the rows of the selected day below the grid use the full text size.
/// - Months change with the arrows, with a horizontal swipe over the grid and with **Today**.
///
/// Identifiers for UI tests: `history.calendar.title`, `history.calendar.previous`,
/// `history.calendar.next`, `history.calendar.today`, `history.calendar.grid` and one
/// `history.day.<yyyy-MM-dd>` per day.
struct HistoryCalendarView: View {
    /// The month on screen.
    let month: HistoryMonth
    /// 1 (Sunday) … 7 (Saturday): the weekday every row starts on.
    let firstWeekday: Int
    /// The history, by day.
    let index: HistoryIndex
    /// The current day.
    let today: DayKey
    /// The day whose workouts are listed under the grid.
    let selectedDay: DayKey
    /// Called when a day is tapped.
    let onSelect: (DayKey) -> Void
    /// Called to show another month.
    let onShow: (HistoryMonth) -> Void

    @Environment(\.layoutDirection) private var layoutDirection

    /// How far a horizontal drag must go to turn the month.
    private static let swipeDistance: CGFloat = 50

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            header
            VStack(spacing: Theme.Spacing.xxs) {
                weekdayRow
                ForEach(Array(month.weeks(firstWeekday: firstWeekday).enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                            if let day {
                                HistoryDayCell(
                                    day: day,
                                    entries: index.day(day),
                                    isToday: day == today,
                                    isSelected: day == selectedDay
                                ) {
                                    onSelect(day)
                                }
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                }
            }
            // Seven columns do not fit the largest text sizes: the grid stops growing here.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("history.calendar.grid")
            .contentShape(.rect)
            .simultaneousGesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        swiped(value.translation)
                    }
            )
        }
    }

    // MARK: Header

    private var header: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: HistoryText.monthTitle(month))
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("history.calendar.title")

            HStack(spacing: Theme.Spacing.xs) {
                Button {
                    onShow(HistoryMonth(containing: today))
                } label: {
                    Text("Today", comment: "Relative day")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Theme.Spacing.s)
                        .frame(minHeight: Theme.Size.minHitTarget)
                        .background(Theme.fill, in: Capsule())
                }
                .disabled(month.contains(today) && selectedDay == today)
                .accessibilityIdentifier("history.calendar.today")

                Button {
                    onShow(month.previous)
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.body.weight(.semibold))
                        .minimumHitTarget()
                }
                .accessibilityLabel(Text("Previous month", comment: "History calendar: button that shows the month before"))
                .accessibilityIdentifier("history.calendar.previous")

                Button {
                    onShow(month.next)
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.body.weight(.semibold))
                        .minimumHitTarget()
                }
                .accessibilityLabel(Text("Next month", comment: "History calendar: button that shows the month after"))
                .accessibilityIdentifier("history.calendar.next")
            }
            // Inside a list row every button needs a style of its own, or the row takes the tap.
            .buttonStyle(.borderless)
        }
    }

    /// The initials of the weekdays above the columns. VoiceOver reads the weekday with every day,
    /// so the initials are hidden from it.
    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(DateText.orderedWeekdays(firstWeekday: firstWeekday), id: \.self) { weekday in
                Text(verbatim: DateText.weekdayName(weekday, style: .veryShort))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Swipe

    /// Turns the month after a horizontal drag. The next month is where reading continues: a drag
    /// towards the leading edge shows it (to the left in English, to the right in Hebrew).
    private func swiped(_ translation: CGSize) {
        guard abs(translation.width) >= Self.swipeDistance, abs(translation.width) > abs(translation.height) * 1.5 else {
            return
        }
        let towardsLeading = layoutDirection == .rightToLeft ? translation.width > 0 : translation.width < 0
        onShow(towardsLeading ? month.next : month.previous)
    }
}

/// One day of the month grid: the number, the marker of what was done and the two states (today,
/// selected). A button; VoiceOver reads it as one element.
struct HistoryDayCell: View {
    /// The day.
    let day: DayKey
    /// What happened on the day; `nil` for a day without a workout or cardio.
    let entries: HistoryDay?
    /// Whether the day is today.
    let isToday: Bool
    /// Whether the day is the selected one.
    let isSelected: Bool
    /// Selects the day.
    let action: () -> Void

    @ScaledMetric(relativeTo: .callout) private var numberSize: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var markerSize: CGFloat = 22

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(verbatim: LTR.isolate(String(day.day)))
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(isToday ? Theme.onInk : Theme.ink)
                    .frame(minWidth: numberSize, minHeight: numberSize)
                    .background {
                        if isToday {
                            Circle().fill(Theme.ink)
                        }
                    }
                marker
                    .frame(width: markerSize, height: markerSize)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
            .padding(.vertical, Theme.Spacing.xxs)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(Theme.fill)
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                                .strokeBorder(Theme.ink, lineWidth: 1.5)
                        )
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: HistoryText.spokenDay(day, entries: entries, isToday: isToday)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("history.day.\(day.string)")
    }

    /// The plate colour of the day's first workout with a letter or a count on it; the cardio symbol
    /// on a neutral fill for a day with cardio only; nothing for a day without entries.
    @ViewBuilder
    private var marker: some View {
        if let entries {
            let plate = entries.workouts.first.map { PlateColor(hex: $0.colorHex) } ?? PlateColor.neutral
            let text = HistoryText.marker(for: entries)
            Circle()
                .fill(plate.fill)
                .overlay(Circle().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1))
                .overlay {
                    if text.isEmpty {
                        Image(systemName: HistoryCardioSymbol.general)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(plate.onFill)
                    } else {
                        Text(verbatim: text)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(plate.onFill)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(.horizontal, 2)
                    }
                }
        } else {
            Color.clear
        }
    }
}
