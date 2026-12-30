import Foundation
import Observation
import SwiftUI

/// Shows the Undo toast after a delete (ARCHITECTURE section 6, docs/DESIGN.md principle 3).
///
/// One instance lives in the environment (`@Environment(UndoToastCenter.self)`). The view that deletes
/// something calls ``show(_:undo:)`` with a localized message and a closure that puts the data back;
/// the toast appears on the host (`undoToastHost()`, installed by the app shell on the tabs and on the
/// workout cover), stays at least ``displayDuration`` and is announced to VoiceOver.
///
/// This type knows nothing about the store. TODO(stores): `UndoService` keeps the deleted records and
/// re-inserts them; the integrator connects the two, for example
/// `toasts.show(message) { try? undoService.undoLast() }`.
@MainActor
@Observable
final class UndoToastCenter {
    /// One toast.
    struct Toast: Identifiable {
        /// Identifies this showing of the toast.
        let id: UUID
        /// What happened, already localized: "Set deleted".
        let message: String
        /// Puts the deleted data back.
        let undo: @MainActor () -> Void
    }

    /// How long a toast stays when the user does nothing: 6 seconds (at least 5, ARCHITECTURE section 6).
    static let displayDuration: Duration = .seconds(6)

    /// How long a toast stays while VoiceOver is running: long enough to hear it and reach the button.
    static let voiceOverDisplayDuration: Duration = .seconds(20)

    /// The toast on screen; `nil` when there is none.
    private(set) var current: Toast?

    /// Creates a center with no toast.
    init() {}

    /// Shows a toast, replacing the one on screen (whose undo is then no longer offered).
    /// - Parameters:
    ///   - message: What happened, already localized.
    ///   - undo: Called on the main actor when the user taps Undo.
    func show(_ message: String, undo: @escaping @MainActor () -> Void) {
        current = Toast(id: UUID(), message: message, undo: undo)
        AccessibilityNotification.Announcement(message).post()
    }

    /// Runs the undo of the toast on screen and removes it.
    func undoCurrent() {
        guard let toast = current else { return }
        current = nil
        toast.undo()
    }

    /// Removes the toast on screen without undoing.
    /// - Parameter id: When given, only the toast with this id is removed: a timer that belongs to an
    ///   older toast cannot remove a newer one.
    func dismiss(id: UUID? = nil) {
        guard let toast = current, id == nil || toast.id == id else { return }
        current = nil
    }
}

/// Draws the toast of the ``UndoToastCenter`` at the bottom of the view it is attached to.
private struct UndoToastHost: ViewModifier {
    /// Space to keep free below the toast (a tab bar, a pinned bottom bar).
    let bottomClearance: CGFloat

    @Environment(UndoToastCenter.self) private var center: UndoToastCenter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let center, let toast = center.current {
                    UndoToast(message: toast.message) {
                        center.undoCurrent()
                    }
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.bottom, bottomClearance + Theme.Spacing.xs)
                    .transition(Theme.Motion.slide(from: .bottom, reduceMotion: reduceMotion))
                    .task(id: toast.id) {
                        let duration = voiceOverEnabled
                            ? UndoToastCenter.voiceOverDisplayDuration
                            : UndoToastCenter.displayDuration
                        try? await Task.sleep(for: duration)
                        if !Task.isCancelled {
                            center.dismiss(id: toast.id)
                        }
                    }
                }
            }
            .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: center?.current?.id)
    }
}

extension View {
    /// Shows the Undo toast of the ``UndoToastCenter`` in the environment at the bottom of this view.
    ///
    /// The app shell installs it on the tabs and on the workout cover. A sheet that deletes things and
    /// stays open needs its own host, because a toast below a sheet is not visible.
    /// - Parameter bottomClearance: Space to keep free below the toast, for a bar pinned to the bottom.
    func undoToastHost(bottomClearance: CGFloat = 0) -> some View {
        modifier(UndoToastHost(bottomClearance: bottomClearance))
    }
}
