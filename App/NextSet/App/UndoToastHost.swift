import LiftData
import SwiftUI

extension UndoKind {
    /// The text of the Undo toast for this kind of delete, from the app's String Catalog.
    ///
    /// The English text is ``UndoKind/messageKey`` (a unit test compares the two for every kind), so
    /// the keys LiftData names and the catalog cannot drift apart. A new kind does not compile until
    /// it has a text here.
    var toastMessage: LocalizedStringResource {
        switch self {
        case .set:
            LocalizedStringResource("Set deleted", comment: "Undo toast: a set was removed from a workout")
        case .workoutExercise:
            LocalizedStringResource("Exercise removed", comment: "Undo toast: an exercise was removed from a workout")
        case .workout:
            LocalizedStringResource("Workout deleted", comment: "Undo toast: a workout was deleted from the history")
        case .discardedWorkout:
            LocalizedStringResource("Workout discarded", comment: "Undo toast: the open workout was discarded")
        case .cardio:
            LocalizedStringResource("Cardio deleted", comment: "Undo toast: a cardio entry was deleted")
        case .planItem:
            LocalizedStringResource("Exercise removed from the plan", comment: "Undo toast: an exercise was removed from a workout of the plan")
        case .planDay:
            LocalizedStringResource("Workout removed from the plan", comment: "Undo toast: a workout was deleted from the plan")
        case .plan:
            LocalizedStringResource("Plan deleted", comment: "Undo toast: a plan was deleted")
        case .exercise:
            LocalizedStringResource("Exercise deleted", comment: "Undo toast: an exercise without history was deleted from the library")
        case .archivedExercise:
            LocalizedStringResource("Exercise archived", comment: "Undo toast: an exercise with history was archived instead of deleted")
        case .bodyMeasurement:
            LocalizedStringResource("Measurement deleted", comment: "Undo toast: a body weight or waist value was deleted")
        }
    }
}

/// Draws the Undo toast for the delete that `AppServices.undo` (LiftData's `UndoService`) holds, at the
/// bottom of the view it is attached to (ARCHITECTURE section 6, docs/DESIGN.md principle 3).
///
/// Features do not talk to this type. A screen deletes through a store and passes the service:
///
/// ```swift
/// try services.workouts.removeSet(set.id, in: workout.id, undo: services.undo)
/// ```
///
/// The store registers what it removed; the toast appears on every host, stays as long as the service
/// offers the undo (`AppServices.undoDuration`, longer with VoiceOver) and puts the records back with
/// the same UUIDs when **Undo** is tapped.
private struct UndoToastHost: ViewModifier {
    /// Space to keep free below the toast (a tab bar, a pinned bottom bar).
    let bottomClearance: CGFloat

    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Why the last undo failed; `nil` when it did not. Shown in an alert.
    @State private var failureDetails: String?

    func body(content: Content) -> some View {
        let pending = services?.undo.pending
        content
            .overlay(alignment: .bottom) {
                if let pending {
                    UndoToast(message: String(localized: pending.kind.toastMessage)) {
                        undo()
                    }
                    .id(pending.id)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.bottom, bottomClearance + Theme.Spacing.xs)
                    .transition(Theme.Motion.slide(from: .bottom, reduceMotion: reduceMotion))
                }
            }
            .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: pending?.id)
            .alert(
                Text("The delete could not be undone", comment: "Title of the alert shown when Undo failed"),
                isPresented: Binding(
                    get: { failureDetails != nil },
                    set: { isShown in
                        if !isShown {
                            failureDetails = nil
                        }
                    }
                )
            ) {
                Button(role: .cancel) {} label: {
                    Text("OK", comment: "Button: dismiss an alert")
                }
            } message: {
                Text(verbatim: failureDetails ?? "")
            }
    }

    /// Puts back what the last delete removed. A failure is shown, never swallowed.
    private func undo() {
        guard let services else { return }
        do {
            try services.undo.performUndo()
        } catch {
            failureDetails = String(describing: error)
        }
    }
}

/// Announces every new Undo offer to VoiceOver and gives VoiceOver users more time to reach the button.
/// Installed once, at the root of the app: with several toast hosts on screen (the tabs below the
/// workout cover) the announcement must not be spoken twice.
private struct UndoAnnouncements: ViewModifier {
    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        content
            .onChange(of: voiceOverEnabled, initial: true) { _, isRunning in
                services?.undo.duration = isRunning ? AppServices.voiceOverUndoDuration : AppServices.undoDuration
            }
            .onChange(of: services?.undo.pending?.id) { _, _ in
                if let pending = services?.undo.pending {
                    AccessibilityNotification.Announcement(String(localized: pending.kind.toastMessage)).post()
                }
            }
    }
}

extension View {
    /// Shows the Undo toast of the app's `UndoService` (`AppServices.undo`) at the bottom of this view.
    ///
    /// The app shell installs it on the tabs and on the workout cover. A sheet that deletes things and
    /// stays open needs its own host, because a toast below a sheet is not visible.
    /// - Parameter bottomClearance: Space to keep free below the toast, for a bar pinned to the bottom.
    func undoToastHost(bottomClearance: CGFloat = 0) -> some View {
        modifier(UndoToastHost(bottomClearance: bottomClearance))
    }

    /// Announces new Undo offers to VoiceOver and sets how long they last. Installed once by
    /// ``AppRootView``; nothing else calls it.
    func undoAnnouncements() -> some View {
        modifier(UndoAnnouncements())
    }
}
