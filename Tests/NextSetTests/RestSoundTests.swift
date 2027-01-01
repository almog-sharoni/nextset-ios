import AVFoundation
import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// A player that records what it is asked to play.
@MainActor
private final class FakeRestSoundPlayer: RestSoundPlaying {
    struct Call: Equatable {
        var sound: RestSound
        var ringsLikeAlarm: Bool
    }

    private(set) var calls: [Call] = []
    private(set) var previews: [RestSound] = []

    func preview(_ sound: RestSound) {
        previews.append(sound)
    }

    func play(_ sound: RestSound, ringsLikeAlarm: Bool) {
        calls.append(Call(sound: sound, ringsLikeAlarm: ringsLikeAlarm))
    }
}

@Suite("The sound at the end of a rest")
@MainActor
struct RestSoundTests {
    private static let sounds = RestSound.allCases.filter { $0 != .silent }

    @Test("None and six sounds; a new install has the chime")
    func choices() throws {
        #expect(RestSound.allCases.map(\.rawValue) == ["none", "iron", "bell", "beeps", "chime", "deep", "click"])
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        #expect(settings.restSound == .chime)

        settings.restSound = .bell
        #expect(SharedSettings(defaults: scratch.defaults).restSound == .bell, "Saved at once")
        #expect(settings.timerSoundOn)

        settings.restSound = .silent
        #expect(SharedSettings(defaults: scratch.defaults).restSound == .silent)
        #expect(!settings.timerSoundOn)

        scratch.defaults.set("horn", forKey: "restSound")
        scratch.defaults.set(true, forKey: "timerSoundOn")
        #expect(settings.restSound == .chime, "An unknown value reads as the standard sound")
    }

