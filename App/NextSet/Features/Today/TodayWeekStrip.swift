import LiftCore
import LiftData
import SwiftUI

/// The week of the active plan: one tile per plan day in week order (docs/DESIGN.md 4.1). A tile shows
/// the plate colour, the name, the weekday and the state as an icon with a word; a tap opens the
/// preview of that workout, from which it can be started on any day.
///
/// Up to four tiles share the width; more scroll sideways. At the accessibility text sizes the tiles
/// become full-width rows below each other, so that no name or state is cut.
///
/// Identifiers: `today.week.<index>.<open|inProgress|done>`, the index in week order.
struct TodayWeekStrip: View {
    /// The plan days in week order.
    let days: [PlanDayStatus]
    /// Opens the preview of a plan day.
    let onSelect: (PlanDayStatus) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var scrollingTileWidth: CGFloat = 104

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Theme.Spacing.xs) {
                tiles(layout: .row)
            }
        } else if days.count > 4 {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Theme.Spacing.xs) {
                    tiles(layout: .tile)
                        .frame(width: scrollingTileWidth)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .scrollIndicators(.hidden)
        } else {
            HStack(alignment: .top, spacing: Theme.Spacing.xs) {
                tiles(layout: .tile)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tiles(layout: TodayWeekTile.Layout) -> some View {
        ForEach(Array(days.enumerated()), id: \.element.id) { index, status in
            Button {
                onSelect(status)
            } label: {
                TodayWeekTile(status: status, layout: layout)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: TodayText.spokenDay(status)))
            .accessibilityHint(Text("Shows the exercises of this workout"))
            .accessibilityIdentifier("today.week.\(index).\(status.state.rawValue)")
        }
    }
}

/// One plan day of the week.
struct TodayWeekTile: View {
    /// How the tile is laid out.
    enum Layout: Sendable {
        /// A narrow tile: colour bar on top, the texts below each other.
        case tile
        /// A full-width row, for the accessibility text sizes.
        case row
    }

    /// Where the plan day stands this week.
    let status: PlanDayStatus
    /// Tile or row.
    let layout: Layout

    @ScaledMetric(relativeTo: .subheadline) private var barHeight: CGFloat = 5

    private var plate: PlateColor {
        PlateColor(hex: status.planDay.colorHex)
    }

    /// "Today" for the workout planned for today, otherwise the weekday.
    private var dayText: String {
        if status.isScheduledToday {
            return String(localized: "Today")
        }
        return TodayText.weekday(of: status.planDay, style: layout == .row ? .full : .short)
    }

    var body: some View {
        Group {
            switch layout {
            case .tile: tile
            case .row: row
            }
        }
        .background(
            Theme.cardBackground,
            in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
        )
        .overlay {
            if status.isScheduledToday {
                // Today's workout is marked by the word "Today" and, in addition, by a frame.
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: 2)
            }
        }
        .contentShape(.rect)
    }

    private var tile: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Capsule()
                .fill(plate.fill)
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1))
                .frame(height: barHeight)
                .frame(maxWidth: .infinity)
            Text(verbatim: status.planDay.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Text(verbatim: dayText)
                .font(.caption.weight(status.isScheduledToday ? .bold : .regular))
                .foregroundStyle(status.isScheduledToday ? Color.primary : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.xxs) {
                    stateIcon
                    stateText(lines: 1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    stateIcon
                    stateText(lines: 2)
                }
            }
        }
        .padding(Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, maxHeight: .infinity, alignment: .topLeading)
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            PlateBadge(status.planDay.name, plate: plate, style: .bar)
            Text(verbatim: dayText)
                .font(.subheadline.weight(status.isScheduledToday ? .bold : .regular))
                .foregroundStyle(status.isScheduledToday ? Color.primary : Color.secondary)
            HStack(spacing: Theme.Spacing.xs) {
                stateIcon
                stateText(lines: nil)
            }
        }
        .padding(Theme.Spacing.s)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
    }

    private var stateIcon: some View {
        Image(systemName: TodayText.stateSymbol(status.state))
            .font(layout == .row ? .subheadline : .caption)
            .foregroundStyle(status.state == .done ? Theme.positive : Color.primary)
            .accessibilityHidden(true)
    }

    private func stateText(lines: Int?) -> some View {
        Text(verbatim: TodayText.stateName(status.state))
            .font(layout == .row ? .subheadline : .caption2.weight(.medium))
            .lineLimit(lines)
            .minimumScaleFactor(lines == 2 ? 0.8 : 1)
    }
}
