import SwiftUI

/// The places of the workout screen (docs/DESIGN.md 5.0), measured from the top edge of the display.
///
/// They stay the same in every state. On a shorter phone first the gap above the dock gives way, then the stage; below
/// 700 points the compact table holds. On a taller phone the stage grows.
struct WorkoutLayout: Equatable, Sendable {
    var bar: CGFloat
    var progress: CGFloat
    var name: CGFloat
    var offer: CGFloat
    var swap: CGFloat
    var line: CGFloat
    var row: CGFloat
    var numbers: CGFloat
    var dock: CGFloat
    var plate: CGFloat
    var plateCentre: CGFloat
    var person: CGFloat
    var feet: CGFloat
    var numberScale: CGFloat = 1
    var isCompact = false

    /// The leading edge of the plate, on every phone.
    static let plateLeading: CGFloat = 182
    static let dockHeight: CGFloat = 120

    init(height: CGFloat, safeTop: CGFloat, safeBottom: CGFloat) {
        guard height >= 700 else {
            self.init(
                bar: 22, progress: 70, name: 80, offer: 168, swap: 210, line: 254, row: 298, numbers: 348, dock: 528,
                plate: 184, plateCentre: 166, person: 158, feet: 79, numberScale: 0.8, isCompact: true
            )
            // Between the smallest phone and 700 the rest of the height goes above the dock.
            dock += max(0, min(24, height - safeBottom - 19 - Self.dockHeight - dock))
            return
        }
        let d = safeTop - 62
        self.init(
            bar: 58 + d, progress: 110 + d, name: 130 + d, offer: 272 + d, swap: 316 + d, line: 366 + d, row: 412 + d,
            numbers: 466 + d, dock: 698 + d, plate: 252, plateCentre: 244 + d, person: 216, feet: 108
        )
        /// How far the dock stands below its lowest place, 8 above the safe area.
        let over = dock + Self.dockHeight + 8 - (height - safeBottom)
        if over > 0 {
            let gap = min(24, over), rest = over - gap
            dock -= gap
            moveLower(by: -rest)
            guard rest > 0 else { return }
            let smaller = 252 - (rest + 8)
            person *= (216 - rest) / 216
            plate = smaller
            feet -= rest
            plateCentre -= rest / 2
        } else {
            // 14 points are free on the drawings (402 × 874). What is more goes to the stage, then above the dock.
            let extra = max(0, -over - 14)
            let grow = min(extra, 60)
            moveLower(by: grow)
            dock += extra - grow
            let scale = (252 + min(grow, 48)) / 252
            plate *= scale
            person *= scale
            feet *= scale
            plateCentre += grow / 2
        }
    }

    private init(
        bar: CGFloat, progress: CGFloat, name: CGFloat, offer: CGFloat, swap: CGFloat, line: CGFloat, row: CGFloat, numbers: CGFloat,
        dock: CGFloat, plate: CGFloat, plateCentre: CGFloat, person: CGFloat, feet: CGFloat, numberScale: CGFloat = 1, isCompact: Bool = false
    ) {
        self.bar = bar
        self.progress = progress
        self.name = name
        self.offer = offer
        self.swap = swap
        self.line = line
        self.row = row
        self.numbers = numbers
        self.dock = dock
        self.plate = plate
        self.plateCentre = plateCentre
        self.person = person
        self.feet = feet
        self.numberScale = numberScale
        self.isCompact = isCompact
    }

    private mutating func moveLower(by distance: CGFloat) {
        offer += distance
        swap += distance
        line += distance
        row += distance
        numbers += distance
        dock += distance
    }

    /// Larger text needs room for the name: the person shrinks to 160.
    func forLargerText() -> WorkoutLayout {
        guard person > 160 else { return self }
        var layout = self
        let scale = 160 / person
        layout.person = 160
        layout.plate *= scale
        layout.feet *= scale
        return layout
    }

    var stageSize: PlateStage.Size {
        PlateStage.Size(plate: plate, person: person, feet: feet, maxWidth: 236 * person / 216)
    }
}

extension View {
    /// Puts a view at a distance from the top edge of the screen, between the margins.
    func place(_ y: CGFloat) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.top, y)
    }
}
