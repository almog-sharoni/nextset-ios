import Foundation
import Testing
@testable import LiftCore

/// Fixtures for the weekly review tests. The review week is Sunday 2026-05-31 … Saturday
/// 2026-06-06 in Israel time; "now" is Thursday of that week at 18:00.
private enum ReviewKit {
    static let calendar = TimeFixtures.jerusalem
    static let week = CalendarWeek(containing: TimeFixtures.key("2026-06-03"))
    static let now = TimeFixtures.local(2026, 6, 4, 18)
    static let library = SessionKit.library
    static let plan = ScheduleFixtures.examplePlan

    /// A workout started at a local time, lasting one hour. Entries get their order from their
    /// position.
    static func workout(
        _ number: Int,
        _ month: Int, _ day: Int, hour: Int = 18, minute: Int = 0,
        planDay: UUID? = ScheduleFixtures.upperA,
        status: WorkoutStatus = .done,
        isDeload: Bool = false,
        cardio: [CardioRecord] = [],
        in calendar: Calendar = calendar,
        _ entries: [WorkoutExerciseRecord] = []
    ) -> WorkoutRecord {
        let start = TimeFixtures.local(2026, month, day, hour, minute, in: calendar)
        return WorkoutRecord(
            id: Fixed.uuid(3000 + number),
            planDayID: planDay,
            name: "Workout \(number)",
            colorHex: "#C8202F",
            startedAt: start,
            endedAt: status == .done ? start.addingTimeInterval(3_600) : nil,
            status: status,
            isDeload: isDeload,
            exercises: entries.enumerated().map { offset, entry in
                var copy = entry
                copy.order = offset
                return copy
            },
            cardio: cardio,
            updatedAt: Fixed.now
        )
    }

    /// A finished session of one exercise: working sets at one weight.
    static func session(
        _ number: Int,
        _ month: Int, _ day: Int,
        _ exerciseID: UUID = SessionKit.chestPress,
        _ weight: Double?, _ reps: [Int?],
        status: WorkoutStatus = .done,
        isDeload: Bool = false
    ) -> WorkoutRecord {
        workout(number, month, day, status: status, isDeload: isDeload, [
            ProgressionKit.entry(exerciseID, ProgressionKit.sets(weight, reps)),
        ])
    }

    static func cardio(
        _ number: Int,
        _ month: Int, _ day: Int,
        minutes: Double?,
        workoutID: UUID? = nil,
        updatedAt: Date = Fixed.now
    ) -> CardioRecord {
        CardioRecord(
            id: Fixed.uuid(4000 + number),
            workoutID: workoutID,
            date: TimeFixtures.local(2026, month, day, 7),
            type: .walk,
            minutes: minutes,
            updatedAt: updatedAt
        )
    }

    static func weight(_ month: Int, _ day: Int, _ kg: Double) -> BodyMeasurementRecord {
        BodyMeasurementRecord(date: TimeFixtures.local(2026, month, day, 7), kind: .weight, value: kg, updatedAt: Fixed.now)
    }

    static func goal(cardio: Int? = nil) -> GoalRecord {
        GoalRecord(id: Fixed.uuid(4999), weeklyCardioMinutes: cardio, updatedAt: Fixed.now)
    }

    static func review(
        week: CalendarWeek = week,
        plan: PlanRecord? = plan,
        workouts: [WorkoutRecord] = [],
        exercises: [ExerciseRecord] = library,
        cardio: [CardioRecord] = [],
        measurements: [BodyMeasurementRecord] = [],
        goal: GoalRecord? = nil,
        now: Date = now,
        calendar: Calendar = calendar
    ) -> WeeklyReviewSummary {
        WeeklyReview.review(
            week: week, plan: plan, workouts: workouts, exercises: exercises, cardio: cardio,
            measurements: measurements, goal: goal, now: now, calendar: calendar
        )
    }

    static func stalled(
        _ workouts: [WorkoutRecord],
        week: CalendarWeek = week,
        exercises: [ExerciseRecord] = library
    ) -> [StalledLift] {
        WeeklyReview.stalledLifts(asOf: week, workouts: workouts, exercises: exercises, calendar: calendar)
    }

    static func point(_ number: Int, _ weight: Double?, _ reps: Int?, e1rm: Double? = nil, isDeload: Bool = false) -> ExerciseSeriesPoint {
        ExerciseSeriesPoint(
            workoutID: Fixed.uuid(5000 + number),
            date: Fixed.time(Double(number) * 86_400),
            topWeightKg: weight,
            repsAtTopWeight: reps,
            bestE1RMKg: e1rm,
            volumeKg: nil,
            setCount: 3,
            isDeload: isDeload
        )
    }
}

// MARK: - Sets per muscle group

