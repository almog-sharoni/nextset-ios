import AudioToolbox
import Foundation
import SwiftUI
import UIKit

/// What the phone does when a rest ends while the app is in front: a haptic, a short chime and, with
/// VoiceOver, the spoken words "Rest over".
///
/// The chime is `RestOver.wav` in the app bundle (a generated two-note tone), played as a system
/// sound: it follows the ring/silent switch and does not stop music that is playing.
@MainActor
final class RestTimerSystemFeedback: RestTimerFeedbackPlaying {
    /// The name of the sound file in the app bundle, without its extension.
    static let soundName = "RestOver"

    /// The registered chime; `nil` until it is first played or when the file is missing.
    private var soundID: SystemSoundID?

    /// Creates the feedback.
    init() {}

    func restEnded(exerciseName: String, sound: Bool, haptic: Bool) {
        if haptic {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        if sound, let id = chime() {
            AudioServicesPlaySystemSound(id)
        }
        if UIAccessibility.isVoiceOverRunning {
            let words = String(localized: "Rest over", bundle: .appLanguage, comment: "Rest timer bar: the rest time has passed")
            AccessibilityNotification.Announcement(words).post()
        }
    }

    private func chime() -> SystemSoundID? {
        if let soundID { return soundID }
        guard let url = Bundle.main.url(forResource: Self.soundName, withExtension: "wav") else { return nil }
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError else { return nil }
        soundID = id
        return id
    }
}
