import SwiftUI

/// The person on the plate of the workout (docs/DESIGN.md 4.2 PlateStage and Person).
///
/// ```swift
/// PlateStage(ExerciseVisual(exercise))                                  // Today
/// PlateStage(visual, size: .workout)                                    // the workout screen
/// PlateStage(visual, size: .workout.fitted(to: 238))                    // on a smaller phone
/// PlateStage(visual, size: .today, progress: 5.0 / 17)                  // workout open: ring = sets done
/// ```
///
/// The view is as large as the plate; the person and the machine may stand over its edge. To let the plate run off the
/// screen, put it at its place with `platePlace(leading:)`.
struct PlateStage: View {
    /// How large the plate and the person are.
    struct Size: Equatable, Sendable {
        /// Diameter of the plate.
        var plate: CGFloat
        /// Height of the person.
        var person: CGFloat
        /// From the middle of the plate down to the feet.
        var feet: CGFloat
        /// How wide a machine may get.
        var maxWidth: CGFloat

        init(plate: CGFloat, person: CGFloat, feet: CGFloat, maxWidth: CGFloat? = nil) {
            self.plate = plate
            self.person = person
            self.feet = feet
            self.maxWidth = maxWidth ?? plate * 1.06
        }

        /// 290: Today.
        static let today = Size(plate: 290, person: 274, feet: 136)
        /// 252: the workout screen.
        static let workout = Size(plate: 252, person: 216, feet: 108, maxWidth: 236)
        /// 316: the first start.
        static let start = Size(plate: 316, person: 322, feet: 174)
        /// 190: a workout of the plan.
        static let planDay = Size(plate: 190, person: 154, feet: 82)

        /// The same picture for a plate of another diameter: everything shrinks together.
        func fitted(to plate: CGFloat) -> Size {
            let factor = plate / self.plate
            return Size(plate: plate, person: person * factor, feet: feet * factor, maxWidth: maxWidth * factor)
        }
    }

    private let visual: ExerciseVisual?
    private let size: Size
    private let progress: Double?
    private let isPaused: Bool
    #if DEBUG
    @Environment(\.bodyStage) private var bodyStage
    #endif

    /// - Parameters:
    ///   - visual: The exercise; `nil` shows the empty plate.
    ///   - size: One of the sizes of the contract, or your own.
    ///   - progress: 0…1 draws the ring of an open workout.
    ///   - isPaused: The user pressed pause.
    init(_ visual: ExerciseVisual?, size: Size = .today, progress: Double? = nil, isPaused: Bool = false) {
        self.visual = visual
        self.size = size
        self.progress = progress
        self.isPaused = isPaused
    }

    var body: some View {
        PlateDisc(progress: progress)
            .frame(width: size.plate, height: size.plate)
            #if DEBUG
            .allowsHitTesting(bodyStage == nil)
            #endif
            .overlay {
                if let visual {
                    PersonView(visual, height: size.person, maxWidth: size.maxWidth, isPaused: isPaused)
                        .offset(y: size.feet - size.person / 2)
                }
            }
            .accessibilityHidden(true)
    }
}

/// The plate alone: `disc` with a ring in `rim` and a thin inner ring. It fills its frame.
struct PlateDisc: View {
    var progress: Double?

    @Environment(\.workoutColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            // All measures are parts of a plate with a radius of 100.
            let unit = min(geometry.size.width, geometry.size.height) / 200
            ZStack {
                // With a ring of sets done, the rest of that ring is pale.
                Circle().fill(progress == nil ? colors.rim : colors.waiting)
                Circle().inset(by: 5.5 * unit).fill(colors.disc)
                Circle().inset(by: 30 * unit).stroke(colors.rim, lineWidth: 1.3 * unit)
                if let progress {
                    Circle().inset(by: 2.8 * unit)
                        .trim(from: 0, to: min(max(progress, 0), 1))
                        .stroke(colors.plate, style: StrokeStyle(lineWidth: 5.6 * unit, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(Theme.Motion.appear(reduceMotion: reduceMotion), value: progress)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Places a plate with its leading edge `leading` points from the leading edge of the screen, whatever the width of
    /// the phone: what does not fit runs off the trailing edge (docs/DESIGN.md 5.0: x 182 on the workout screen).
    ///
    /// The result fills the width it gets and is as high as the plate.
    func platePlace(leading: CGFloat = 182) -> some View {
        fixedSize()
            .padding(.leading, leading)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}