@Suite("Weekly review: working sets per muscle group")
struct WeeklyReviewSetsTests {
    /// Sunday: chest press and lat pulldown. Wednesday: assisted pull-up and cable crunch.
    static let workouts: [WorkoutRecord] = [
        ReviewKit.workout(1, 5, 31, [
            ProgressionKit.entry(SessionKit.chestPress, [
                ProgressionKit.set(20, 10, type: .warmup),
                ProgressionKit.set(40, 12), ProgressionKit.set(40, 11), ProgressionKit.set(40, 10),
                ProgressionKit.set(40, 9, done: false),
            ]),
            ProgressionKit.entry(SessionKit.latPulldown, [
                ProgressionKit.set(50, 10), ProgressionKit.set(50, 9), ProgressionKit.set(40, 12, type: .drop),
            ]),
        ]),
        ReviewKit.workout(2, 6, 3, planDay: ScheduleFixtures.upperB, [
            ProgressionKit.entry(SessionKit.assistedPullUp, ProgressionKit.sets(30, [8, 8, 7])),
            ProgressionKit.entry(SessionKit.cableCrunch, ProgressionKit.sets(25, [15, 14])),
        ]),
    ]

    @Test("done working sets are summed per muscle group over the week")
    func counts() {
        let review = ReviewKit.review(workouts: Self.workouts)
        #expect(review.workingSets(for: .chest) == 3)
        // Lat pulldown 2 (the drop set is not a working set) + assisted pull-up 3.
        #expect(review.workingSets(for: .back) == 5)
        #expect(review.workingSets(for: .abs) == 2)
        #expect(review.workingSets(for: .quads) == 0)
        #expect(review.totalWorkingSets == 10)
        #expect(review.unattributedWorkingSets == 0)
    }

    @Test("every muscle group is listed, in the usual order, zeros included")
    func allGroupsListed() {
        let review = ReviewKit.review(workouts: Self.workouts)
        #expect(review.setsPerMuscleGroup.map(\.muscleGroup) == MuscleGroup.allCases)
        #expect(review.setsPerMuscleGroup.map(\.id) == MuscleGroup.allCases)
        #expect(review.trainedMuscleGroups == [
            MuscleGroupSets(muscleGroup: .chest, workingSets: 3),
            MuscleGroupSets(muscleGroup: .back, workingSets: 5),
            MuscleGroupSets(muscleGroup: .abs, workingSets: 2),
        ])
    }

    @Test("warm-ups, drop and failure sets and sets not marked done are not working sets")
    func onlyDoneWorkingSets() {
        let workout = ReviewKit.workout(1, 6, 1, [
            ProgressionKit.entry(SessionKit.legPress, [
                ProgressionKit.set(60, 10, type: .warmup),
                ProgressionKit.set(100, 15),
                ProgressionKit.set(100, 12, type: .failure),
                ProgressionKit.set(80, 15, type: .drop),
                ProgressionKit.set(100, 15, done: false),
            ]),
        ])
        #expect(ReviewKit.review(workouts: [workout]).workingSets(for: .quads) == 1)
    }

    @Test("a working set counts even when its weight or reps were not recorded")
    func setsWithoutNumbersCount() {
        let workout = ReviewKit.workout(1, 6, 1, [
            ProgressionKit.entry(SessionKit.legPress, [ProgressionKit.set(nil, nil), ProgressionKit.set(100, nil)]),
        ])
        #expect(ReviewKit.review(workouts: [workout]).workingSets(for: .quads) == 2)
    }

    @Test("open workouts are not counted")
    func openWorkoutsIgnored() {
        let open = ReviewKit.workout(1, 6, 2, status: .open, [
            ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12])),
        ])
        let review = ReviewKit.review(workouts: [open])
        #expect(review.totalWorkingSets == 0)
        #expect(review.workoutsDone == 0)
    }

    @Test("workouts of other weeks are not counted")
    func otherWeeksIgnored() {
        let entries = [ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12]))]
        let workouts = [
            ReviewKit.workout(1, 5, 30, hour: 23, minute: 30, entries),   // Saturday before
            ReviewKit.workout(2, 5, 31, hour: 0, minute: 30, entries),    // first hour of the week
            ReviewKit.workout(3, 6, 6, hour: 23, minute: 30, entries),    // last hour of the week
            ReviewKit.workout(4, 6, 7, hour: 0, minute: 30, entries),     // Sunday after
        ]
        let review = ReviewKit.review(workouts: workouts)
        #expect(review.workingSets(for: .chest) == 6)
        #expect(review.doneWorkoutIDs == [Fixed.uuid(3002), Fixed.uuid(3003)])
    }

    @Test("the calendar's time zone decides which week a workout belongs to")
    func timeZoneDecidesTheWeek() {
        // Sunday 00:30 in Israel is still Saturday 21:30 in UTC.
        let workout = ReviewKit.workout(1, 5, 31, hour: 0, minute: 30, [
            ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12])),
        ])
        #expect(ReviewKit.review(workouts: [workout]).workingSets(for: .chest) == 3)
        #expect(ReviewKit.review(workouts: [workout], calendar: TimeFixtures.utcCalendar).workingSets(for: .chest) == 0)
    }

    @Test("sets of an exercise that is not in the library are counted apart")
    func unattributedSets() {
        let workout = ReviewKit.workout(1, 6, 1, [
            ProgressionKit.entry(Fixed.uuid(8999), ProgressionKit.sets(40, [12, 12])),
            ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12])),
        ])
        let review = ReviewKit.review(workouts: [workout])
        #expect(review.unattributedWorkingSets == 2)
        #expect(review.workingSets(for: .chest) == 3)
        #expect(review.totalWorkingSets == 5)
    }

    @Test("the same exercise twice in a week adds up; an archived exercise still counts")
    func addsUp() {
        var library = ReviewKit.library
        let index = library.firstIndex { $0.id == SessionKit.chestPress }!
        library[index].isArchived = true
        let workouts = [
            ReviewKit.session(1, 6, 1, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 6, 3, SessionKit.chestPress, 40, [12, 12]),
            ReviewKit.session(3, 6, 4, SessionKit.inclinePress, 30, [15]),
        ]
        #expect(ReviewKit.review(workouts: workouts, exercises: library).workingSets(for: .chest) == 6)
    }

    @Test("the part on its own gives the same numbers as the whole review")
    func partMatchesTheReview() {
        let part = WeeklyReview.setsPerMuscleGroup(
            in: ReviewKit.week, workouts: Self.workouts, exercises: ReviewKit.library, calendar: ReviewKit.calendar
        )
        #expect(part == ReviewKit.review(workouts: Self.workouts).setsPerMuscleGroup)
    }
}

