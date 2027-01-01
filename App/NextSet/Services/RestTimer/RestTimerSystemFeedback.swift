import Foundation
import LiftData
import SwiftUI
import UIKit

/// What the phone does when a rest ends while the app is in front: a haptic, the chosen sound and, with
/// VoiceOver, the spoken words "Rest over".
///
/// The sound is the one chosen in Settings, played by ``RestSoundPlayer``: in headphones it is heard
/// in silent mode, on the speaker it follows the ring/silent switch unless "Ring like an alarm" is on.
@MainActor
final class RestTimerSystemFeedback: RestTimerFeedbackPlaying {
    private let player: any RestSoundPlaying

    /// The screen of the workout is in front: it says more, "Rest is over. Set 3, 42.5 kilograms, 10 reps."
    static var isSaidByTheWorkout = false

    /// Creates the feedback.
    /// - Parameter player: What plays the sound.
    init(player: any RestSoundPlaying = RestSoundPlayer.shared) {
        self.player = player
    }

    func restEnded(exerciseName: String, sound: RestSound, ringsLikeAlarm: Bool, haptic: Bool) {
        if haptic {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        if sound != .silent {
            player.play(sound, ringsLikeAlarm: ringsLikeAlarm)
        }
        if UIAccessibility.isVoiceOverRunning, !Self.isSaidByTheWorkout {
            let words = String(localized: "Rest over", bundle: .appLanguage, comment: "Rest timer bar: the rest time has passed")
            AccessibilityNotification.Announcement(words).post()
        }
    }
}
