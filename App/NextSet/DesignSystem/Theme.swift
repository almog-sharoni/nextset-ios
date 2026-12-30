import SwiftUI
import UIKit

/// The design tokens of NextSet (docs/DESIGN.md section 2): spacing, radii, sizes, semantic colours and motion.
///
/// Feature code never writes a literal spacing, radius or colour: it takes them from here, so that every
/// screen changes together.
enum Theme {
    /// The spacing scale: 4 / 8 / 12 / 16 / 24 / 32 points.
    enum Spacing {
        /// 4 pt: between an icon and its text.
        static let xxs: CGFloat = 4
        /// 8 pt: between related elements.
        static let xs: CGFloat = 8
        /// 12 pt: inside compact containers (tiles, chips).
        static let s: CGFloat = 12
        /// 16 pt: the standard padding of cards and the screen margin.
        static let m: CGFloat = 16
        /// 24 pt: between groups.
        static let l: CGFloat = 24
        /// 32 pt: between sections of a screen.
        static let xl: CGFloat = 32
    }

    /// Corner radii. All rounded rectangles use the continuous style.
    enum Radius {
        /// 16 pt: cards.
        static let card: CGFloat = 16
        /// 12 pt: buttons, tiles and other controls.
        static let control: CGFloat = 12
    }

    /// Sizes of controls.
    enum Size {
        /// 44 pt: the smallest hit target of any control.
        static let minHitTarget: CGFloat = 44
        /// 52 pt: primary buttons and the primary set controls (the done button of a set row).
        static let primaryControl: CGFloat = 52
        /// 56 pt: the minimum height of a set row.
        static let setRowMinHeight: CGFloat = 56
    }

    // MARK: Colours

    /// The background of a screen (`systemGroupedBackground`).
    static var background: Color { Color(uiColor: .systemGroupedBackground) }

    /// The background of a card or tile on top of ``background`` (`secondarySystemGroupedBackground`).
    static var cardBackground: Color { Color(uiColor: .secondarySystemGroupedBackground) }

    /// A quiet fill for unselected chips, badges and secondary buttons (`tertiarySystemFill`).
    static var fill: Color { Color(uiColor: .tertiarySystemFill) }

    /// The app's neutral accent: the label colour. Used for prominent controls that belong to no workout.
    ///
    /// The fixed `label` colour and not `Color.primary`: on the glass of a half-height sheet and on bar
    /// materials `primary` is drawn vibrant, and a button filled with it turned grey and looked disabled.
    static var ink: Color { Color(uiColor: .label) }

    /// Text and symbols on top of ``ink`` (`systemBackground`: white in light mode, black in dark mode).
    static var onInk: Color { Color(uiColor: .systemBackground) }

    /// Good news: a record, a goal on track. Always shown together with an SF Symbol (``Symbol/positive``)
    /// or text, never as the only carrier of the state. Dark enough for text in light mode.
    static var positive: Color { Color("ThemePositive") }

    /// Something to look at: sets not marked done, a notice. Pair with ``Symbol/warning``.
    static var warning: Color { Color("ThemeWarning") }

    /// A problem or a destructive action. Pair with ``Symbol/negative``.
    static var negative: Color { Color("ThemeNegative") }

    /// The SF Symbols that go with the semantic colours and the states of a workout or set
    /// (DESIGN principle 5: state is never colour-only).
    enum Symbol {
        /// Goes with ``Theme/positive``.
        static let positive = "checkmark.circle.fill"
        /// Goes with ``Theme/warning``.
        static let warning = "exclamationmark.triangle.fill"
        /// Goes with ``Theme/negative``.
        static let negative = "xmark.octagon.fill"
        /// A done set or workout: filled checkmark.
        static let done = "checkmark.circle.fill"
        /// An open set or workout: empty circle.
        static let open = "circle"
        /// A workout in progress: play icon.
        static let inProgress = "play.circle.fill"
        /// A new personal record.
        static let record = "trophy.fill"
    }

    // MARK: Motion

    /// Animations and transitions that honour Reduce Motion: pass the value of
    /// `@Environment(\.accessibilityReduceMotion)`.
    enum Motion {
        /// The short spring used when a set is marked done or a timer starts; a plain fade with Reduce Motion.
        static func emphasis(reduceMotion: Bool) -> Animation {
            reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.7)
        }

        /// The standard animation for content that appears or disappears.
        static func standard(reduceMotion: Bool) -> Animation {
            reduceMotion ? .easeInOut(duration: 0.15) : .easeInOut(duration: 0.25)
        }

        /// A transition that slides in from `edge`; opacity only with Reduce Motion.
        static func slide(from edge: Edge, reduceMotion: Bool) -> AnyTransition {
            reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
        }
    }
}

extension View {
    /// Makes the view at least 44 × 44 pt (or `size`) for touches without changing how it is drawn.
    /// Use it on every tappable element that is drawn smaller than the minimum hit target.
    func minimumHitTarget(_ size: CGFloat = Theme.Size.minHitTarget) -> some View {
        frame(minWidth: size, minHeight: size)
            .contentShape(.rect)
    }

    /// The standard background of a screen that is not a `List` or `Form`.
    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    /// Covers the status bar with the screen background on a scrolling screen that has no navigation bar,
    /// so that scrolled content does not show behind the clock (it does at the largest text sizes).
    /// Apply it to the `ScrollView`, before ``screenBackground()``.
    func opaqueStatusBar() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            // A background made of a colour extends into the safe area that its view touches.
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 0)
                .background(Theme.background)
        }
    }
}