// MARK: - Workouts done vs planned

@Suite("Weekly review: workouts done and planned")
struct WeeklyReviewWorkoutsTests {
    @Test("done workouts are listed oldest first and compared with the plan's days")
    func doneVersusPlanned() {
        let workouts = [
            ReviewKit.workout(2, 6, 1, planDay: ScheduleFixtures.lowerA),
            ReviewKit.workout(1, 5, 31, planDay: ScheduleFixtures.upperA),
        ]
        let review = ReviewKit.review(workouts: workouts)
        #expect(review.doneWorkoutIDs == [Fixed.uuid(3001), Fixed.uuid(3002)])
        #expect(review.workoutsDone == 2)
        #expect(review.plannedWorkouts == 4)
        #expect(review.plannedWorkoutsDone == 2)
        #expect(review.donePlanDayIDs == [ScheduleFixtures.upperA, ScheduleFixtures.lowerA])
        #expect(review.openPlanDayIDs == [ScheduleFixtures.upperB, ScheduleFixtures.lowerB])
    }

    @Test("a plan day done twice counts once as planned; both workouts count as done")
    func samePlanDayTwice() {
        let workouts = [
            ReviewKit.workout(1, 5, 31, planDay: ScheduleFixtures.upperA),
            ReviewKit.workout(2, 6, 2, planDay: ScheduleFixtures.upperA),
        ]
        let review = ReviewKit.review(workouts: workouts)
        #expect(review.workoutsDone == 2)
        #expect(review.plannedWorkoutsDone == 1)
        #expect(review.openPlanDayIDs.count == 3)
    }

    @Test("a workout outside the plan counts as done, not as a planned workout")
    func workoutOutsideThePlan() {
        let workouts = [
            ReviewKit.workout(1, 6, 1, planDay: nil),
            ReviewKit.workout(2, 6, 2, planDay: Fixed.uuid(2999)),   // a day of another plan
        ]
        let review = ReviewKit.review(workouts: workouts)
        #expect(review.workoutsDone == 2)
        #expect(review.plannedWorkoutsDone == 0)
        #expect(review.openPlanDayIDs == ReviewKit.plan.orderedDays.map(\.id))
    }

    @Test("an open workout does not make its plan day done")
    func openWorkout() {
        let review = ReviewKit.review(workouts: [ReviewKit.workout(1, 6, 3, planDay: ScheduleFixtures.upperB, status: .open)])
        #expect(review.workoutsDone == 0)
        #expect(review.openPlanDayIDs.contains(ScheduleFixtures.upperB))
    }

    @Test("without a plan nothing is planned")
    func noPlan() {
        let review = ReviewKit.review(plan: nil, workouts: [ReviewKit.workout(1, 6, 1)])
        #expect(review.workoutsDone == 1)
        #expect(review.plannedWorkouts == 0)
        #expect(review.plannedWorkoutsDone == 0)
    }

    @Test("a workout done last week does not count for this week")
    func lastWeeksWorkout() {
        let review = ReviewKit.review(workouts: [ReviewKit.workout(1, 5, 28, planDay: ScheduleFixtures.lowerB)])
        #expect(review.workoutsDone == 0)
        #expect(review.openPlanDayIDs.count == 4)
    }
}

// MARK: - Cardio

@Suite("Weekly review: cardio minutes")
struct WeeklyReviewCardioTests {
    @Test("minutes of the week are summed and compared with the weekly target")
    func sumAndTarget() {
        let workout = ReviewKit.workout(1, 5, 31, cardio: [
            ReviewKit.cardio(3, 5, 31, minutes: 10, workoutID: Fixed.uuid(3001)),
        ])
        let entries = [
            ReviewKit.cardio(1, 6, 1, minutes: 30),
            ReviewKit.cardio(2, 6, 2, minutes: 20.5),
        ]
        let review = ReviewKit.review(workouts: [workout], cardio: entries, goal: ReviewKit.goal(cardio: 150))
        #expect(review.cardio.minutes == 60.5)
        #expect(review.cardio.targetMinutes == 150)
        #expect(review.cardio.remainingMinutes == 89.5)
        #expect(review.cardio.isMet == false)
        #expect(review.cardio.entryCount == 3)
        #expect(review.cardio.entriesWithoutMinutes == 0)
    }

