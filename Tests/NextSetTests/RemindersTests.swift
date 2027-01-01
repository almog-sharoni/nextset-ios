import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// The reminders of the app: what the controller hands to the notification centre (here one that only
/// remembers). Which day gets which reminder is tested in LiftCore (`ReminderScheduleTests`).
@MainActor
@Suite("Reminders")
struct RemindersTests {
    /// Sunday, 15 March 2026, 9:00: "Upper A" is due.
    static let now: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 3
        components.day = 15
        components.hour = 9
        return Calendar(identifier: .gregorian).date(from: components)!
    }()

    @MainActor
    struct World {
        let services: AppServices
        let center: MemoryReminderCenter
        let settings: SharedSettings
        let suite: String

        var reminders: ReminderController { services.reminders }

        init(answer: RestTimerNotificationPermission = .allowed) throws {
            let suite = "NextSet.tests.reminders.\(UUID().uuidString)"
            let settings = SharedSettings(defaults: try #require(UserDefaults(suiteName: suite)))
            let center = MemoryReminderCenter(answer: answer)
            services = AppServices(
                container: try TestStore().container, settings: settings, clock: .fixed(RemindersTests.now),
                reminderCenter: center
            )
            try services.seed.install(examplePlan: true)
            self.center = center
            self.settings = settings
            self.suite = suite
        }

        /// Turns both on and waits until the centre has them.
        func turnOn() async {
            reminders.setTrainingOn(true, services: services)
            reminders.setWeighInOn(true, services: services)
            // The question is asked in a task of its own.
            for _ in 0..<100 where center.pending.isEmpty && center.answer == .allowed {
                await Task.yield()
                await reminders.settle()
            }
            await refresh()
        }

        func refresh() async {
            reminders.refresh(services)
            await reminders.settle()
        }

        var pending: [String] { center.pending.keys.sorted() }

        func pendingDays(_ kind: ReminderKind) -> [Int] {
            pending.filter { PlannedReminder.kind(ofIdentifier: $0) == kind }
                .compactMap { PlannedReminder.day(ofIdentifier: $0)?.day }
        }
    }

    @Test("Off at first: nothing is pending and nothing is asked")
    func offAtFirst() async throws {
        let world = try World()
        await world.refresh()
        #expect(!world.reminders.isAnyOn)
        #expect(world.pending.isEmpty)
        #expect(world.center.questions == 0)
    }

    @Test("The first switch asks once; fourteen days are planned, with 17:00 without history")
    func turningOn() async throws {
        let world = try World()
        await world.turnOn()
        #expect(world.center.questions == 1)
        #expect(world.reminders.choices.trainingMinutes == 17 * 60)
        #expect(world.pendingDays(.training) == [15, 16, 18, 19, 22, 23, 25, 26])
        #expect(world.pendingDays(.weighIn) == [17, 20, 24, 27])
        let first = try #require(world.center.pending["reminder.training.2026-03-15"])
        #expect(first.hour == 17 && first.minute == 0)
        #expect(first.title.contains("Upper A"))
    }

    @Test("Turning both off removes them and leaves the rest timer's notification")
    func turningOff() async throws {
        let world = try World()
        world.center.others = ["nextset.restTimer.end"]
        await world.turnOn()
        world.reminders.setTrainingOn(false, services: world.services)
        world.reminders.setWeighInOn(false, services: world.services)
        await world.reminders.settle()
        #expect(world.pending.isEmpty)
        #expect(world.center.others == ["nextset.restTimer.end"])
    }

    @Test("Refused: the choice stays, nothing is pending; allowed in iPhone Settings, they come")
    func refused() async throws {
        let world = try World(answer: .denied)
        await world.turnOn()
        #expect(world.reminders.choices.trainingOn)
        #expect(world.reminders.permission == .denied)
        #expect(world.pending.isEmpty)

        world.center.setPermission(.allowed)
        await world.refresh()
        #expect(world.reminders.permission == .allowed)
        #expect(!world.pending.isEmpty)

        world.center.setPermission(.denied)
        await world.refresh()
        #expect(world.pending.isEmpty)
    }

    @Test("A started workout takes today's reminder away, a discarded one brings it back")
    func started() async throws {
        let world = try World()
        await world.turnOn()
        world.center.delivered = ["reminder.training.2026-03-15", "reminder.weighIn.2026-03-13", "nextset.restTimer.end"]
        let workout = try world.services.workouts.start(planDay: SeedData.PlanID.upperA, now: RemindersTests.now)
        await world.refresh()
        #expect(world.pendingDays(.training).first == 16)
        #expect(world.center.delivered == ["nextset.restTimer.end"])
        try world.services.workouts.discard(workout.id, now: RemindersTests.now)
        await world.refresh()
        #expect(world.pendingDays(.training).first == 15)
    }

    @Test("A weigh-in takes the reminder of its day away")
    func weighed() async throws {
        let world = try World()
        await world.turnOn()
        let tuesday = RemindersTests.now.addingTimeInterval(2 * 86_400)
        try world.services.body.logWeight(80, date: tuesday)
        await world.refresh()
        #expect(world.pendingDays(.weighIn) == [20, 24, 27])
    }

    @Test("A changed plan day moves the reminders; without fixed days there are none")
    func planChanges() async throws {
        let world = try World()
        await world.turnOn()
        try world.services.plans.setWeekday(3, ofDay: SeedData.PlanID.upperA, now: RemindersTests.now)
        await world.refresh()
        #expect(world.pendingDays(.training).prefix(2) == [16, 17])

        let plan = try #require(try world.services.plans.activePlan())
        for day in plan.days {
            try world.services.plans.setWeekday(nil, ofDay: day.id, now: RemindersTests.now)
        }
        await world.refresh()
        #expect(!world.reminders.hasFixedDays)
        #expect(world.pendingDays(.training).isEmpty)
    }

    @Test("Times and days are kept, also for the next launch, and the last day stays chosen")
    func choicesAreKept() async throws {
        let world = try World()
        await world.turnOn()
        world.reminders.setTrainingMinutes(18 * 60 + 15, services: world.services)
        world.reminders.setWeighInMinutes(6 * 60 + 30, services: world.services)
        world.reminders.toggleWeighInWeekday(3, services: world.services)
        world.reminders.toggleWeighInWeekday(6, services: world.services)
        await world.reminders.settle()
        #expect(world.center.pending["reminder.training.2026-03-15"]?.minute == 15)
        #expect(world.pendingDays(.weighIn) == [20, 27])

        let again = ReminderController(settings: world.settings, center: world.center)
        #expect(again.choices == world.reminders.choices)
        #expect(again.choices.weighInWeekdays == [6])
        // On this iPhone only: not part of a backup.
        #expect(!world.settings.snapshot().keys.contains { $0.hasPrefix("reminders.") })
    }

    @Test("The words in English and Hebrew")
    func words() async throws {
        let world = try World()
        await world.turnOn()
        let training = try #require(world.reminders.planned.first { $0.kind == .training })
        let weighIn = try #require(world.reminders.planned.first { $0.kind == .weighIn })
        let sets = try #require(training.planDay).items.count

        let english = ReminderText.words(for: training, history: [], now: RemindersTests.now, language: .english)
        #expect(english.title == "Upper A today")
        #expect(english.body.hasPrefix("\(sets) exercises, about "))
        let hebrew = ReminderText.words(for: training, history: [], now: RemindersTests.now, language: .hebrew)
        #expect(hebrew.title == "היום: \u{2068}Upper A\u{2069}")

        var lighter = training
        lighter.isDeload = true
        #expect(ReminderText.words(for: lighter, history: [], now: RemindersTests.now, language: .english).body
            .hasSuffix(", a lighter week"))

        let weighInWords = ReminderText.words(for: weighIn, history: [], now: RemindersTests.now, language: .english)
        #expect(weighInWords.title == "Weigh-in")
        #expect(weighInWords.body == "Before breakfast is easiest to compare.")
        #expect(ReminderText.words(for: weighIn, history: [], now: RemindersTests.now, language: .hebrew).title == "שקילה")
    }

    @Test("A tap leads to Today, or to the weigh-in on Today")
    func taps() {
        let handler = ReminderTapHandler()
        handler.take("nextset.restTimer.end")
        #expect(handler.tapped == nil)
        handler.take("reminder.weighIn.2026-03-17")
        #expect(handler.tapped == .weighIn)
        #expect(ReminderTapHandler.link(for: .weighIn) == .weighIn)
        #expect(ReminderTapHandler.link(for: .training) == .tab(.today))
    }

    @Test("A tap minimises an open workout, also before the shell has found it")
    func tapWithAnOpenWorkoutAtAColdStart() async throws {
        let world = try World()
        let workout = try world.services.workouts.start(planDay: SeedData.PlanID.upperA, now: RemindersTests.now)
        let coordinator = ActiveWorkoutCoordinator()
        let router = AppRouter()
        #expect(ReminderTap.open(.weighIn, coordinator: coordinator, router: router, finder: world.services.workouts))
        #expect(coordinator.isMinimised)
        #expect(coordinator.openWorkoutID == workout.id)
        #expect(router.pendingLink == .weighIn)
        // The shell looks for the open workout afterwards and must not bring it back in front.
        coordinator.restoreOpenWorkout(using: world.services.workouts)
        #expect(coordinator.isMinimised)
    }

    @Test("A tap waits until the workout screen has left")
    func tapWaitsForTheCover() async throws {
        let world = try World()
        let workout = try world.services.workouts.start(planDay: SeedData.PlanID.upperA, now: RemindersTests.now)
        let coordinator = ActiveWorkoutCoordinator()
        let router = AppRouter()
        coordinator.open(workoutID: workout.id)
        coordinator.coverAppeared()
        #expect(!ReminderTap.open(.weighIn, coordinator: coordinator, router: router, finder: world.services.workouts))
        #expect(!coordinator.isPresented)
        #expect(router.pendingLink == nil)
        coordinator.coverDismissed()
        #expect(ReminderTap.open(.weighIn, coordinator: coordinator, router: router, finder: world.services.workouts))
        #expect(router.pendingLink == .weighIn)
    }

    @Test("A tap while the end of a finished workout shows leaves no open workout behind")
    func tapOnTheFinishScreen() async throws {
        let world = try World()
        let workout = try world.services.workouts.start(planDay: SeedData.PlanID.upperA, now: RemindersTests.now)
        let coordinator = ActiveWorkoutCoordinator()
        coordinator.open(workoutID: workout.id)
        coordinator.coverAppeared()
        let set = try #require(workout.exercises.first?.sets.first)
        try world.services.workouts.logSet(set.id, in: workout.id, rest: nil, now: RemindersTests.now)
        _ = try world.services.workouts.finish(workout.id, now: RemindersTests.now)
        let router = AppRouter()
        _ = ReminderTap.open(.training, coordinator: coordinator, router: router, finder: world.services.workouts)
        #expect(!coordinator.isMinimised)
        #expect(!coordinator.hasOpenWorkout)
    }

    @Test("Every change the reminders depend on asks for a new plan")
    func replanningTriggers() async throws {
        let world = try World()
        let services = world.services
        var last = ReminderToken(services: services, settings: world.settings, openWorkoutID: nil)
        func expectChange(_ what: Comment, openWorkoutID: UUID? = nil) {
            let token = ReminderToken(services: services, settings: world.settings, openWorkoutID: openWorkoutID)
            #expect(token != last, what)
            last = token
        }
        world.settings.languageCode = "he"
        expectChange("language")
        world.settings.firstWeekday = 2
        expectChange("first day of the week")
        try services.plans.setWeekday(3, ofDay: SeedData.PlanID.upperA, now: RemindersTests.now)
        expectChange("plan")
        try services.body.logWeight(80, date: RemindersTests.now)
        expectChange("weigh-in")
        // A backup from another iPhone brings a weigh-in this one does not have.
        let other = try World()
        try other.services.body.logWeight(79, date: RemindersTests.now.addingTimeInterval(-3 * 86_400))
        _ = try services.backup.restore(try other.services.backup.exportDocument(now: RemindersTests.now))
        expectChange("restored backup")
    }

    @Test("A reminder set for the evening does not speak of the morning")
    func eveningWeighIn() async throws {
        let world = try World()
        await world.turnOn()
        world.reminders.setWeighInMinutes(20 * 60, services: world.services)
        await world.reminders.settle()
        let weighIn = try #require(world.reminders.planned.first { $0.kind == .weighIn })
        #expect(ReminderText.words(for: weighIn, history: [], now: RemindersTests.now, language: .english).body
            == "The same time each day is easiest to compare.")
    }

    @Test("-uiTestingReminders needs a known value and -uiTesting", arguments: [
        (["-uiTesting", "-uiTestingReminders", "system"], LaunchOptions.ReminderAlerts.system as LaunchOptions.ReminderAlerts?),
        (["-uiTesting", "-uiTestingReminders", "soon"], .soon),
        (["-uiTesting", "-uiTestingReminders", "denied"], .denied),
        (["-uiTesting", "-uiTestingReminders", "loud"], nil),
        (["-uiTestingReminders", "system"], nil),
    ])
    func launchArgument(arguments: [String], expected: LaunchOptions.ReminderAlerts?) {
        #expect(LaunchOptions(arguments: arguments, environment: [:]).reminderAlerts == expected)
    }
}
