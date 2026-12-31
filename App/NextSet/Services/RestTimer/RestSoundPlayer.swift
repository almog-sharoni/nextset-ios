import AudioToolbox
import AVFoundation
import LiftData

/// How the open app plays the sound at the end of a rest (or in the list of sounds).
enum RestSoundRoute: Equatable, Sendable {
    /// Nothing is played and the audio of the phone is not touched.
    case none
    /// As a system sound: silent mode keeps it quiet, music goes on.
    case followsSilentSwitch
    /// Through a short audio session: heard in silent mode, other audio is quieter for its length.
    case evenInSilentMode

    /// The outputs that only the user (or the car) hears. A Bluetooth speaker cannot be told apart
    /// from Bluetooth headphones and counts as them; AirPlay counts as a speaker.
    static let privateOutputs: [AVAudioSession.Port] = [
        .headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .carAudio, .usbAudio,
    ]

    /// The rule: at the end of a rest silent mode is respected on a speaker, unless "Ring like an
    /// alarm" is on. A sound tapped in the list of sounds was asked for and is always heard.
    /// - Parameters:
    ///   - sound: The chosen sound.
    ///   - outputs: Where audio goes now (`AVAudioSession.currentRoute.outputs`).
    ///   - ringsLikeAlarm: The switch "Ring like an alarm".
    ///   - isPreview: The sound was tapped in the list of sounds.
    static func of(
        _ sound: RestSound, outputs: [AVAudioSession.Port], ringsLikeAlarm: Bool, isPreview: Bool = false
    ) -> RestSoundRoute {
        guard sound != .silent else { return .none }
        if isPreview || ringsLikeAlarm || outputs.contains(where: privateOutputs.contains) {
            return .evenInSilentMode
        }
        return .followsSilentSwitch
    }
}

/// Plays a sound of the end of a rest while the app is in front. A new sound cuts off one that is still
/// playing.
@MainActor
protocol RestSoundPlaying: AnyObject {
    /// Plays `sound` at the end of a rest.
    func play(_ sound: RestSound, ringsLikeAlarm: Bool)
    /// Plays a sound the user tapped in the list: heard in silent mode too. ``RestSound/silent`` only
    /// cuts off what is playing.
    func preview(_ sound: RestSound)
}

/// The real player. The one instance is used by the end of a rest and by the list in Settings.
@MainActor
final class RestSoundPlayer: RestSoundPlaying {
    static let shared = RestSoundPlayer()

    /// The system sound that was played last; disposing of it also stops it.
    private var systemSound: SystemSoundID?
    private let session = RestSoundSession()

    func play(_ sound: RestSound, ringsLikeAlarm: Bool) {
        start(sound, ringsLikeAlarm: ringsLikeAlarm, isPreview: false)
    }

    func preview(_ sound: RestSound) {
        start(sound, ringsLikeAlarm: false, isPreview: true)
    }

    private func start(_ sound: RestSound, ringsLikeAlarm: Bool, isPreview: Bool) {
        if let systemSound {
            AudioServicesDisposeSystemSoundID(systemSound)
            self.systemSound = nil
        }
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType)
        let route = RestSoundRoute.of(
            sound, outputs: outputs, ringsLikeAlarm: ringsLikeAlarm, isPreview: isPreview
        )
        let url = sound.fileName.flatMap { Bundle.main.url(forResource: $0, withExtension: nil) }
        let session = session
        guard route == .evenInSilentMode, let url else {
            Task { await session.stop() }
            if route == .followsSilentSwitch, let url {
                var id: SystemSoundID = 0
                guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError else { return }
                systemSound = id
                AudioServicesPlaySystemSound(id)
            }
            return
        }
        Task { await session.play(url) }
    }
}

/// The audio session of the app, active only while a sound plays: other audio is turned down when it
/// starts and comes back when it ends. It is never stopped (`mixWithOthers`).
private actor RestSoundSession {
    private var player: AVAudioPlayer?
    /// Counts the calls, so that only the latest sound gives the session back.
    private var turn = 0

    func play(_ url: URL) async {
        turn += 1
        let mine = turn
        player?.stop()
        player = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
            try session.setActive(true)
            let next = try AVAudioPlayer(contentsOf: url)
            player = next
            let length = next.duration
            if next.play() {
                try await Task.sleep(for: .seconds(length + 0.05))
            }
        } catch {
            // No sound is possible now (a phone call): the haptic and the screen still say it.
        }
        if mine == turn {
            release()
        }
    }

    func stop() {
        turn += 1
        if player != nil {
            release()
        }
    }

    private func release() {
        player?.stop()
        player = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.ambient)
    }
}
