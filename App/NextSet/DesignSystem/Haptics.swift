import LiftData
import SwiftUI
import UIKit

/// The app's haptics (docs/DESIGN.md section 2): a light impact when a set is marked done, success when a
/// workout is finished, a warning when a destructive action is confirmed.
///
/// Haptics play only when the user's "Haptics" setting is on (`SharedSettings.hapticsOn`). The system's
/// own switch (Settings › Sounds & Haptics › System Haptics) is respected by the system.
///
/// Two ways to use it:
/// - in a view, declaratively: `.haptic(.setDone, trigger: doneCount)`;
/// - from a service or an action closure: `Haptics.play(.workoutFinished, settings: settings)`.
@MainActor
enum Haptics {
    /// The moments that have a haptic.
    enum Event: Sendable {
        /// A set was marked done: light impact.
        case setDone
        /// A workout was finished: success.
        case workoutFinished
        /// A destructive action was confirmed (delete, discard): warning.
        case destructiveConfirm
        /// A value was changed with a stepper or a chip: selection tick.
        case selection

        /// The SwiftUI feedback that matches the event.
        var feedback: SensoryFeedback {
            switch self {
            case .setDone: .impact(weight: .light)
            case .workoutFinished: .success
            case .destructiveConfirm: .warning
            case .selection: .selection
            }
        }
    }

    /// Plays the haptic of `event` now, unless haptics are switched off in `settings`.
    /// - Parameters:
    ///   - event: What happened.
    ///   - settings: The app's settings; `nil` plays without asking (previews, tests).
    static func play(_ event: Event, settings: SharedSettings?) {
        guard settings?.hapticsOn ?? true else { return }
        switch event {
        case .setDone:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .workoutFinished:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .destructiveConfirm:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .selection:
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}

extension SharedSettings {
    /// The `UserDefaults` key of ``hapticsOn``.
    static let hapticsOnKey = "hapticsOn"

    /// Whether the app plays haptics. Default: `true`.
    ///
    /// Kept in the same defaults as the other settings and observable like them.
    /// TODO(stores): move this into `SharedSettings.Key` in LiftData so that it is part of
    /// `snapshot()` (the backup); the key name is already final.
    var hapticsOn: Bool {
        get {
            _ = revision
            return defaults.object(forKey: SharedSettings.hapticsOnKey) as? Bool ?? true
        }
        set {
            defaults.set(newValue, forKey: SharedSettings.hapticsOnKey)
            reload()
        }
    }
}

/// Plays a haptic when a value changes, unless haptics are switched off in the settings.
private struct HapticModifier<Trigger: Equatable>: ViewModifier {
    let event: Haptics.Event
    let trigger: Trigger

    @Environment(SharedSettings.self) private var settings: SharedSettings?

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: trigger) { _, _ in
            (settings?.hapticsOn ?? true) ? event.feedback : nil
        }
    }
}

extension View {
    /// Plays the haptic of `event` whenever `trigger` changes, if the "Haptics" setting is on.
    ///
    /// ```swift
    /// .haptic(.setDone, trigger: workout.doneSetCount)
    /// ```
    func haptic<Trigger: Equatable>(_ event: Haptics.Event, trigger: Trigger) -> some View {
        modifier(HapticModifier(event: event, trigger: trigger))
    }
}