    @Test("An install that had the sound switched off stays silent; one that had it on gets the standard sound")
    func migration() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        scratch.defaults.set(false, forKey: "timerSoundOn")
        #expect(SharedSettings(defaults: scratch.defaults).restSound == .silent)
        scratch.defaults.set(true, forKey: "timerSoundOn")
        #expect(SharedSettings(defaults: scratch.defaults).restSound == .chime)
    }

    @Test("A backup carries the sound; a backup of the earlier switch still applies")
    func backup() throws {
        let scratch = try ScratchDefaults()
        let other = try ScratchDefaults()
        defer {
            scratch.remove()
            other.remove()
        }
        let source = SharedSettings(defaults: scratch.defaults)
        source.restSound = .iron
        source.restSound = .silent
        #expect(source.snapshot()["restSound"] == "iron")
        #expect(source.snapshot()["timerSoundOn"] == "false")

        let target = SharedSettings(defaults: other.defaults)
        target.apply(snapshot: source.snapshot())
        #expect(target.restSound == .silent)
        target.apply(snapshot: ["timerSoundOn": "true"])
        #expect(target.restSound == .iron)
        target.apply(snapshot: ["restSound": "none"])
        #expect(target.restSound == .iron, "The key never holds \"none\"")
    }

    @Test("Every sound is in the app bundle: 0.6 to 2 seconds, and an alarm file under 30 seconds")
    func files() throws {
        #expect(RestSound.silent.fileName == nil)
        #expect(RestSound.silent.alarmFileName == nil)
        #expect(RestSound.bell.fileName == "RestSoundBell.wav")
        #expect(RestSound.bell.alarmFileName == "RestSoundBellAlarm.caf")
        for sound in Self.sounds {
            let name = try #require(sound.fileName)
            let url = try #require(Bundle.main.url(forResource: name, withExtension: nil), "\(name)")
            let audio = try AVAudioPlayer(contentsOf: url)
            #expect((0.6...2.0).contains(audio.duration), "\(name): \(audio.duration)")
            #expect(audio.numberOfChannels == 1)
            #expect(audio.format.sampleRate == 44_100)

            let alarmName = try #require(sound.alarmFileName)
            let alarmURL = try #require(Bundle.main.url(forResource: alarmName, withExtension: nil), "\(alarmName)")
            let alarm = try AVAudioPlayer(contentsOf: alarmURL)
            #expect((20.0..<30.0).contains(alarm.duration), "\(alarmName): \(alarm.duration)")
        }
    }

    @Test("Silent mode is respected on the speaker, unless \"Ring like an alarm\" is on")
    func silentMode() {
        let speaker: [AVAudioSession.Port] = [.builtInSpeaker]
        #expect(RestSoundRoute.of(.iron, outputs: speaker, ringsLikeAlarm: false) == .followsSilentSwitch)
        #expect(RestSoundRoute.of(.iron, outputs: speaker, ringsLikeAlarm: true) == .evenInSilentMode)
        #expect(RestSoundRoute.of(.iron, outputs: [.airPlay], ringsLikeAlarm: false) == .followsSilentSwitch)
        #expect(RestSoundRoute.of(.iron, outputs: [], ringsLikeAlarm: false) == .followsSilentSwitch)
        for headphones: AVAudioSession.Port in [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .carAudio, .usbAudio] {
            #expect(RestSoundRoute.of(.iron, outputs: [headphones], ringsLikeAlarm: false) == .evenInSilentMode)
        }
        #expect(RestSoundRoute.of(.silent, outputs: [.headphones], ringsLikeAlarm: true) == .none, "None takes no audio")
    }

    @Test("A sound tapped in the list is heard in silent mode on every output; No sound stays silent")
    func preview() {
        for outputs: [AVAudioSession.Port] in [[.builtInSpeaker], [.airPlay], [], [.headphones]] {
            #expect(RestSoundRoute.of(.iron, outputs: outputs, ringsLikeAlarm: false, isPreview: true) == .evenInSilentMode)
            #expect(RestSoundRoute.of(.silent, outputs: outputs, ringsLikeAlarm: false, isPreview: true) == .none)
        }
    }

    @Test("The end of a rest plays the chosen sound, and nothing for None")
    func feedback() {
        let player = FakeRestSoundPlayer()
        let feedback = RestTimerSystemFeedback(player: player)
        feedback.restEnded(exerciseName: "Squat", sound: .deep, ringsLikeAlarm: false, haptic: false)
        feedback.restEnded(exerciseName: "Squat", sound: .silent, ringsLikeAlarm: true, haptic: false)
        #expect(player.calls == [.init(sound: .deep, ringsLikeAlarm: false)])
    }

    @Test("The notification uses the chosen sound; a new choice rewrites the pending one")
    func notification() async throws {
        for sound in Self.sounds {
            #expect(RestTimerSystemNotifier.soundName(for: sound) == sound.fileName)
        }
        #expect(RestTimerSystemNotifier.soundName(for: .silent) == "RestSilence.wav")

        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let settings = SharedSettings(defaults: world.scratch.defaults)
        let timer = RestTimerController(settings: settings, clock: world.time.clock, environment: world.environment)
        settings.restSound = .beeps
        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        #expect(world.notifier.pending?.sound == .beeps)

        world.time.advance(by: 30)
        settings.restSound = .iron
        timer.alertSettingsDidChange()
        await timer.settle()
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 60, exerciseName: "Squat", sound: .iron))
    }

    @Test("The alarm uses the chosen sound; a new choice schedules it again, at the same end")
    func alarm() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let settings = SharedSettings(defaults: world.scratch.defaults)
        let timer = RestTimerController(settings: settings, clock: world.time.clock, environment: world.environment)
        settings.restSound = .bell
        await timer.setLoudAlert(true)
        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        #expect(world.alarm.pending?.sound == .bell)

        settings.restSound = .click
        timer.alertSettingsDidChange()
        await timer.settle()
        #expect(world.alarm.pending == .init(endDate: Sample.base.addingTimeInterval(90), exerciseName: "Squat", sound: .click))
        #expect(world.alarm.scheduled.count == 2)

        timer.alertSettingsDidChange()
        await timer.settle()
        #expect(world.alarm.scheduled.count == 2, "The same choice schedules nothing again")
    }

    @Test("After a sound through the audio session, the app gives the audio back")
    func sessionIsReleased() async throws {
        RestSoundPlayer.shared.play(.bell, ringsLikeAlarm: true)
        // The calls into the audio system can take seconds on a busy simulator: wait for both changes.
        let session = AVAudioSession.sharedInstance()
        func reaches(_ category: AVAudioSession.Category) async throws -> Bool {
            for _ in 0..<1000 {
                if session.category == category { return true }
                try await Task.sleep(for: .milliseconds(20))
            }
            return false
        }
        #expect(try await reaches(.playback), "The sound takes the audio")
        #expect(try await reaches(.ambient), "and gives it back")
    }
}