    @Test("reaching the target is met, with nothing remaining")
    func targetMet() {
        let entries = [ReviewKit.cardio(1, 6, 1, minutes: 90), ReviewKit.cardio(2, 6, 3, minutes: 60)]
        let cardio = ReviewKit.review(cardio: entries, goal: ReviewKit.goal(cardio: 150)).cardio
        #expect(cardio.isMet == true)
        #expect(cardio.remainingMinutes == 0)
    }

    @Test("entries of other weeks are not counted")
    func otherWeeks() {
        let entries = [
            ReviewKit.cardio(1, 5, 30, minutes: 40),
            ReviewKit.cardio(2, 6, 6, minutes: 25),
            ReviewKit.cardio(3, 6, 7, minutes: 40),
        ]
        let cardio = ReviewKit.review(cardio: entries).cardio
        #expect(cardio.minutes == 25)
        #expect(cardio.entryCount == 1)
    }

    @Test("an entry belongs to the day of its own date, not of its workout")
    func entryDateDecides() {
        // The workout is in the week; its cardio entry is dated the Saturday before.
        let workout = ReviewKit.workout(1, 5, 31, cardio: [ReviewKit.cardio(1, 5, 30, minutes: 15)])
        #expect(ReviewKit.review(workouts: [workout]).cardio.entryCount == 0)
    }

    @Test("an entry without minutes is reported, not guessed")
    func missingMinutes() {
        let entries = [
            ReviewKit.cardio(1, 6, 1, minutes: 30),
            ReviewKit.cardio(2, 6, 2, minutes: nil),
            ReviewKit.cardio(3, 6, 3, minutes: -5),
            ReviewKit.cardio(4, 6, 4, minutes: .nan),
        ]
        let cardio = ReviewKit.review(cardio: entries).cardio
        #expect(cardio.minutes == 30)
        #expect(cardio.entryCount == 4)
        #expect(cardio.entriesWithoutMinutes == 3)
    }

    @Test("no minutes recorded at all is unknown, not zero")
    func noMinutes() {
        #expect(ReviewKit.review().cardio.minutes == nil)
        #expect(ReviewKit.review().cardio.entryCount == 0)
        let onlyBlank = ReviewKit.review(cardio: [ReviewKit.cardio(1, 6, 1, minutes: nil)]).cardio
        #expect(onlyBlank.minutes == nil)
        #expect(onlyBlank.entriesWithoutMinutes == 1)
    }

    @Test("without a target there is nothing to meet")
    func noTarget() {
        let entries = [ReviewKit.cardio(1, 6, 1, minutes: 30)]
        for goal in [nil, ReviewKit.goal(cardio: nil), ReviewKit.goal(cardio: 0), ReviewKit.goal(cardio: -10)] {
            let cardio = ReviewKit.review(cardio: entries, goal: goal).cardio
            #expect(cardio.targetMinutes == nil)
            #expect(cardio.remainingMinutes == nil)
            #expect(cardio.isMet == nil)
            #expect(cardio.minutes == 30)
        }
    }

    @Test("a target with nothing logged has everything remaining")
    func targetWithoutEntries() {
        let cardio = ReviewKit.review(goal: ReviewKit.goal(cardio: 150)).cardio
        #expect(cardio.minutes == nil)
        #expect(cardio.remainingMinutes == 150)
        #expect(cardio.isMet == false)
    }

    @Test("an entry that is both in the list and inside its workout is counted once, newest version")
    func deduplicated() {
        let older = ReviewKit.cardio(1, 6, 1, minutes: 20, workoutID: Fixed.uuid(3001), updatedAt: Fixed.time(0))
        let newer = ReviewKit.cardio(1, 6, 1, minutes: 35, workoutID: Fixed.uuid(3001), updatedAt: Fixed.time(60))
        let workout = ReviewKit.workout(1, 6, 1, cardio: [older])
        let cardio = ReviewKit.review(workouts: [workout], cardio: [newer]).cardio
        #expect(cardio.entryCount == 1)
        #expect(cardio.minutes == 35)

        let reversed = ReviewKit.review(workouts: [ReviewKit.workout(1, 6, 1, cardio: [newer])], cardio: [older]).cardio
        #expect(reversed.minutes == 35)
    }

    @Test("the part on its own gives the same numbers as the whole review")
    func partMatchesTheReview() {
        let entries = [ReviewKit.cardio(1, 6, 1, minutes: 30)]
        let goal = ReviewKit.goal(cardio: 100)
        let part = WeeklyReview.cardio(in: ReviewKit.week, workouts: [], cardio: entries, goal: goal, calendar: ReviewKit.calendar)
        #expect(part == ReviewKit.review(cardio: entries, goal: goal).cardio)
        #expect(part == WeeklyCardio(minutes: 30, targetMinutes: 100, entryCount: 1, entriesWithoutMinutes: 0))
    }
}

// MARK: - Weight trend

