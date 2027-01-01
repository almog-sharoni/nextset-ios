import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// One in-memory store with its own settings and a clock the test sets, and the Today controller on
/// them. Days and weekdays are decided in UTC, whatever the time zone of the machine.
@MainActor
struct TodayWorld {
    /// Sunday 15 March 2026, 09:30 UTC: "Upper A" of the example plan is due.
    static let sunday = Date(timeIntervalSince1970: 1_773_567_000)
    /// Tuesday 17 March 2026, 09:30 UTC: nothing is planned; "Upper B" is next, on Wednesday.
    static let tuesday = Date(timeIntervalSince1970: 1_773_739_800)

    let store: TestStore
    let scratch: ScratchDefaults
    let settings: SharedSettings
    let time: TestClock
    let services: AppServices
    let calendar: Calendar

    /// - Parameters:
    ///   - now: The time the clock shows.
    ///   - history: `true` for six weeks of workouts before `now` (`TestFixtures`), with the example plan.
    ///   - examplePlan: `true` for the seed library and the example plan; ignored with `history`.
    init(now: Date = TodayWorld.sunday, history: Bool = false, examplePlan: Bool = true) throws {
        store = try TestStore()
        scratch = try ScratchDefaults()
        settings = SharedSettings(defaults: scratch.defaults)
        settings.firstWeekday = 1
        time = TestClock(now)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        calendar = utc
        services = AppServices(container: store.container, settings: settings, clock: time.clock)
        if history {
            try TestFixtures.install(in: services.context, now: now, calendar: utc)
        } else if examplePlan {
            _ = try services.seed.install(examplePlan: true)
        }
    }

    var controller: TodayController {
        TodayController(services: services, calendar: calendar)
    }

    func load() throws -> TodayContent {
        try controller.load()
    }

    /// Starts a plan day at the clock's time, logs and ticks every set, and finishes the workout.
    /// - Returns: The finished workout as stored.
    @discardableResult
    func logSession(of planDay: UUID) throws -> WorkoutRecord {
        var workout = try services.workouts.start(planDay: planDay, now: time.date)
        var clock = time.date
        for entry in workout.orderedExercises {
            for set in entry.orderedSets {
                clock = clock.addingTimeInterval(120)
                try services.workouts.updateSet(set.id, in: workout.id, now: clock) { edited in
                    edited.weightKg = edited.weightKg ?? 40
                    edited.reps = edited.reps ?? 8
                    edited.rir = 2
                }
                workout = try services.workouts.markSetDone(set.id, in: workout.id, now: clock).workout
            }
        }
        return try services.workouts.finish(workout.id, now: clock.addingTimeInterval(60)).workout
    }
}

/// The Today screen's content and actions (docs/DESIGN.md 4.1): what is due, the week, starting,
/// "not feeling well", the quick logs and the texts the screen composes.
@MainActor
@Suite("Today")
struct TodayTests {
    // MARK: Modes

    @Test("Without any plan the screen asks to create one; with plans but none active it says so")
    func noPlan() throws {
        let world = try TodayWorld(examplePlan: false)
        defer { world.scratch.remove() }

        var content = try world.load()
        #expect(content.mode == .noPlan)
        #expect(content.plan == nil)
        #expect(content.planCount == 0)
        #expect(content.weekDays.isEmpty)
        #expect(content.previews.isEmpty)
        #expect(content.dueStatus == nil)

        // A plan that is not active: Today never picks one by itself.
        try world.services.plans.createPlan(name: "Mine", activate: false, now: world.time.date)
        content = try world.load()
        #expect(content.mode == .noActivePlan)
        #expect(content.planCount == 1)
    }

    @Test("An active plan without workout days is an empty plan")
    func emptyPlan() throws {
        let world = try TodayWorld(examplePlan: false)
        defer { world.scratch.remove() }
        let plan = try world.services.plans.createPlan(name: "Mine", now: world.time.date)
        #expect(plan.isActive)

        let content = try world.load()
        #expect(content.mode == .emptyPlan)
        #expect(content.weekDays.isEmpty)
        #expect(try world.controller.startTodaysWorkout() == .nothingDue)
    }

