import Foundation
import Testing
@testable import LiftCore

/// Regression tests for arithmetic overflow in the training block calculation. Before the fix the
/// test process was killed by the overflow trap.
@Suite("Review regressions: block status with extreme values")
struct ReviewOverflowRegressionTests {
    let calendar = TimeFixtures.jerusalem

    @Test("a huge deload interval does not crash")
    func hugeDeloadIntervalDoesNotCrash() {
        let plan = ScheduleFixtures.plan(
            ScheduleFixtures.exampleDays, blockStartDate: TimeFixtures.local(2026, 5, 3, 12),
            blockLengthWeeks: nil, deloadEveryWeeks: Int.max
        )
        let today = Schedule.today(plan: plan, workouts: [], now: TimeFixtures.local(2026, 5, 20, 9), calendar: calendar)
        #expect(today.block?.isDeloadWeek == false)
    }
}