@Suite("Weekly review: weight trend")
struct WeeklyReviewWeightTrendTests {
    static let measurements: [BodyMeasurementRecord] = [
        ReviewKit.weight(5, 18, 84.0), ReviewKit.weight(5, 20, 83.8), ReviewKit.weight(5, 22, 83.9),
        ReviewKit.weight(5, 25, 83.6), ReviewKit.weight(5, 27, 83.4), ReviewKit.weight(5, 29, 83.5),
        ReviewKit.weight(6, 1, 83.2), ReviewKit.weight(6, 3, 83.0), ReviewKit.weight(6, 4, 83.1),
    ]

    @Test("the current week shows the trend as of now")
    func currentWeek() {
        let goal = GoalRecord(id: Fixed.uuid(4999), targetMinKg: 78, targetMaxKg: 80, updatedAt: Fixed.now)
        let review = ReviewKit.review(measurements: Self.measurements, goal: goal)
        let expected = Trend.weightSummary(
            measurements: Self.measurements, goal: goal, now: ReviewKit.now, calendar: ReviewKit.calendar
        )
        #expect(review.weightTrend == expected)
        #expect(review.weightTrend.today == TimeFixtures.key("2026-06-04"))
        #expect(review.weightTrend.currentAverageKg != nil)
    }

    @Test("a past week shows the trend as it was on the week's last day")
    func pastWeek() {
        let lastWeek = ReviewKit.week.adding(weeks: -1)
        let review = ReviewKit.review(week: lastWeek, measurements: Self.measurements)
        let expected = Trend.weightSummary(
            measurements: Self.measurements, goal: nil, now: TimeFixtures.local(2026, 5, 30, 12), calendar: ReviewKit.calendar
        )
        #expect(review.weightTrend == expected)
        #expect(review.weightTrend.today == TimeFixtures.key("2026-05-30"))
        // Weigh-ins after that Saturday are not part of it.
        #expect(review.weightTrend.lastWeighInDay == TimeFixtures.key("2026-05-29"))
    }

    @Test("on the last day of the week the trend is still read at now")
    func lastDayOfTheWeek() {
        let saturday = TimeFixtures.local(2026, 6, 6, 9)
        let review = ReviewKit.review(measurements: Self.measurements, now: saturday)
        #expect(review.weightTrend.today == TimeFixtures.key("2026-06-06"))
    }

    @Test("without weigh-ins the trend says so instead of showing numbers")
    func noMeasurements() {
        let review = ReviewKit.review()
        #expect(review.weightTrend.currentAverageKg == nil)
        #expect(review.weightTrend.weeklyRateKg == nil)
        #expect(review.weightTrend.insufficiency != nil)
    }
}

// MARK: - Stalled lifts