    @Test("On the weekday of a plan day its workout is due, with a preview of every exercise")
    func dueDay() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }

        let content = try world.load()
        #expect(content.mode == .due)
        #expect(content.now == TodayWorld.sunday)
        #expect(content.dueStatus?.id == SeedData.PlanID.upperA)
        #expect(content.duePreview?.planDay.name == "Upper A")
        let upperA = try #require(try world.services.plans.planDay(id: SeedData.PlanID.upperA))
        #expect(content.duePreview?.items.count == upperA.items.count)
        // Nothing was logged yet: every exercise is a first time, and nothing was stored to preview.
        #expect(content.duePreview?.items.allSatisfy { $0.lastResult == nil && $0.suggestion?.kind == .firstTime } == true)
        #expect(try world.services.workouts.openWorkout() == nil)
        #expect(try world.services.workouts.history().isEmpty)
        #expect(content.previews.map(\.id) == content.plan?.orderedDays.map(\.id))
    }

    @Test("The week lists the plan days by weekday from the first weekday of the settings, any-day workouts last")
    func weekOrder() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        let plan = try #require(try world.services.plans.activePlan())
        try world.services.plans.addDay(toPlan: plan.id, name: "Any time", weekday: nil, now: world.time.date)
        try world.services.plans.addDay(toPlan: plan.id, name: "Saturday run", weekday: 7, now: world.time.date)

        var content = try world.load()
        #expect(content.weekDays.map(\.planDay.name) == ["Upper A", "Lower A", "Upper B", "Lower B", "Saturday run", "Any time"])
        #expect(content.weekDays.allSatisfy { $0.state == .open })
        #expect(content.weekDays.filter(\.isScheduledToday).map(\.planDay.name) == ["Upper A"])
        #expect(content.weekDays.filter { $0.state == .open }.count == 6)

        // With Monday as the first weekday, Sunday 15 March is the last day of its week.
        world.settings.firstWeekday = 2
        content = try world.load()
        #expect(content.weekDays.map(\.planDay.name) == ["Lower A", "Upper B", "Lower B", "Saturday run", "Upper A", "Any time"])
        #expect(content.mode == .due)
    }

    @Test("A day without a planned workout is a rest day that names the next workout")
    func restDay() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday, history: true)
        defer { world.scratch.remove() }

        let content = try world.load()
        #expect(content.mode == .restDay)
        #expect(content.dueStatus == nil)
        #expect(content.duePreview == nil)
        #expect(content.schedule.next?.planDay.id == SeedData.PlanID.upperB)
        #expect(content.schedule.next?.daysFromToday == 1)
        // Upper A (Sunday) and Lower A (Monday) of this week are in the history.
        #expect(content.weekDays.map(\.state) == [.done, .done, .open, .open])
        #expect(content.weekDays.filter { $0.state == .open }.map(\.id) == [SeedData.PlanID.upperB, SeedData.PlanID.lowerB])
        #expect(try world.controller.startTodaysWorkout() == .nothingDue)
        #expect(try world.services.workouts.openWorkout() == nil)

        let next = try #require(content.schedule.next)
        #expect(TodayText.nextTitle(next, language: .english) == LTR.isolate("Upper B") + " tomorrow")
        #expect(TodayText.nextTitle(next, language: .hebrew).hasSuffix("מחר"))
        var later = next
        later.daysFromToday = 3
        #expect(TodayText.nextTitle(later, language: .english).hasSuffix(" on Wednesday"))
        // Without the invisible marks around the name and the day.
        let hebrew = String(String.UnicodeScalarView(
            TodayText.nextTitle(later, language: .hebrew).unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) }
        ))
        #expect(hebrew == "Upper B ביום רביעי", "Not on day on Wednesday twice")
        #expect(TodayDay(content).state == .rest)
    }

    @Test("After the workout of today is finished the day is done, and the others can still be started")
    func doneToday() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        let finished = try world.logSession(of: SeedData.PlanID.upperA)
        #expect(finished.isDone)
        world.time.advance(by: 2 * 3_600)

        let content = try world.load()
        #expect(content.mode == .doneToday)
        #expect(content.dueStatus == nil)
        #expect(content.status(of: SeedData.PlanID.upperA)?.state == .done)
        #expect(content.weekDays.filter { $0.state == .open }.map(\.id) == [SeedData.PlanID.lowerA, SeedData.PlanID.upperB, SeedData.PlanID.lowerB])
        #expect(content.schedule.next?.planDay.id == SeedData.PlanID.lowerA)
        #expect(try world.controller.startTodaysWorkout() == .nothingDue)
    }

    @Test("An open workout wins: the screen offers to resume it, whatever is planned")
    func resume() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday, history: true)
        defer { world.scratch.remove() }
        let started = try world.controller.start(planDay: SeedData.PlanID.lowerB)

        let content = try world.load()
        #expect(content.mode == .resume)
        #expect(content.openWorkout?.id == started.id)
        #expect(content.status(of: SeedData.PlanID.lowerB)?.state == .inProgress)
        #expect(content.weekDays.filter { $0.state == .open }.map(\.id) == [SeedData.PlanID.upperB])
        #expect(try world.controller.startTodaysWorkout() == .resumed(started.id))

        // A second workout cannot be started while one is open.
        #expect(throws: StoreError.openWorkoutExists(started.id)) {
            try world.controller.start(planDay: SeedData.PlanID.upperB)
        }
        let message = TodayText.message(for: StoreError.openWorkoutExists(started.id), language: .english)
        #expect(message == "Finish the open workout before you start another one.")
    }

    // MARK: Starting

    @Test("Start stores exactly what the preview showed, at the clock's time")
    func startMatchesPreview() throws {
        let world = try TodayWorld(now: TodayWorld.sunday, history: true)
        defer { world.scratch.remove() }
        let preview = try #require(try world.load().duePreview)
        #expect(preview.items.contains { $0.lastResult != nil })

        let outcome = try world.controller.startTodaysWorkout()
        let open = try #require(try world.services.workouts.openWorkout())
        #expect(outcome == .started(open.id))
        #expect(open.planDayID == SeedData.PlanID.upperA)
        #expect(open.startedAt == TodayWorld.sunday)
        #expect(open.notFeelingWell == false)
        #expect(open.orderedExercises.map(\.exerciseID) == preview.items.map(\.exercise.id))
        #expect(open.orderedExercises.map(\.suggestion) == preview.items.map(\.suggestion))
    }

    @Test("\"Not feeling well\" takes the increases out of the previews and is stored on the started workout")
    func notFeelingWell() throws {
        let world = try TodayWorld(now: TodayWorld.sunday, history: true)
        defer { world.scratch.remove() }

        let normal = try #require(try world.load().duePreview)
        let increases = normal.items.filter { $0.suggestion?.isIncrease == true }
        #expect(!increases.isEmpty)
        #expect(try world.load().notFeelingWell == false)

        world.services.isEasyDay = true
        let content = try world.load()
        let careful = try #require(content.duePreview)
        #expect(content.notFeelingWell)
        #expect(content.previews.flatMap(\.items).allSatisfy { $0.suggestion?.isIncrease != true })
        for item in increases {
            let changed = try #require(careful.items.first { $0.id == item.id }?.suggestion)
            #expect(changed.kind == .hold)
            #expect(changed.reason == .notFeelingWell)
            #expect(TodayText.directionName(of: try #require(careful.items.first { $0.id == item.id })) == "hold")
            #expect(TodayText.directionName(of: item) == "increase")
        }

        let started = try world.controller.start(planDay: SeedData.PlanID.upperA)
        #expect(started.notFeelingWell)
        #expect(started.exercises.allSatisfy { $0.suggestion?.isIncrease != true })
    }

    // MARK: Quick logs

    @Test("The weight row goes away once a weight is logged today, and comes back the next day")
    func weighInToday() throws {
        let world = try TodayWorld(now: TodayWorld.sunday, history: true)
        defer { world.scratch.remove() }
        // The fixture logs weights on earlier days only.
        #expect(try world.load().hasWeighInToday == false)

        try world.services.body.logWeight(80, now: world.time.date)
        #expect(try world.load().hasWeighInToday)

        world.time.advance(by: 86_400)
        #expect(try world.load().hasWeighInToday == false)
    }

    @Test("Cardio logged on its own shows on the day it was done, and a delete can be undone")
    func cardioToday() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday, history: true)
        defer { world.scratch.remove() }
        #expect(try world.load().cardioToday.isEmpty)

        let cardio = world.services.workouts
        let entry = try cardio.addCardio(
            toWorkout: nil, type: CardioType.treadmill.rawValue, date: world.time.date, minutes: 30, speedKmh: 5.5,
            now: world.time.date
        )
        #expect(entry.workoutID == nil)
        #expect(entry.type == CardioType.treadmill.rawValue)
        #expect(entry.date == TodayWorld.tuesday)
        #expect(entry.minutes == 30)
        #expect(entry.speedKmh == 5.5)
        #expect(entry.inclinePercent == nil)
        #expect(try world.load().cardioToday == [entry])
        #expect(TodayText.cardioRow(entry, language: .english) == "Treadmill, 30 minutes")

        // Cardio dated yesterday is not today's.
        let yesterday = TodayWorld.tuesday.addingTimeInterval(-86_400)
        try cardio.addCardio(toWorkout: nil, type: CardioType.walk.rawValue, date: yesterday, now: world.time.date)
        #expect(try world.load().cardioToday.map(\.id) == [entry.id])

        try world.services.workouts.removeCardio(entry.id, now: world.time.date, undo: world.services.undo)
        #expect(try world.load().cardioToday.isEmpty)
        #expect(world.services.undo.canUndo)
    }

    @Test("Cardio without figures is stored without them, and only its kind is shown")
    func cardioWithoutFigures() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday)
        defer { world.scratch.remove() }
        let unknown = try world.services.workouts.addCardio(
            toWorkout: nil, type: CardioType.swim.rawValue, date: world.time.date, now: world.time.date
        )
        #expect(unknown.minutes == nil && unknown.speedKmh == nil && unknown.inclinePercent == nil)
        // Nothing was recorded but the kind: no time is made up.
        #expect(TodayText.cardioRow(unknown, language: .english) == CardioType.swim.displayName(in: .english))
    }

    // MARK: Texts

    @Test("The date header is the weekday and the date, in English and in Hebrew")
    func dateTitle() throws {
        let world = try TodayWorld(now: TodayWorld.sunday, examplePlan: false)
        defer { world.scratch.remove() }
        let english = TodayText.dateTitle(TodayWorld.sunday, calendar: world.calendar, language: .english)
        #expect(english.contains("Sunday"))
        #expect(english.contains("March"))
        #expect(english.contains("15"))
        #expect(!english.contains("2026"))
        let hebrew = TodayText.dateTitle(TodayWorld.sunday, calendar: world.calendar, language: .hebrew)
        #expect(hebrew.contains("ראשון"))
        #expect(hebrew.contains("מרץ"))
        #expect(hebrew.contains("15"))
    }

    @Test("A day of the week reads its note, and says when it is not done")
    func weekTexts() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        let content = try world.load()
        let items = content.weekDays.enumerated().map { index, status in
            TodayText.weekItem(
                status, index: index, today: content.schedule.today, since: content.firstWorkoutDay, language: .english
            )
        }
        #expect(items.map(\.note) == ["Today", "Mon", "Wed", "Thu"])
        #expect(items[0].spoken == "Upper A, Sunday, Today, not done")
        #expect(items[0].identifier == "today.week.0.open")

        // Tuesday, nothing ever logged: no day is "not done yet".
        world.time.advance(by: 2 * 86_400)
        let later = try world.load()
        #expect(later.firstWorkoutDay == nil)
        func note(since: DayKey?) -> String {
            TodayText.weekItem(
                later.weekDays[0], index: 0, today: later.schedule.today, since: since, language: .english
            ).note
        }
        #expect(note(since: nil) == "Sun")
        let sunday = DayKey(TodayWorld.sunday, calendar: world.calendar)
        #expect(note(since: sunday.adding(days: 1)) == "Sun", "Planned before the first workout")
        #expect(note(since: sunday) == "Not done yet", "Planned on the day of the first workout")
        #expect(note(since: sunday.adding(days: -7)) == "Not done yet", "Planned after it")
    }

    // MARK: Before the first workout

    @Test("Before the first finished workout a rest day offers the next workout, on the screen and to Start")
    func firstWorkoutOnAnyDay() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday)
        defer { world.scratch.remove() }

        let content = try world.load()
        #expect(content.mode == .due)
        #expect(content.dueStatus?.id == SeedData.PlanID.upperB)
        #expect(content.duePreview?.planDay.name == "Upper B")
        #expect(TodayDay(content).state == .due)
        guard case let .started(id) = try world.controller.startTodaysWorkout() else {
            Issue.record("Start starts the offered workout")
            return
        }
        let open = try #require(try world.services.workouts.openWorkout())
        #expect(open.id == id)
        #expect(open.planDayID == SeedData.PlanID.upperB)
        // The open workout wins.
        #expect(try world.load().mode == .resume)
    }

    @Test("After the first finished workout a rest day is a rest day again")
    func restDayAfterTheFirstWorkout() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        try world.logSession(of: SeedData.PlanID.upperA)
        world.time.advance(by: 2 * 86_400)

        let content = try world.load()
        #expect(content.mode == .restDay)
        #expect(content.dueStatus == nil)
        #expect(content.firstWorkoutDay == DayKey(TodayWorld.sunday, calendar: world.calendar))
    }

    @Test("A plan without any exercises offers nothing, trained or not")
    func planWithoutExercises() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday, examplePlan: false)
        defer { world.scratch.remove() }
        let plan = try world.services.plans.createPlan(name: "Mine", now: world.time.date)
        try world.services.plans.addDay(toPlan: plan.id, name: "Workout 1", weekday: 5, now: world.time.date)

        let content = try world.load()
        #expect(content.mode == .restDay)
        #expect(content.dueStatus == nil)
        #expect(try world.controller.startTodaysWorkout() == .nothingDue)
    }

    @Test("The list of a workout shows today and last time, and nothing made up without history")
    func listTexts() {
        let first = TodayText.listLines(
            weightKg: nil, reps: 8, lastWeightKg: nil, lastReps: nil, hasLast: false, perHand: false,
            unit: .kg, language: .english
        )
        #expect(first.count == 2)
        #expect(first[1] == "Not done yet")

        let heavier = TodayText.listLines(
            weightKg: 42.5, reps: 10, lastWeightKg: 40, lastReps: 12, hasLast: true, perHand: false,
            unit: .kg, language: .english
        )
        #expect(heavier.count == 2)
        #expect(heavier[0].hasPrefix("Today ") && heavier[0].contains("42.5"))
        #expect(heavier[1].hasPrefix("Last time ") && heavier[1].contains("40"))

        let same = TodayText.listLines(
            weightKg: 45, reps: 11, lastWeightKg: 45, lastReps: 11, hasLast: true, perHand: true,
            unit: .kg, language: .english
        )
        #expect(same.count == 1)
        #expect(same[0].hasSuffix("each hand, as last time"))
    }

    @Test("The sentences under the headline count in words and numbers, in both languages")
    func sentences() {
        #expect(TodayText.daySentence(exercises: 7, minutes: 50, language: .english) == "7 exercises, about 50 minutes")
        #expect(TodayText.daySentence(exercises: 1, minutes: nil, language: .english) == "1 exercise")
        #expect(TodayText.openSentence(done: 5, all: 17, minutes: 14, language: .english) == "5 of 17 sets, 14 minutes in")
        #expect(TodayText.openSentence(done: 0, all: 17, minutes: nil, language: .english) == "0 of 17 sets")
        #expect(TodayText.weekSentence(done: 2, all: 4, language: .english) == "Two workouts done, two to go.")
        let hebrew = TodayText.weekSentence(done: 2, all: 4, language: .hebrew)
        #expect(hebrew.hasPrefix("\u{200F}"), "The sentence runs from the right")
        #expect(hebrew.filter { !"\u{200F}\u{2068}\u{2069}".contains($0) } == "שני אימונים בוצעו, עוד שניים.")
        #expect(TodayText.weekSentence(done: 0, all: 4, language: .english) == "Four workouts this week.")
        let none = TodayText.weekSentence(done: 0, all: 4, language: .hebrew)
        #expect(none.filter { !"\u{200F}\u{2068}\u{2069}".contains($0) } == "ארבעה אימונים השבוע.")
        #expect(TodayText.weekDoneSentence(count: 4, language: .english) == "Four workouts. Well earned rest.")
        #expect(TodayText.weekDoneSentence(count: 4, language: .hebrew) == "ארבעה אימונים. מגיעה מנוחה.")
    }

    @Test("The news line of a due workout: first workout, an easy day, a weight that goes up")
    func news() throws {
        let fresh = try TodayWorld(now: TodayWorld.sunday)
        defer { fresh.scratch.remove() }
        #expect(TodayDay(try fresh.load()).state == .due)
        #expect(TodayDay(try fresh.load()).news == .firstWorkout)

        let world = try TodayWorld(now: TodayWorld.sunday, history: true)
        defer { world.scratch.remove() }
        if case .increase = TodayDay(try world.load()).news {} else {
            #expect(try world.load().duePreview?.items.contains { $0.suggestion?.isIncrease == true } == false)
        }
        world.services.isEasyDay = true
        #expect(TodayDay(try world.load()).news == .easy)
        // Over at midnight: a workout started on another day is a normal one.
        world.time.advance(by: 86_400)
        #expect(try world.load().notFeelingWell == false)
    }

    @Test("Working sets of the open workout are counted, warm-ups not")
    func openWorkoutCounts() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        var workout = try world.controller.start(planDay: SeedData.PlanID.upperA)
        let before = TodayDay(try world.load()).openSets
        #expect(before.done == 0)
        #expect(before.all > 0)

        let set = try #require(workout.orderedExercises.first?.orderedSets.first { $0.type != .warmup })
        try world.services.workouts.updateSet(set.id, in: workout.id, now: world.time.date) { edited in
            edited.weightKg = 40
            edited.reps = 10
        }
        workout = try world.services.workouts.markSetDone(set.id, in: workout.id, now: world.time.date).workout
        let content = try world.load()
        #expect(TodayDay(content).state == .open)
        #expect(TodayDay(content).openSets.done == 1)
        #expect(TodayDay(content).nextOfOpenWorkout?.number == 2)
    }

    @Test("The dot on the gear: a copy older than 30 days, or none since the first workout long ago")
    func backupDot() throws {
        let world = try TodayWorld(now: TodayWorld.sunday, history: true)
        defer { world.scratch.remove() }
        let content = try world.load()
        let now = TodayWorld.sunday
        #expect(content.isBackupOverdue(lastExport: nil, calendar: world.calendar))
        #expect(!content.isBackupOverdue(lastExport: now.addingTimeInterval(-86_400), calendar: world.calendar))
        #expect(content.isBackupOverdue(lastExport: now.addingTimeInterval(-40 * 86_400), calendar: world.calendar))
    }

    @Test("A new user sees no dot on the gear: not without a workout, not in the first 30 days")
    func noBackupDotForNewUsers() throws {
        let empty = try TodayWorld(now: TodayWorld.sunday)
        defer { empty.scratch.remove() }
        #expect(try !empty.load().isBackupOverdue(lastExport: nil, calendar: empty.calendar))

        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        let workout = try world.controller.start(planDay: SeedData.PlanID.upperA)
        _ = try world.services.workouts.finish(workout.id, now: world.time.date)
        #expect(try !world.load().isBackupOverdue(lastExport: nil, calendar: world.calendar))
        world.time.advance(by: 20 * 86_400)
        #expect(try !world.load().isBackupOverdue(lastExport: nil, calendar: world.calendar))
        world.time.advance(by: 20 * 86_400)
        #expect(try world.load().isBackupOverdue(lastExport: nil, calendar: world.calendar))
    }
}
