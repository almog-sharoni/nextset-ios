import SwiftUI

/// The colours of the ``PrintBlock``: the roles of a workout's palette (``WorkoutColors``) by what the block does with them.
/// It makes no colour of its own.
struct PrintColors: Hashable, Sendable {
    private let workout: WorkoutColors

    init(_ workout: WorkoutColors) { self.workout = workout }

    var liftPair: ColorPair { workout.liftPair }
    var onLiftPair: ColorPair { workout.onLiftPair }
    var brightPair: ColorPair { workout.brightPair }
    var onBrightPair: ColorPair { workout.onBrightPair }
    var deepPair: ColorPair { workout.deepPair }
    var onDeepPair: ColorPair { workout.onDeepPair }
    var printedPair: ColorPair { workout.printedPair }
    var wordPair: ColorPair { workout.textPair }
    /// The highlighter behind a printed number; yellow on a white page has one, most colours none.
    var markMark: ColorMark { workout.markMark }

    /// The block while lifting.
    var lift: Color { liftPair.color }
    /// The dial and the words on it.
    var onLift: Color { onLiftPair.color }
    /// The part of the rest that has passed.
    var bright: Color { brightPair.color }
    var onBright: Color { onBrightPair.color }
    /// The part of the rest that is still to come.
    var deep: Color { deepPair.color }
    var onDeep: Color { onDeepPair.color }
    /// A number on the page.
    var printed: Color { printedPair.color }
    /// The band behind it; clear for most colours.
    var mark: Color { markMark.color }
    /// A line around the marks of done sets, which are filled with the plate colour; clear for most colours.
    var plateEdge: Color { workout.plateEdge }
    /// A word on the page: "New best".
    var word: Color { wordPair.color }

    /// The full colour of the block: that of lifting as far as the dial is to be seen (`dial`, 0…1), else that of the rest.
    func full(dial: Double) -> Color {
        liftPair == brightPair ? bright : bright.mix(with: lift, by: min(max(dial, 0), 1))
    }
}