@Suite("Weekly review: stalled lifts")
struct WeeklyReviewStalledTests {
    @Test("three sessions in a row with the same result: stalled")
    func threeEqualSessions() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        let stalled = ReviewKit.stalled(workouts)
        #expect(stalled.map(\.exercise.id) == [SessionKit.chestPress])
        #expect(stalled.map(\.id) == [SessionKit.chestPress])
        #expect(stalled[0].sessions.map(\.workoutID) == [Fixed.uuid(3001), Fixed.uuid(3002), Fixed.uuid(3003)])
        #expect(stalled[0].lastTrained == TimeFixtures.local(2026, 6, 3, 18))
        #expect(stalled[0].topWeightKg == 40)
    }

    @Test("fewer than three sessions is never stalled", arguments: [0, 1, 2])
    func fewerThanThreeSessions(count: Int) {
        let days = [20, 27, 30]
        let workouts = (0..<count).map { ReviewKit.session($0 + 1, 5, days[$0], SessionKit.chestPress, 40, [12, 12, 12]) }
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("a heavier top weight is an improvement")
    func heavierWeight() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 42.5, [10, 9, 8]),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("more reps at the same top weight is an improvement")
    func moreReps() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [10, 10, 10]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [10, 10, 10]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [11, 10, 10]),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("a higher estimated one-rep max is an improvement, even at a lower weight")
    func higherEstimate() {
        // 40 × 12 estimates 56 kg; 37.5 × 15 estimates 56.25 kg.
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 37.5, [15, 15, 15]),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("an improvement in the middle session counts too")
    func improvementInTheMiddle() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [10, 10, 10]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 42.5, [10, 10, 10]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [10, 10, 10]),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("dropping and coming back to the same result is stalled")
    func dipAndReturn() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 37.5, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        #expect(ReviewKit.stalled(workouts).map(\.exercise.id) == [SessionKit.chestPress])
    }

    @Test("getting worse is stalled as well")
    func gettingWorse() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [11, 11, 10]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [10, 10, 9]),
        ]
        #expect(ReviewKit.stalled(workouts).count == 1)
    }

    @Test("only the last three sessions are looked at")
    func onlyTheLastThree() {
        let earlierProgress = [
            ReviewKit.session(1, 5, 13, SessionKit.chestPress, 37.5, [12, 12, 12]),
            ReviewKit.session(2, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(4, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        let stalled = ReviewKit.stalled(earlierProgress)
        #expect(stalled.count == 1)
        #expect(stalled.first?.sessions.map(\.workoutID) == [Fixed.uuid(3002), Fixed.uuid(3003), Fixed.uuid(3004)])

        let recentProgress = [
            ReviewKit.session(1, 5, 13, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(4, 6, 3, SessionKit.chestPress, 42.5, [10, 10, 10]),
        ]
        #expect(ReviewKit.stalled(recentProgress).isEmpty)
    }

    @Test("assistance is inverted: less assistance is an improvement, more is not")
    func assistanceInverted() {
        let lessAssistance = [
            ReviewKit.session(1, 5, 20, SessionKit.assistedPullUp, 30, [8, 8, 8]),
            ReviewKit.session(2, 5, 27, SessionKit.assistedPullUp, 30, [8, 8, 8]),
            ReviewKit.session(3, 6, 3, SessionKit.assistedPullUp, 25, [6, 6, 6]),
        ]
        #expect(ReviewKit.stalled(lessAssistance).isEmpty)

        let moreAssistance = [
            ReviewKit.session(1, 5, 20, SessionKit.assistedPullUp, 30, [8, 8, 8]),
            ReviewKit.session(2, 5, 27, SessionKit.assistedPullUp, 30, [8, 8, 8]),
            ReviewKit.session(3, 6, 3, SessionKit.assistedPullUp, 35, [10, 10, 10]),
        ]
        #expect(ReviewKit.stalled(moreAssistance).map(\.exercise.id) == [SessionKit.assistedPullUp])
        // The top weight of an assistance exercise is the least assistance used.
        #expect(ReviewKit.stalled(moreAssistance).first?.topWeightKg == 35)
    }

    @Test("assistance: more reps with the same assistance is an improvement")
    func assistanceMoreReps() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.assistedPullUp, 30, [8, 8, 8]),
            ReviewKit.session(2, 5, 27, SessionKit.assistedPullUp, 30, [8, 8, 8]),
            ReviewKit.session(3, 6, 3, SessionKit.assistedPullUp, 30, [9, 8, 8]),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("an exercise not trained in the last four weeks is not reported")
    func fourWeekWindow() {
        // The window is the review week and the three weeks before it: from Sunday 2026-05-10.
        let tooOld = [
            ReviewKit.session(1, 4, 25, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 2, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 9, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        #expect(ReviewKit.stalled(tooOld).isEmpty)

        let justInside = [
            ReviewKit.session(1, 4, 25, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 2, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 10, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        #expect(ReviewKit.stalled(justInside).count == 1)
    }

    @Test("sessions of a planned lighter week are left out")
    func deloadsLeftOut() {
        // The lighter session neither counts as one of the three nor hides the stall.
        let withDeload = [
            ReviewKit.session(1, 5, 13, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 27, SessionKit.chestPress, 35, [12, 12, 12], isDeload: true),
            ReviewKit.session(4, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        let stalled = ReviewKit.stalled(withDeload)
        #expect(stalled.first?.sessions.map(\.workoutID) == [Fixed.uuid(3001), Fixed.uuid(3002), Fixed.uuid(3004)])

        let onlyTwoCounted = Array(withDeload.dropFirst())
        #expect(ReviewKit.stalled(onlyTwoCounted).isEmpty)
    }

    @Test("a lighter week as the newest session does not make the lift look recently trained")
    func deloadIsNotRecentTraining() {
        let workouts = [
            ReviewKit.session(1, 4, 18, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 4, 25, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 2, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(4, 6, 3, SessionKit.chestPress, 35, [12, 12, 12], isDeload: true),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("sessions without recorded weights are left out")
    func unscoredSessionsLeftOut() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, nil, [12, 12, 12]),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("open workouts are not sessions")
    func openWorkoutsIgnored() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [12, 12, 12], status: .open),
        ]
        #expect(ReviewKit.stalled(workouts).isEmpty)
    }

    @Test("archived exercises and exercises missing from the library are not reported")
    func archivedAndUnknownExcluded() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        var archived = ReviewKit.library
        let index = archived.firstIndex { $0.id == SessionKit.chestPress }!
        archived[index].isArchived = true
        #expect(ReviewKit.stalled(workouts, exercises: archived).isEmpty)
        #expect(ReviewKit.stalled(workouts, exercises: ReviewKit.library.filter { $0.id != SessionKit.chestPress }).isEmpty)
        #expect(ReviewKit.stalled(workouts, exercises: []).isEmpty)
    }

    @Test("an exercise listed twice in the library is reported once")
    func duplicateLibraryEntries() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        let library = ReviewKit.library + [SessionKit.exercise(SessionKit.chestPress)]
        #expect(ReviewKit.stalled(workouts, exercises: library).count == 1)
    }

    @Test("what happened after the week does not change the week's review")
    func laterSessionsIgnored() {
        let workouts = [
            ReviewKit.session(1, 5, 20, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 27, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 6, 3, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(4, 6, 10, SessionKit.chestPress, 45, [12, 12, 12]),
        ]
        #expect(ReviewKit.stalled(workouts).count == 1)
        #expect(ReviewKit.stalled(workouts, week: ReviewKit.week.adding(weeks: 1)).isEmpty)
    }

    @Test("stalled lifts are listed most recently trained first, then by name")
    func ordering() {
        func three(_ first: Int, _ exerciseID: UUID, lastDay: Int) -> [WorkoutRecord] {
            [
                ReviewKit.session(first, 5, 18, exerciseID, 40, [12, 12, 12]),
                ReviewKit.session(first + 1, 5, 25, exerciseID, 40, [12, 12, 12]),
                ReviewKit.session(first + 2, 6, lastDay, exerciseID, 40, [12, 12, 12]),
            ]
        }
        let workouts = three(1, SessionKit.chestPress, lastDay: 1)
            + three(11, SessionKit.latPulldown, lastDay: 3)
            + three(21, SessionKit.cableCrunch, lastDay: 1)
        #expect(ReviewKit.stalled(workouts).map(\.exercise.name) == [
            "Wide Grip Lat Pulldown", "Cable Crunch", "Chest Press Machine",
        ])
    }

    @Test("lifts that progress and lifts that stall are told apart in one history")
    func mixedHistory() {
        let workouts = [
            ReviewKit.workout(1, 5, 20, [
                ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12])),
                ProgressionKit.entry(SessionKit.latPulldown, ProgressionKit.sets(50, [10, 10])),
            ]),
            ReviewKit.workout(2, 5, 27, [
                ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12])),
                ProgressionKit.entry(SessionKit.latPulldown, ProgressionKit.sets(50, [11, 10])),
            ]),
            ReviewKit.workout(3, 6, 3, [
                ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(40, [12, 12, 12])),
                ProgressionKit.entry(SessionKit.latPulldown, ProgressionKit.sets(55, [8, 8])),
            ]),
        ]
        let review = ReviewKit.review(workouts: workouts)
        #expect(review.stalledLifts.map(\.exercise.id) == [SessionKit.chestPress])
        #expect(review.stalledLifts == ReviewKit.stalled(workouts))
    }
}

