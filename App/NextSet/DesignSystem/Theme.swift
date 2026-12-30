import SwiftUI
import UIKit

/// The design tokens of NextSet (docs/DESIGN.md section 2): spacing, radii, sizes, semantic colours and motion.
///
/// Feature code never writes a literal spacing, radius or colour: it takes them from here and from ``WorkoutColors``,
/// so that every screen changes together.
enum Theme {
    /// The spacing scale: 4 / 8 / 12 / 16 / 20 / 28 / 44 points.
    enum Spacing {
        /// 4 pt: between an icon and its text.
        static let xxs: CGFloat = 4
        /// 8 pt: between related elements, between chips.
        static let xs: CGFloat = 8
        /// 12 pt.
        static let s: CGFloat = 12
        /// 16 pt: the margin of the bar at the top.
        static let m: CGFloat = 16
        /// 20 pt: the side margin of every screen (``margin``).
        static let l: CGFloat = 20
        /// 28 pt: between groups.
        static let xl: CGFloat = 28
        /// 44 pt: between sections of a screen.
        static let xxl: CGFloat = 44
        /// The side margin of every screen.
        static let margin = l
    }

    /// Corner radii, always continuous. Buttons, chips and fields of one line are capsules.
    enum Radius {
        /// 26 pt: forms and the current row.
        static let form: CGFloat = 26
        /// 20 pt: text fields.
        static let field: CGFloat = 20
        /// Old name of ``form``; goes with the old screens.
        static let card = form
        /// Old name of ``field``; goes with the old screens.
        static let control = field
    }

    /// Sizes of controls.
    enum Size {
        /// 44 pt: the smallest hit target of any control.
        static let minHitTarget: CGFloat = 44
        /// 52 pt: the steppers.
        static let stepper: CGFloat = 52
        /// 60 pt: the main button, and the quiet one beside it.
        static let mainButton: CGFloat = 60
        /// 56 pt: a quiet button in a sheet, a message.
        static let quietButton: CGFloat = 56
        /// 72 pt: a row with a picture.
        static let row: CGFloat = 72
        /// Old size of the primary buttons; goes with the old screens.
        static let primaryControl: CGFloat = 52
        /// Old height of a set row; goes with the old screens.
        static let setRowMinHeight: CGFloat = 56
    }

    // MARK: Colours. The colours of a workout are `WorkoutColors`.

    /// The background of every screen, and of a sheet.
    static let page = Neutrals.page.color(onSheet: Neutrals.sheet)
    /// Forms, menus, messages.
    static let surface = Neutrals.surface.color
    /// The fill of everything that can be tapped and is not the main button.
    static let soft = Neutrals.soft.color(onSheet: Neutrals.sheetSoft)
    /// Empty progress, the outline of a waiting set.
    static let soft2 = Neutrals.soft2.color
    /// The 1 pt line between rows.
    static let line = Neutrals.line.color(onSheet: Neutrals.sheetLine)
    /// The chosen part of a segmented control.
    static let chosenSegment = Neutrals.chosenSegment.color
    /// Text, icons, numbers. A fixed colour and not `Color.primary`, which is drawn vibrant on glass.
    static let ink = Neutrals.ink.color
    /// Second line, units, reasons, missing values ("–") and starting values.
    static let sub = Neutrals.sub.color
    /// Chevrons, order handles, days ahead. Never text that must be read.
    static let faint = Neutrals.faint.color
    /// Delete, discard. Always with an icon and a word.
    static let destructive = Neutrals.destructive.color

    // MARK: Old names, used by the old screens until they are replaced

    static var background: Color { page }
    static var cardBackground: Color { surface }
    static var fill: Color { soft }
    static var onInk: Color { page }
    /// Good news. New screens say it in words, with a tick in `WorkoutColors.text`.
    static var positive: Color { Color("ThemePositive") }
    static var warning: Color { Color("ThemeWarning") }
    static var negative: Color { destructive }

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
        /// A set was logged: the button and the tick of its chip (0.34 s spring).
        static func setLogged(reduceMotion: Bool) -> Animation {
            reduceMotion ? .easeInOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.62)
        }

        /// A question or a line appears (0.28 s).
        static func appear(reduceMotion: Bool) -> Animation {
            reduceMotion ? .easeInOut(duration: 0.12) : .easeOut(duration: 0.28)
        }

        /// The next exercise slides in (0.38 s, 70 pt).
        static func exerciseChange(reduceMotion: Bool) -> Animation {
            reduceMotion ? .easeInOut(duration: 0.12) : .easeInOut(duration: 0.38)
        }

        /// Digits roll (0.16 s); `nil` with Reduce Motion: they change at once.
        static func numbers(reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : .easeOut(duration: 0.16)
        }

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
        background(Theme.page.ignoresSafeArea())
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
                .background(Theme.page)
        }
    }
}
