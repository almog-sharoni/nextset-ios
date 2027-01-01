import Foundation
import LiftData
import Testing
@testable import NextSet

/// The language, the sound and the length of a rest, changed while it runs: what is waiting outside the app has
/// the new words, the new time and the chosen sound.
@MainActor
@Suite("Language and sound during a rest")
struct LanguageAndSoundTests {
    @Test("The pending notification and the Live Activity follow both")
    func notification() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        try await AppLanguage.$store.withValue(AppLanguage.Store()) {
            let controller = try #require(world.controller)
            controller.start(seconds: 90, exerciseName: "Chest Press")
            await controller.settle()
            let before = try #require(world.notifier.pending)
            #expect(before.sound == .standard)
            #expect(RestTimerSystemNotifier.words(for: before).title == "Rest over")

            world.settings.restSound = .iron
            controller.alertSettingsDidChange()
            AppLanguage.choose(.hebrew, settings: world.settings, defaults: world.scratch.defaults)
            controller.languageDidChange()
            await controller.settle()

            let pending = try #require(world.notifier.pending)
            #expect(pending.sound == .iron)
            #expect(RestTimerSystemNotifier.soundName(for: pending.sound) == "RestSoundIron.wav")
            let title = RestTimerSystemNotifier.words(for: pending).title
            #expect(title != "Rest over")
            #expect(title == String(localized: "Rest over", bundle: AppLanguage.bundle(for: "he")))
            #expect(world.activity.onScreen?.language == "he")
        }
    }

    @Test("The alarm of \"Ring like an alarm\" is set again for new words, not for a new sound")
    func alarm() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        try await AppLanguage.$store.withValue(AppLanguage.Store()) {
            let controller = try #require(world.controller)
            await controller.setLoudAlert(true)
            controller.start(seconds: 90, exerciseName: "Chest Press")
            await controller.settle()
            #expect(world.alarm.pending != nil)
            let count = world.alarm.scheduled.count

            world.settings.restSound = .deep
            controller.alertSettingsDidChange()
            await controller.settle()
            #expect(world.alarm.scheduled.count == count, "The alarm has the sound of the iPhone")

            AppLanguage.choose(.hebrew, settings: world.settings, defaults: world.scratch.defaults)
            controller.languageDidChange()
            await controller.settle()
            #expect(world.alarm.scheduled.count == count + 1, "Set again for the new words")
            #expect(world.alarm.pending != nil)
            #expect(world.notifier.pending == nil, "The alarm stands in for the notification")
        }
    }

    @Test("A rest whose length is changed in the workout is written again, with the chosen sound")
    func changedLength() async throws {
        let outside = try RestTimerWorld(permission: .allowed)
        defer { outside.remove() }
        let world = try WorkoutModelTests.World(restTimerEnvironment: outside.environment)
        defer { world.scratch.remove() }
        try world.fill()
        world.settings.restSound = .iron
        let model = world.model()
        let timer = world.services.restTimer
        model.log(reps: model.dialReps)
        await timer.settle()
        let first = try #require(outside.notifier.pending)
        #expect(first.fireIn == 150 && first.sound == .iron)
        let setID = try #require(model.restSetting).setID

        model.setRest(240, afterSet: setID, always: false)
        await timer.settle()
        #expect(outside.notifier.pending?.fireIn == 240)
        #expect(outside.notifier.pending?.sound == .iron)

        model.setRest(180, afterSet: setID, always: true)
        await timer.settle()
        #expect(outside.notifier.pending?.fireIn == 180)
        #expect(outside.notifier.pending?.sound == .iron)

        // "Ring like an alarm": the alarm moves with the rest.
        await timer.setLoudAlert(true)
        #expect(outside.alarm.pending?.endDate == world.time.date.addingTimeInterval(180))
        model.changeRest(by: 15, afterSet: setID, always: false)
        await timer.settle()
        #expect(outside.alarm.pending?.endDate == world.time.date.addingTimeInterval(195))
        #expect(outside.notifier.pending == nil, "The alarm stands in for the notification")
    }

    enum Occupied: CaseIterable { case nothing, finger, list, page, keypad, longer }

    /// What of this is seen has tests of its own (`WorkoutPhaseTests`, `RestTimerUITests`).
    @Test("The end of the rest is heard on time, whatever the finger does and whatever is open", arguments: Occupied.allCases)
    func heardOnTime(with occupied: Occupied) async throws {
        let outside = try RestTimerWorld(permission: .allowed)
        defer { outside.remove() }
        let world = try WorkoutModelTests.World(restTimerEnvironment: outside.environment)
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model(), timer = world.services.restTimer
        model.log(reps: 10)
        await timer.settle()
        world.pass(100)
        var left: TimeInterval = 50
        switch occupied {
        case .nothing: break
        case .finger: model.isTouched = true
        case .list: model.isListOpen = true
        case .page: model.openPage(.changeSet(setID: try world.set(0, 0).id))
        case .keypad: model.openKeypad()
        case .longer:
            model.isTouched = true
            model.changeRest(by: 15, afterSet: try world.set(0, 0).id, always: false)
            left = 65
        }
        await timer.settle()
        // Outside of the app the system has the same second.
        #expect(timer.state?.endDate == world.time.date.addingTimeInterval(left))
        world.pass(left - 1)
        timer.checkForEnd()
        #expect(outside.feedback.calls.isEmpty)
        world.pass(1)
        timer.checkForEnd()
        #expect(outside.feedback.calls.count == 1)
    }
}