@Suite("Weekly review: the stall rule on its own")
struct WeeklyReviewStallRuleTests {
    @Test("the constants are three sessions and four weeks")
    func constants() {
        #expect(WeeklyReview.stallSessionCount == 3)
        #expect(WeeklyReview.stallLookbackWeeks == 4)
    }

    @Test("a single session, or none, is not stalled")
    func tooFewPoints() {
        #expect(WeeklyReview.isStalled([], loadType: .total) == false)
        #expect(WeeklyReview.isStalled([ReviewKit.point(1, 40, 12, e1rm: 56)], loadType: .total) == false)
    }

    @Test("the oldest session is the baseline the later ones are compared with")
    func baseline() {
        let flat = [ReviewKit.point(1, 40, 12, e1rm: 56), ReviewKit.point(2, 40, 12, e1rm: 56), ReviewKit.point(3, 40, 11, e1rm: 54.7)]
        #expect(WeeklyReview.isStalled(flat, loadType: .total))
        let better = [ReviewKit.point(1, 40, 12, e1rm: 56), ReviewKit.point(2, 40, 12, e1rm: 56), ReviewKit.point(3, 40, 13, e1rm: 57.3)]
        #expect(!WeeklyReview.isStalled(better, loadType: .total))
    }

    @Test("improvement: weight, reps at the same weight, or estimated one-rep max")
    func improvement() {
        let base = ReviewKit.point(1, 40, 12, e1rm: 56)
        #expect(WeeklyReview.isImprovement(ReviewKit.point(2, 42.5, 8, e1rm: 53.8), over: base, loadType: .total))
        #expect(WeeklyReview.isImprovement(ReviewKit.point(2, 40, 13, e1rm: 57.3), over: base, loadType: .total))
        #expect(WeeklyReview.isImprovement(ReviewKit.point(2, 37.5, 15, e1rm: 56.25), over: base, loadType: .total))
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 40, 12, e1rm: 56), over: base, loadType: .total))
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 37.5, 14, e1rm: 55), over: base, loadType: .total))
        // More reps at a lower weight is not "more reps at that weight".
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 35, 14, e1rm: 51.3), over: base, loadType: .total))
    }

    @Test("a difference inside the weight tolerance is not an improvement")
    func tolerance() {
        let base = ReviewKit.point(1, 40, 12, e1rm: 56)
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 40.0001, 12, e1rm: 56.0001), over: base, loadType: .total))
    }

    @Test("assistance: lighter is better and there is no estimate to compare")
    func assistance() {
        let base = ReviewKit.point(1, 30, 8)
        #expect(WeeklyReview.isImprovement(ReviewKit.point(2, 25, 6), over: base, loadType: .assistance))
        #expect(WeeklyReview.isImprovement(ReviewKit.point(2, 30, 9), over: base, loadType: .assistance))
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 35, 12), over: base, loadType: .assistance))
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 30, 8), over: base, loadType: .assistance))
    }

    @Test("missing numbers are never an improvement")
    func missingNumbers() {
        let base = ReviewKit.point(1, 40, 12, e1rm: 56)
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, nil, nil), over: base, loadType: .total))
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 40, nil), over: base, loadType: .total))
        #expect(!WeeklyReview.isImprovement(ReviewKit.point(2, 45, 5, e1rm: 52), over: ReviewKit.point(1, nil, nil), loadType: .total))
    }
}

// MARK: - The whole review

