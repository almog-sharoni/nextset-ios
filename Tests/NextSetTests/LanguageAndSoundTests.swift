import Foundation
import LiftData
import Testing
@testable import NextSet

/// The language and the sound of the rest timer, both changed while a rest runs: what is waiting outside the app
/// has the new words and the new sound.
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

    @Test("The alarm of \"Ring like an alarm\" is set again, with the sound")
    func alarm() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        try await AppLanguage.$store.withValue(AppLanguage.Store()) {
            let controller = try #require(world.controller)
            await controller.setLoudAlert(true)
            controller.start(seconds: 90, exerciseName: "Chest Press")
            await controller.settle()
            #expect(world.alarm.pending?.sound == .standard)

            world.settings.restSound = .deep
            controller.alertSettingsDidChange()
            await controller.settle()
            #expect(world.alarm.pending?.sound == .deep)
            let count = world.alarm.scheduled.count

            AppLanguage.choose(.hebrew, settings: world.settings, defaults: world.scratch.defaults)
            controller.languageDidChange()
            await controller.settle()
            #expect(world.alarm.scheduled.count == count + 1, "Set again for the new words")
            #expect(world.alarm.pending?.sound == .deep)
            #expect(world.notifier.pending == nil, "The alarm stands in for the notification")
        }
    }
}
