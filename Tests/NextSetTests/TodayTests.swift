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
        #expect(content.startable.count == 6)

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
        #expect(content.startable.map(\.id) == [SeedData.PlanID.upperB, SeedData.PlanID.lowerB])
        #expect(try world.controller.startTodaysWorkout() == .nothingDue)
        #expect(try world.services.workouts.openWorkout() == nil)

        let next = try #require(content.schedule.next)
        #expect(TodayText.when(next, language: .english) == "Tomorrow")
        #expect(TodayText.when(next, language: .hebrew) == "מחר")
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
        #expect(content.startable.map(\.id) == [SeedData.PlanID.lowerA, SeedData.PlanID.upperB, SeedData.PlanID.lowerB])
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
        #expect(content.startable.map(\.id) == [SeedData.PlanID.upperB])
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

        world.settings.notFeelingWell = true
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

    @Test("More than the recommended number of increases is found once per workout")
    func increaseNotice() throws {
        let world = try TodayWorld(now: TodayWorld.tuesday, history: true)
        defer { world.scratch.remove() }
        let content = try world.load()

        for preview in content.previews {
            let increases = preview.items.filter { $0.suggestion?.isIncrease == true }.count
            let notice = TodayContent.increaseBeyondRecommendation(in: preview)
            #expect((notice != nil) == (increases > ProgressionEngine.recommendedMaxIncreases))
            if let notice {
                #expect(SuggestionPresenter.increaseNotice(for: notice, language: .english) == "More than 2 increases in this workout")
            }
        }
        // The fixture has such a workout, so the notice is on screen in the UI tests.
        #expect(content.previews.contains { TodayContent.increaseBeyondRecommendation(in: $0) != nil })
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

        let entry = try TodayCardioSheet.log(
            type: .treadmill,
            minutes: "30",
            speed: "5,5",
            incline: "",
            date: nil,
            now: world.time.date,
            in: world.services.workouts
        )
        #expect(entry.workoutID == nil)
        #expect(entry.type == CardioType.treadmill.rawValue)
        #expect(entry.date == TodayWorld.tuesday)
        #expect(entry.minutes == 30)
        #expect(entry.speedKmh == 5.5)
        #expect(entry.inclinePercent == nil)
        #expect(try world.load().cardioToday == [entry])
        #expect(TodayText.cardioValues(of: entry, language: .english).contains("5.5 km/h"))
        #expect(!TodayText.cardioValues(of: entry, language: .english).contains("%"))

        // Cardio dated yesterday is not today's.
        let yesterday = TodayWorld.tuesday.addingTimeInterval(-86_400)
        try TodayCardioSheet.log(
            type: .walk, minutes: "", speed: "", incline: "", date: yesterday,
            now: world.time.date, in: world.services.workouts
        )
        #expect(try world.load().cardioToday.map(\.id) == [entry.id])

        try world.services.workouts.removeCardio(entry.id, now: world.time.date, undo: world.services.undo)
        #expect(try world.load().cardioToday.isEmpty)
        #expect(world.services.undo.canUndo)
    }

    @Test("The cardio sheet stores an empty field as unknown and refuses text that is not a number")
    func cardioInput() throws {
        #expect(TodayCardioSheet.input("") == .empty)
        #expect(TodayCardioSheet.input("   ") == .empty)
        #expect(TodayCardioSheet.input("0") == .value(0))
        #expect(TodayCardioSheet.input("12.5") == .value(12.5))
        #expect(TodayCardioSheet.input("12,5") == .value(12.5))
        #expect(TodayCardioSheet.input("-3") == .invalid)
        #expect(TodayCardioSheet.input("abc") == .invalid)
        #expect(TodayCardioSheet.isValid(minutes: "", speed: "", incline: ""))
        #expect(TodayCardioSheet.isValid(minutes: "45", speed: "6", incline: "1.5"))
        #expect(!TodayCardioSheet.isValid(minutes: "45", speed: "fast", incline: ""))

        let world = try TodayWorld(now: TodayWorld.tuesday)
        defer { world.scratch.remove() }
        #expect(throws: StoreError.invalidValue(field: "speedKmh")) {
            try TodayCardioSheet.log(
                type: .bike, minutes: "20", speed: "fast", incline: "", date: nil,
                now: world.time.date, in: world.services.workouts
            )
        }
        #expect(try world.services.workouts.standaloneCardio().isEmpty)

        let unknown = try TodayCardioSheet.log(
            type: .swim, minutes: "", speed: "", incline: "", date: nil,
            now: world.time.date, in: world.services.workouts
        )
        #expect(unknown.minutes == nil && unknown.speedKmh == nil && unknown.inclinePercent == nil)
        #expect(TodayText.cardioValues(of: unknown, language: .english) == Formatting.blank)

        let invalid = TodayCardioSheet.message(for: StoreError.invalidValue(field: "minutes"), language: .english)
        #expect(invalid == "Enter numbers of zero or more, or leave the field empty.")
        let hebrew = TodayCardioSheet.message(for: StoreError.storage("disk"), language: .hebrew)
        #expect(hebrew.contains("האירובי לא נשמר"))
        #expect(hebrew.contains("disk"))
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

    @Test("A plan day reads its weekday or \"Any day\", and its state in a word with a symbol")
    func dayTexts() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        let plan = try #require(try world.services.plans.activePlan())
        let anyDay = try world.services.plans.addDay(toPlan: plan.id, name: "Any time", weekday: nil, now: world.time.date)
        let upperA = try #require(try world.services.plans.planDay(id: SeedData.PlanID.upperA))

        #expect(TodayText.weekday(of: upperA, style: .full, language: .english) == "Sunday")
        #expect(TodayText.weekday(of: upperA, style: .short, language: .english) == "Sun")
        #expect(TodayText.weekday(of: anyDay, style: .short, language: .english) == "Any day")
        #expect(TodayText.weekday(of: anyDay, style: .full, language: .hebrew) == "כל יום")

        #expect(PlanDayState.allCases.map { TodayText.stateName($0, language: .english) } == ["Open", "In progress", "Completed"])
        #expect(PlanDayState.allCases.map { TodayText.stateName($0, language: .hebrew) } == ["פתוח", "בתהליך", "בוצע"])
        #expect(Set(PlanDayState.allCases.map(TodayText.stateSymbol)).count == PlanDayState.allCases.count)

        let status = try #require(try world.load().status(of: SeedData.PlanID.upperA))
        #expect(TodayText.spokenDay(status, language: .english) == "Upper A, Sunday, Today, Open")
        let later = try #require(try world.load().status(of: SeedData.PlanID.lowerA))
        #expect(TodayText.spokenDay(later, language: .english) == "Lower A, Monday, Open")
    }

    @Test("An exercise row shows the last result with its date, or nothing invented when there is none")
    func exerciseTexts() throws {
        let world = try TodayWorld(now: TodayWorld.sunday, history: true)
        defer { world.scratch.remove() }
        let preview = try #require(try world.load().duePreview)
        let item = try #require(preview.items.first { $0.lastResult != nil })

        let line = try #require(TodayText.lastLine(for: item, unit: .kg, now: TodayWorld.sunday, calendar: world.calendar, language: .english))
        #expect(line.hasPrefix("Last time: "))
        #expect(line.contains("kg"))
        #expect(line.contains(TodayText.separator))
        let pounds = try #require(TodayText.lastLine(for: item, unit: .lb, now: TodayWorld.sunday, calendar: world.calendar, language: .english))
        #expect(pounds.contains("lb"))
        #expect(!pounds.contains("kg"))
        let hebrew = try #require(TodayText.lastLine(for: item, unit: .kg, now: TodayWorld.sunday, calendar: world.calendar, language: .hebrew))
        #expect(hebrew.hasPrefix("בפעם הקודמת: "))

        let spoken = TodayText.spoken(for: item, unit: .kg, now: TodayWorld.sunday, calendar: world.calendar, language: .english)
        #expect(spoken.contains("Last time"))
        #expect(spoken.contains("kilograms"))

        // No history: the suggestion's reason says so, and no "last time" line is made up.
        let fresh = try TodayWorld(now: TodayWorld.sunday)
        defer { fresh.scratch.remove() }
        let first = try #require(try fresh.load().duePreview?.items.first)
        #expect(TodayText.lastLine(for: first, unit: .kg, now: TodayWorld.sunday, calendar: fresh.calendar, language: .english) == nil)
        #expect(TodayText.directionName(of: first) == "firstTime")
        #expect(SuggestionPresenter.reason(for: try #require(first.suggestion), language: .english) == "No history yet · start light")
        #expect(TodayText.spoken(for: first, unit: .kg, now: TodayWorld.sunday, calendar: fresh.calendar, language: .english).contains("First time"))
    }

    @Test("The open workout reads how far it is and when it was started")
    func openWorkoutTexts() throws {
        let world = try TodayWorld(now: TodayWorld.sunday)
        defer { world.scratch.remove() }
        var workout = try world.controller.start(planDay: SeedData.PlanID.upperA)
        let all = TodayContent.setCount(of: workout)
        #expect(all > 0)
        #expect(TodayText.progress(of: workout, language: .english) == "0 of \(all) sets done")

        let set = try #require(workout.orderedExercises.first?.orderedSets.first)
        try world.services.workouts.updateSet(set.id, in: workout.id, now: world.time.date) { edited in
            edited.weightKg = 40
            edited.reps = 10
            edited.rir = 2
        }
        workout = try world.services.workouts.markSetDone(set.id, in: workout.id, now: world.time.date).workout
        #expect(TodayText.progress(of: workout, language: .english) == "1 of \(all) sets done")
        #expect(TodayText.progress(of: workout, language: .hebrew).contains("מתוך"))

        let sameDay = TodayText.started(workout, now: TodayWorld.sunday.addingTimeInterval(1_800), calendar: world.calendar, language: .english)
        #expect(sameDay.hasPrefix("Started at "))
        #expect(sameDay.contains("9:30"))
        let nextDay = TodayText.started(workout, now: TodayWorld.sunday.addingTimeInterval(86_400), calendar: world.calendar, language: .english)
        #expect(nextDay.hasPrefix("Yesterday" + TodayText.separator))
    }

    @Test("Speed and incline are written left to right with their units")
    func cardioTexts() {
        #expect(TodayText.speedText(5) == LTR.isolate("5 km/h"))
        #expect(TodayText.speedText(5.55) == LTR.isolate("5.6 km/h"))
        #expect(TodayText.inclineText(6) == LTR.isolate("6%"))
        #expect(TodayText.inclineText(1.5) == LTR.isolate("1.5%"))
    }
}