@Suite("Weekly review: the whole review")
struct WeeklyReviewWholeTests {
    @Test("the review of now is the review of the week that contains now")
    func reviewOfNow() {
        let workouts = WeeklyReviewSetsTests.workouts
        let cardio = [ReviewKit.cardio(1, 6, 1, minutes: 30)]
        let byNow = WeeklyReview.review(
            plan: ReviewKit.plan, workouts: workouts, exercises: ReviewKit.library, cardio: cardio,
            measurements: WeeklyReviewWeightTrendTests.measurements, goal: ReviewKit.goal(cardio: 150),
            now: ReviewKit.now, calendar: ReviewKit.calendar
        )
        let byWeek = ReviewKit.review(
            workouts: workouts, cardio: cardio, measurements: WeeklyReviewWeightTrendTests.measurements,
            goal: ReviewKit.goal(cardio: 150)
        )
        #expect(byNow == byWeek)
        #expect(byNow.week.firstDay == TimeFixtures.key("2026-05-31"))
        #expect(byNow.week.lastDay == TimeFixtures.key("2026-06-06"))
    }

    @Test("the first weekday moves the week")
    func firstWeekday() {
        // Sunday 2026-05-31: with weeks starting on Monday it is the last day of the week before.
        let sunday = TimeFixtures.local(2026, 5, 31, 12)
        let workout = ReviewKit.workout(1, 5, 28, planDay: ScheduleFixtures.lowerB)
        let mondayFirst = WeeklyReview.review(
            plan: ReviewKit.plan, workouts: [workout], exercises: ReviewKit.library, cardio: [], measurements: [],
            goal: nil, now: sunday, calendar: ReviewKit.calendar, firstWeekday: 2
        )
        #expect(mondayFirst.week.firstDay == TimeFixtures.key("2026-05-25"))
        #expect(mondayFirst.workoutsDone == 1)

        let sundayFirst = WeeklyReview.review(
            plan: ReviewKit.plan, workouts: [workout], exercises: ReviewKit.library, cardio: [], measurements: [],
            goal: nil, now: sunday, calendar: ReviewKit.calendar
        )
        #expect(sundayFirst.week.firstDay == TimeFixtures.key("2026-05-31"))
        #expect(sundayFirst.workoutsDone == 0)
    }

    @Test("an empty log gives an empty review without invented numbers")
    func emptyLog() {
        let review = ReviewKit.review(plan: nil)
        #expect(review.week == ReviewKit.week)
        #expect(review.totalWorkingSets == 0)
        #expect(review.trainedMuscleGroups.isEmpty)
        #expect(review.setsPerMuscleGroup.count == MuscleGroup.allCases.count)
        #expect(review.workoutsDone == 0)
        #expect(review.plannedWorkouts == 0)
        #expect(review.cardio == WeeklyCardio(minutes: nil, targetMinutes: nil, entryCount: 0, entriesWithoutMinutes: 0))
        #expect(review.weightTrend.currentAverageKg == nil)
        #expect(review.stalledLifts.isEmpty)
    }

    @Test("the review of a past week is not changed by what was logged afterwards")
    func pastWeekIsStable() {
        let lastWeek = ReviewKit.week.adding(weeks: -1)
        let then: [WorkoutRecord] = [
            ReviewKit.session(1, 5, 12, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(2, 5, 19, SessionKit.chestPress, 40, [12, 12, 12]),
            ReviewKit.session(3, 5, 26, SessionKit.chestPress, 40, [12, 12, 12]),
        ]
        let since: [WorkoutRecord] = [ReviewKit.session(4, 6, 2, SessionKit.chestPress, 45, [12, 12, 12])]
        let cardioThen = [ReviewKit.cardio(1, 5, 26, minutes: 30)]
        let cardioSince = [ReviewKit.cardio(2, 6, 2, minutes: 45)]
        let weightsThen = Array(WeeklyReviewWeightTrendTests.measurements.prefix(6))

        let before = ReviewKit.review(
            week: lastWeek, workouts: then, cardio: cardioThen, measurements: weightsThen,
            now: TimeFixtures.local(2026, 5, 30, 22)
        )
        let after = ReviewKit.review(
            week: lastWeek, workouts: then + since, cardio: cardioThen + cardioSince,
            measurements: WeeklyReviewWeightTrendTests.measurements
        )
        #expect(after == before)
        #expect(after.stalledLifts.count == 1)
        #expect(after.cardio.minutes == 30)
    }

    @Test("the review types can cross concurrency domains")
    func sendable() {
        requireSendable(WeeklyReviewSummary.self)
        requireSendable(MuscleGroupSets.self)
        requireSendable(WeeklyCardio.self)
        requireSendable(StalledLift.self)
    }
}

@Suite("Session: types")
struct SessionTypesTests {
    @Test("the session types can cross concurrency domains")
    func sendable() {
        requireSendable(ExerciseAddition.self)
        requireSendable(ExerciseSwap.self)
        requireSendable(SetCompletion.self)
        requireSendable(SwapCandidate.self)
        requireSendable(FloorExerciseAlternatives.self)
        requireSendable(FinishSummary.self)
        requireSendable(FinishResult.self)
    }
}
