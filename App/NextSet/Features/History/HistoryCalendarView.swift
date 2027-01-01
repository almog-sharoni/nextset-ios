import LiftCore
import LiftData
import SwiftUI

/// The month calendar of the past workouts (drawing 36): the title of the month with the arrows, the weekday letters and
/// the months as pages of days. A workout is a full plate in its colour with the initials below; the selected day has a
/// ring. A swipe turns the month, and time goes forward in the reading direction.
///
/// Identifiers for UI tests: `history.calendar.title`, `history.calendar.previous`, `history.calendar.next`,
/// `history.calendar.today`, `history.calendar.grid` and one `history.day.<yyyy-MM-dd>` per day.
struct HistoryCalendarView: View {
    /// The months the calendar can show, oldest first; `month` is one of them.
    let months: [HistoryMonth]
    /// The month on screen.
    let month: HistoryMonth
    /// 1 (Sunday) … 7 (Saturday): the weekday every row starts on.
    let firstWeekday: Int
    /// The history, by day.
    let index: HistoryIndex
    let initials: HistoryInitials
    /// The current day.
    let today: DayKey
    /// The day whose workouts are listed under the grid.
    let selectedDay: DayKey
    /// Called when a day is tapped.
    let onSelect: (DayKey) -> Void
    /// Called to show another month: by an arrow, by **Today** or after a swipe.
    let onShow: (HistoryMonth) -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            header
            HistoryMonthPager(
                months: months,
                month: month,
                firstWeekday: firstWeekday,
                index: index,
                initials: initials,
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
                .typeStyle(.rowTitle)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("history.calendar.title")

            HStack(spacing: Theme.Spacing.m) {
                if !month.contains(today) || selectedDay != today {
                    Button {
                        onShow(HistoryMonth(containing: today))
                    } label: {
                        Text("Today", comment: "Relative day")
                            .typeStyle(.link)
                            .minimumHitTarget()
                    }
                    .accessibilityIdentifier("history.calendar.today")
                }
                arrow("chevron.backward", to: month.previous, isEnabled: month > (months.first ?? month))
                    .accessibilityLabel(Text("Previous month", comment: "History calendar: button that shows the month before"))
                    .accessibilityIdentifier("history.calendar.previous")
                arrow("chevron.forward", to: month.next, isEnabled: month < (months.last ?? month))
                    .accessibilityLabel(Text("Next month", comment: "History calendar: button that shows the month after"))
                    .accessibilityIdentifier("history.calendar.next")
            }
            // Inside a list row every button needs a style of its own, or the row takes the tap.
            .buttonStyle(.borderless)
        }
    }

    private func arrow(_ symbol: String, to other: HistoryMonth, isEnabled: Bool) -> some View {
        Button { onShow(other) } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.faint)
                .minimumHitTarget()
        }
        .disabled(!isEnabled)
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
    let initials: HistoryInitials
    let today: DayKey
    let selectedDay: DayKey
    let onSelect: (DayKey) -> Void
    let onShow: (HistoryMonth) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The height of one week of the grid: a day number above a marker.
    @ScaledMetric(relativeTo: .callout) private var cellHeight: CGFloat = 63
    @ScaledMetric(relativeTo: .caption) private var weekdayHeight: CGFloat = 22
    /// The page in the middle of the scroll view, as the identity of its month (`HistoryMonth.id`).
    /// The scroll view writes it while it scrolls; writing it scrolls to that page.
    @State private var pageID: Int?

    init(
        months: [HistoryMonth],
        month: HistoryMonth,
        firstWeekday: Int,
        index: HistoryIndex,
        initials: HistoryInitials,
        today: DayKey,
        selectedDay: DayKey,
        onSelect: @escaping (DayKey) -> Void,
        onShow: @escaping (HistoryMonth) -> Void
    ) {
        self.months = months
        self.month = month
        self.firstWeekday = firstWeekday
        self.index = index
        self.initials = initials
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
                    .typeStyle(.small)
                    .foregroundStyle(Theme.sub)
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
                                initials: initials,
                                isToday: day == today,
                                isFuture: today.days(to: day) > 0,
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

/// One day of the month grid: the number on the plate of what was done, the initials below. A button; VoiceOver reads it
/// as one element.
struct HistoryDayCell: View {
    let day: DayKey
    /// What happened on the day; `nil` for a day without a workout or cardio.
    let entries: HistoryDay?
    let initials: HistoryInitials
    let isToday: Bool
    let isFuture: Bool
    let isSelected: Bool
    /// The height of the cell: every week of the grid is this high.
    let height: CGFloat
    let action: () -> Void

    @ScaledMetric(relativeTo: .callout) private var scaledPlateSize: CGFloat = 36
    /// The ring of the selected day is 4 points outside the plate, and both fit a column of the smallest phone.
    private var plateSize: CGFloat { min(scaledPlateSize, 38) }

    var body: some View {
        let workout = entries?.workouts.first
        let colors = workout.map { WorkoutColors(hex: $0.colorHex) }
        let count = (entries?.workouts.count ?? 0) + (entries?.cardio.count ?? 0)
        return Button(action: action) {
            VStack(spacing: 4) {
                Text(verbatim: LTR.isolate(String(day.day)))
                    .font(.system(.body, design: .rounded).weight(entries != nil || isToday ? .semibold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(colors?.onPlate ?? (isFuture ? Theme.faint : Theme.ink))
                    .frame(width: plateSize, height: plateSize)
                    .background {
                        if let colors {
                            Circle().fill(colors.plate)
                                    .overlay(Circle().strokeBorder(colors.plateEdge, lineWidth: 1.5))
                        } else if entries != nil {
                            Circle().fill(Theme.soft)
                        }
                    }
                    .overlay {
                        if isSelected {
                            Circle().inset(by: -4).strokeBorder(Theme.ink, lineWidth: 2)
                        }
                    }
                    .padding(.top, 5)
                Group {
                    if count > 1 {
                        Text(verbatim: LTR.isolate(String(count)))
                    } else if let workout {
                        Text(verbatim: initials[workout.name])
                    } else if let cardio = entries?.cardio.first {
                        Image(systemName: HistoryCardioSymbol.name(for: cardio))
                    } else {
                        Text(verbatim: " ")
                    }
                }
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(Theme.sub)
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: max(height, Theme.Size.minHitTarget))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: HistoryText.spokenDay(day, entries: entries, isToday: isToday)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("history.day.\(day.string)")
    }
}
