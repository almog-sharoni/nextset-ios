import LiftCore
import LiftData
import SwiftUI

/// The month calendar of the History tab (docs/DESIGN.md 4.3): the title of the month with the
/// controls to move between months, the weekday initials and the months as pages of day cells.
///
/// - The months are pages of a horizontal scroll view: a swipe over the grid turns the month, the
///   arrows and **Today** scroll to it. The pages run in reading order, so in Hebrew the older months
///   are to the right. The calendar covers ``HistoryIndex/calendarMonths(current:)``: the month of
///   the oldest entry up to the current month.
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
///
/// Identifiers for UI tests: `history.calendar.title`, `history.calendar.previous`,
/// `history.calendar.next`, `history.calendar.today`, `history.calendar.grid` and one
/// `history.day.<yyyy-MM-dd>` per day. The pages next to the month on screen may exist off screen.
struct HistoryCalendarView: View {
    /// The months the calendar can show, oldest first; `month` is one of them.
    let months: [HistoryMonth]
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
    /// Called to show another month: by an arrow, by **Today** or after a swipe.
    let onShow: (HistoryMonth) -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            header
            HistoryMonthPager(
                months: months,
                month: month,
                firstWeekday: firstWeekday,
                index: index,
                today: today,
                selectedDay: selectedDay,
                onSelect: onSelect,
                onShow: onShow
            )
            // Seven columns do not fit the largest text sizes: the grid stops growing here.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
                // Nothing is older than the first month of the calendar.
                .disabled(month <= (months.first ?? month))
                .accessibilityLabel(Text("Previous month", comment: "History calendar: button that shows the month before"))
                .accessibilityIdentifier("history.calendar.previous")

                Button {
                    onShow(month.next)
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.body.weight(.semibold))
                        .minimumHitTarget()
                }
                .disabled(month >= (months.last ?? month))
                .accessibilityLabel(Text("Next month", comment: "History calendar: button that shows the month after"))
                .accessibilityIdentifier("history.calendar.next")
            }
            // Inside a list row every button needs a style of its own, or the row takes the tap.
            .buttonStyle(.borderless)
        }
    }
}

/// The weekday initials and, under them, the months as pages that are swiped sideways.
///
/// The scroll view is the system's: it pages, follows the finger and mirrors itself in a right-to-left
/// layout. `month` stays the single truth about the month on screen: a swipe is reported with `onShow`
/// once the pages have come to rest, and a change of `month` (an arrow, **Today**) scrolls to its page.
/// The height is that of the month on screen (four to six weeks), so the rows of the selected day
/// start right under the last week.
private struct HistoryMonthPager: View {
    let months: [HistoryMonth]
    let month: HistoryMonth
    let firstWeekday: Int
    let index: HistoryIndex
    let today: DayKey
    let selectedDay: DayKey
    let onSelect: (DayKey) -> Void
    let onShow: (HistoryMonth) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The height of one week of the grid: a day number above a marker.
    @ScaledMetric(relativeTo: .callout) private var cellHeight: CGFloat = 64
    @ScaledMetric(relativeTo: .caption) private var weekdayHeight: CGFloat = 22
    /// The page in the middle of the scroll view, as the identity of its month (`HistoryMonth.id`).
    /// The scroll view writes it while it scrolls; writing it scrolls to that page.
    @State private var pageID: Int?

    init(
        months: [HistoryMonth],
        month: HistoryMonth,
        firstWeekday: Int,
        index: HistoryIndex,
        today: DayKey,
        selectedDay: DayKey,
        onSelect: @escaping (DayKey) -> Void,
        onShow: @escaping (HistoryMonth) -> Void
    ) {
        self.months = months
        self.month = month
        self.firstWeekday = firstWeekday
        self.index = index
        self.today = today
        self.selectedDay = selectedDay
        self.onSelect = onSelect
        self.onShow = onShow
        _pageID = State(initialValue: month.id)
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.xxs) {
            weekdayRow
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 0) {
                    ForEach(months) { page in
                        // Every page is exactly as large as the scroll view, with its weeks at the
                        // top: a neighbour with more weeks cannot move the month on screen.
                        grid(of: page)
                            .containerRelativeFrame([.horizontal, .vertical], alignment: .top)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $pageID, anchor: .center)
            .scrollIndicators(.hidden)
            .frame(height: CGFloat(weekCount) * cellHeight)
            .onScrollPhaseChange { _, phase in
                if phase == .idle {
                    settled()
                }
            }
            .accessibilityIdentifier("history.calendar.grid")
        }
        // A page that has held the middle for a moment is the month as well: a finger that rests
        // half-way, or a scroll that ends without reporting that it came to rest.
        .task(id: pageID) {
            guard pageInTheMiddle != nil else { return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            settled()
        }
        // An arrow or Today chose another month: scroll to its page.
        .onChange(of: month) { oldValue, newValue in
            guard pageID != newValue.id else { return }
            if reduceMotion || abs(oldValue.months(to: newValue)) > 1 {
                pageID = newValue.id
            } else {
                withAnimation(Theme.Motion.standard(reduceMotion: reduceMotion)) {
                    pageID = newValue.id
                }
            }
        }
    }

    /// The month of the page in the middle of the scroll view, when it is not `month`.
    private var pageInTheMiddle: HistoryMonth? {
        guard let pageID, pageID != month.id, let first = months.first else { return nil }
        let offset = pageID - first.id
        return months.indices.contains(offset) ? months[offset] : nil
    }

    /// The weeks the scroll view has room for: those of the month on screen and, during a swipe,
    /// those of the page that has taken the middle.
    private var weekCount: Int {
        let shown = month.weeks(firstWeekday: firstWeekday).count
        guard let page = pageInTheMiddle else { return shown }
        return max(shown, page.weeks(firstWeekday: firstWeekday).count)
    }

    /// The pages came to rest: a swipe that ended on another month shows that month.
    private func settled() {
        guard let page = pageInTheMiddle else { return }
        onShow(page)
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
        .frame(height: weekdayHeight)
        .accessibilityHidden(true)
    }

    /// One month: a row per week, seven cells per row.
    private func grid(of page: HistoryMonth) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(page.weeks(firstWeekday: firstWeekday).enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        if let day {
                            HistoryDayCell(
                                day: day,
                                entries: index.day(day),
                                isToday: day == today,
                                isSelected: day == selectedDay,
                                height: cellHeight
                            ) {
                                onSelect(day)
                            }
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: cellHeight)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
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
    /// The height of the cell: every week of the grid is this high.
    let height: CGFloat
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
            .frame(maxWidth: .infinity)
            .frame(height: max(height - 2, Theme.Size.minHitTarget))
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
            .frame(height: max(height, Theme.Size.minHitTarget))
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
