import Foundation

// Training blocks and planned lighter weeks (Release 3).
//
// A plan may set `blockStartDate`, `blockLengthWeeks` and `deloadEveryWeeks`. Weeks are counted as
// calendar weeks (see `CalendarWeek`), so the count changes on the user's first weekday and never
// drifts when the clocks change:
//
// - Week 1 is the calendar week that contains `blockStartDate`, also when the block starts mid-week.
// - With a block length, blocks follow each other without a gap: after week `blockLengthWeeks`
//   comes week 1 of the next block.
// - Without a block length there is one open-ended block and the weeks just keep counting.
// - Every `deloadEveryWeeks`-th week of a block is a lighter week (weeks N, 2N, 3N … of the block).
//   The count starts again with every block.

/// Where the current week stands in the plan's training block.
public struct BlockStatus: Hashable, Sendable {
    /// Which block the week is in, starting at 1. Always 1 when the plan has no block length.
    public var blockNumber: Int
    /// The week's number within its block, starting at 1.
    public var weekInBlock: Int
    /// Whole calendar weeks since the week of the block start: `0` in the first week.
    public var weeksSinceStart: Int
    /// The block length in weeks, or `nil` when the plan sets none (or a value below 1).
    public var blockLengthWeeks: Int?
    /// Every how many weeks a lighter week falls, or `nil` when the plan sets none (or a value
    /// below 2: "every week is lighter" is not a plan).
    public var deloadEveryWeeks: Int?
    /// `true` when the week is a planned lighter week.
    public var isDeloadWeek: Bool
    /// Weeks until the next lighter week: `0` when this week is one, `nil` when none will come
    /// (no ``deloadEveryWeeks``, or it is longer than the block).
    public var weeksUntilDeload: Int?

    /// `true` in the last week of a block; always `false` when the plan has no block length.
    public var isLastWeekOfBlock: Bool { blockLengthWeeks.map { weekInBlock == $0 } ?? false }

    /// Creates a block status. Normally produced by ``Schedule/blockStatus(plan:now:calendar:firstWeekday:)``.
    public init(
        blockNumber: Int,
        weekInBlock: Int,
        weeksSinceStart: Int,
        blockLengthWeeks: Int?,
        deloadEveryWeeks: Int?,
        isDeloadWeek: Bool,
        weeksUntilDeload: Int?
    ) {
        self.blockNumber = blockNumber
        self.weekInBlock = weekInBlock
        self.weeksSinceStart = weeksSinceStart
        self.blockLengthWeeks = blockLengthWeeks
        self.deloadEveryWeeks = deloadEveryWeeks
        self.isDeloadWeek = isDeloadWeek
        self.weeksUntilDeload = weeksUntilDeload
    }
}

extension Schedule {
    /// The training block the week of `now` falls in.
    ///
    /// Returns `nil` when `plan` is `nil`, has no `blockStartDate`, or the block starts in a later
    /// week than `now`. See the rules at the top of this file.
    /// - Parameters:
    ///   - plan: The active plan.
    ///   - now: The current time (or the start time of a workout, to label that workout).
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday.
    public static func blockStatus(
        plan: PlanRecord?,
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> BlockStatus? {
        guard let plan, let blockStart = plan.blockStartDate else { return nil }
        let gregorian = DayKey.gregorian(matching: calendar)
        let startWeek = CalendarWeek(containing: DayKey(blockStart, gregorian: gregorian), firstWeekday: firstWeekday)
        let currentWeek = CalendarWeek(containing: DayKey(now, gregorian: gregorian), firstWeekday: firstWeekday)
        let weeksSinceStart = startWeek.weeks(to: currentWeek)
        guard weeksSinceStart >= 0 else { return nil }

        let length = plan.blockLengthWeeks.flatMap { $0 >= 1 ? $0 : nil }
        let deloadEvery = plan.deloadEveryWeeks.flatMap { $0 >= 2 ? $0 : nil }
        let blockNumber = length.map { weeksSinceStart / $0 + 1 } ?? 1
        let weekInBlock = length.map { weeksSinceStart % $0 + 1 } ?? weeksSinceStart + 1

        var isDeload = false
        var weeksUntilDeload: Int?
        if let deloadEvery {
            let remainder = weekInBlock % deloadEvery
            isDeload = remainder == 0
            // The weeks to the next multiple of `deloadEvery` at or after this week of the block.
            // Written without rounding `weekInBlock` up to that multiple, which would overflow for
            // a very large `deloadEveryWeeks` (a stored value is not range-checked).
            let untilNext = remainder == 0 ? 0 : deloadEvery - remainder
            if let length {
                if deloadEvery > length {
                    weeksUntilDeload = nil
                } else if untilNext <= length - weekInBlock {
                    weeksUntilDeload = untilNext
                } else {
                    // None left in this block: the first one of the next block. Never more than
                    // `length`, because `deloadEvery <= length` and this week is past the block's
                    // last multiple.
                    weeksUntilDeload = length - weekInBlock + deloadEvery
                }
            } else {
                weeksUntilDeload = untilNext
            }
        }
        return BlockStatus(
            blockNumber: blockNumber,
            weekInBlock: weekInBlock,
            weeksSinceStart: weeksSinceStart,
            blockLengthWeeks: length,
            deloadEveryWeeks: deloadEvery,
            isDeloadWeek: isDeload,
            weeksUntilDeload: weeksUntilDeload
        )
    }

    /// Whether the week of `now` is a planned lighter week of `plan`. `false` when the plan has no
    /// block start, no ``PlanRecord/deloadEveryWeeks``, or the block has not started yet.
    public static func isDeloadWeek(
        plan: PlanRecord?,
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> Bool {
        blockStatus(plan: plan, now: now, calendar: calendar, firstWeekday: firstWeekday)?.isDeloadWeek ?? false
    }
}
