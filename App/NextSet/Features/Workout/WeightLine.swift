import LiftCore
import LiftData
import SwiftUI

/// What stands on the block: the weight of the set that is done or comes next, the marks of its sets, and in the rest
/// before another exercise that exercise. It moves with the block, so the block draws it (`PrintBlock`, `standing`).
///
/// Its frame ends at the edge of the block and begins at the top of the glass.
struct WeightLine: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    let picture: WorkoutPicture
    let marks: MarksLayout
    /// The weight is being changed: it stands in the middle, minus and plus beside it.
    @Binding var isEditing: Bool

    @WordScale private var scale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workoutColors) private var colors

    private var block: PrintGeometry { places.block }
    private var isRightToLeft: Bool { layoutDirection == .rightToLeft }
    private var hasWeight: Bool { picture.weight != nil }
    /// A set was saved and the weight of the next one is still not known: a dash would be overlooked. In the rest the word
    /// stands under the printed number.
    private var asksForWeight: Bool {
        picture.scene == .lifting && picture.weight?.number == nil && picture.marks.contains { $0.reps != nil }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // While the weight is changed nothing else stands in this line, for an eye, a finger and VoiceOver alike.
            if !isEditing {
                Group {
                    if let next = picture.next {
                        if !places.isLargeText { nextFigure(next) }
                        nextName(next)
                    } else if !picture.marks.isEmpty {
                        marksView
                    }
                }
                .transition(.opacity)
            }
            if let weight = picture.weight {
                weightView(weight)
                if isEditing { steppers.transition(.opacity) }
            }
        }
        .frame(width: places.width, height: block.edge, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .timingCurve(0.2, 0.95, 0.25, 1, duration: 0.3), value: isEditing)
    }

    // MARK: The weight

    private struct WeightPlace {
        var digits: Double
        var size: Double
        var unitSize: Double
        /// Digits, gap and unit.
        var width: Double
        /// The middle of the digits.
        var middle: Double
        /// From the side where reading begins to the unit.
        var unitInset: Double
        /// The side where reading begins to the first digit.
        var inset: Double
    }

    private func place(of weight: WorkoutPicture.Weight) -> WeightPlace {
        let unitSize = 24 * scale, gap = 7.0
        let unit = Double(WordFit.width(weight.unit, size: unitSize))
        let room = isEditing ? places.width - 2 * (WorkoutPlaces.margin + 56 + 8) : places.room - (picture.next == nil ? 60 : places.nextFigure.width)
        let one = weight.number.map { NumberFace.width(of: $0) } ?? 0.58
        let size = min(block.weightSize, (room - gap - unit) / one)
        let digits = one * size, width = digits + gap + unit
        let inset = isEditing ? (places.width - width) / 2 : WorkoutPlaces.margin
        return WeightPlace(
            digits: digits, size: size, unitSize: unitSize, width: width,
            middle: isRightToLeft ? places.width - inset - digits / 2 : inset + digits / 2, unitInset: inset + digits + gap, inset: inset
        )
    }

    private func weightView(_ weight: WorkoutPicture.Weight) -> some View {
        let place = place(of: weight)
        // In the rest before another exercise its name stands right above; the target begins below it.
        let top = picture.next == nil ? places.weightRow - 30 : block.weightTop
        let question = WorkoutText.whichWeight()
        let wide = asksForWeight ? Double(WordFit.width(question, size: 20 * scale, weight: .semibold)) : place.width
        let width = max(wide + 34, 110), height = block.edge - top - 1
        return ZStack(alignment: .topLeading) {
            if asksForWeight {
                Text(verbatim: question)
                    .font(.system(size: 20 * scale, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .foregroundStyle(colors.text)
                    .onLine(block.weightBase, width: places.width, inset: WorkoutPlaces.margin)
                    .transition(.opacity)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            } else {
                digits(weight, place)
                unit(weight, place)
            }
            Button {
                // Minus and plus have nothing to begin at while the weight is not known.
                if isEditing || weight.number == nil { model.openKeypad() } else { isEditing = true }
            } label: {
                Color.clear.frame(width: width, height: height).contentShape(.rect)
            }
            .buttonStyle(WordButtonStyle())
            .accessibilityLabel(Text(verbatim: WorkoutText.weight()))
            .accessibilityValue(Text(verbatim: asksForWeight ? question : weight.spoken))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.step(.weight, by: 1)
                case .decrement: model.step(.weight, by: -1)
                @unknown default: break
                }
            }
            .accessibilityAction { model.openKeypad() }
            .accessibilityIdentifier("workout.weight")
            .accessibilitySortPriority(60)
            .padding(.leading, max(place.inset - 12, 0))
            .frame(width: places.width, alignment: .leading)
            .offset(y: top)
        }
    }

    @ViewBuilder
    private func digits(_ weight: WorkoutPicture.Weight, _ place: WeightPlace) -> some View {
        if let number = weight.number {
            NumberShape(outline: NumberFace.path(number, size: place.size))
                .fill(Theme.ink)
                .frame(width: 1, height: 1)
                .onGlass(x: place.middle - 0.5, y: block.weightBase - 0.364 * place.size - 0.5)
                .id(number)
                .transition(.opacity.animation(.easeOut(duration: 0.1)))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        } else {
            // Not known: a dash where the digits would stand.
            Capsule()
                .fill(Theme.ink)
                .frame(width: place.digits, height: 5)
                .onGlass(x: place.middle - place.digits / 2, y: places.weightRow - 2.5)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private func unit(_ weight: WorkoutPicture.Weight, _ place: WeightPlace) -> some View {
        let detail = isEditing ? nil : weight.detail
        // Beside the unit when that leaves room for the marks, else below it, and the unit one line higher.
        let detailWidth = detail.map { Double(WordFit.width($0, size: 15 * scale)) } ?? 0
        let end = picture.next == nil ? marks.maxX - marks.minX + WorkoutPlaces.margin + 16 : places.nextFigure.width + 20
        let isBeside = WorkoutPlaces.margin + place.width + 6 + detailWidth <= places.width - end
        return ZStack(alignment: .topLeading) {
            Text(verbatim: weight.unit)
                .font(.system(size: place.unitSize, design: .rounded))
                .foregroundStyle(Theme.sub)
                .onLine(block.weightBase - (detail != nil && !isBeside ? 19 * scale : 0), width: places.width, inset: place.unitInset)
            if let detail {
                Text(verbatim: detail)
                    .font(.system(size: 15 * scale, design: .rounded))
                    .foregroundStyle(Theme.sub)
                    .onLine(block.weightBase, width: places.width, inset: isBeside ? WorkoutPlaces.margin + place.width + 6 : place.unitInset)
                    .transition(.opacity)
            }
        }
        .lineLimit(1)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var steppers: some View {
        ZStack(alignment: .topLeading) {
            stepper(-1, symbol: "minus", label: WorkoutText.lessWeight(), id: "workout.weight.less").offset(x: WorkoutPlaces.margin - 7)
            stepper(1, symbol: "plus", label: WorkoutText.moreWeight(), id: "workout.weight.more")
                .offset(x: places.width - WorkoutPlaces.margin - 56 - 7)
        }
        .frame(width: places.width, alignment: .topLeading)
        // Less is on the left in every language, as on the dial.
        .environment(\.layoutDirection, .leftToRight)
        .offset(y: places.weightRow - 35)
    }

    private func stepper(_ steps: Int, symbol: String, label: String, id: String) -> some View {
        RepeatButton(isSteady: true) { model.step(.weight, by: steps) } label: {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: 56, height: 56)
                .background(Theme.soft, in: Circle())
                .frame(width: 70, height: min(70, block.edge - places.weightRow + 35))
        }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(id)
        .accessibilitySortPriority(59)
    }

    // MARK: The marks

    private var marksView: some View {
        let done = picture.marks.filter { $0.reps != nil }
        let zone = zoneOfMarks
        return ZStack(alignment: .topLeading) {
            ForEach(marks.places) { place in
                Group {
                    if let reps = place.reps {
                        // Small digits: the colour of words, which is darker than that of the large printed number.
                        NumberShape(outline: NumberFace.path(String(reps), size: MarksLayout.digits)).fill(colors.text)
                    } else {
                        Capsule()
                            .fill(place.isDone ? colors.plate : Theme.faint)
                            .strokeBorder(place.isDone ? colors.plateEdge : .clear, lineWidth: 1)
                            .frame(width: place.width, height: MarksLayout.height)
                    }
                }
                .frame(width: 1, height: 1)
                .offset(x: place.x - 0.5, y: place.y - 0.5)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            Button {
                if let newest = done.last { model.openPage(.changeSet(setID: newest.id)) } else { model.isListOpen = true }
            } label: {
                Color.clear.frame(width: zone.width, height: zone.height).contentShape(.rect)
            }
            .buttonStyle(WordButtonStyle())
            .accessibilityLabel(Text(verbatim: WorkoutText.marks(done: done.count, of: picture.marks.count)))
            .accessibilityValue(Text(verbatim: done.compactMap(\.reps).map(String.init).joined(separator: ", ")))
            .accessibilityIdentifier("workout.marks")
            .accessibilitySortPriority(58)
            .offset(x: zone.minX, y: zone.minY)
        }
        .frame(width: places.width, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The whole row, at least 88 × 44, and never under the weight.
    private var zoneOfMarks: CGRect {
        let width = max(marks.maxX - marks.minX + 24, 88), height = block.edge - places.weightRow + 30 - 1
        return CGRect(x: isRightToLeft ? 12 : places.width - 12 - width, y: places.weightRow - 30, width: width, height: height)
    }

    // MARK: The next exercise

    private func nextName(_ next: WorkoutPicture.Exercise) -> some View {
        let room = places.room - (places.isLargeText ? 0 : places.nextFigure.width + 8) - 17
        let size = max(WordFit.size(next.name, 17 * scale, weight: .medium, in: room), 17)
        let zone = places.nextZone(hasWeight: hasWeight), line = size * 1.33
        return Button { model.isListOpen = true } label: {
            HStack(spacing: 5) {
                Text(verbatim: LTR.isolate(next.name))
                    .font(.system(size: size, weight: .medium, design: .rounded))
                    .tracking(-0.1)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).opacity(0.55).padding(.top, 2)
            }
            .foregroundStyle(Theme.ink)
            .frame(height: line)
            .padding(.top, max(places.nextTop(hasWeight: hasWeight) - zone, 0))
            .frame(height: 44, alignment: .top)
            .padding(.horizontal, 14)
        }
        .buttonStyle(WordButtonStyle())
        .accessibilityLabel(Text(verbatim: WorkoutText.nextExercise(next.name)))
        .accessibilityShowsLargeContentViewer { Text(verbatim: LTR.isolate(next.name)) }
        .accessibilityIdentifier("workout.next")
        .accessibilitySortPriority(70)
        .frame(maxWidth: room + 17 + 28, alignment: .leading)
        .frame(width: places.width - 20, alignment: .leading)
        .padding(.leading, 10)
        .frame(width: places.width, alignment: .leading)
        .offset(y: zone)
    }

    @ViewBuilder
    private func nextFigure(_ next: WorkoutPicture.Exercise) -> some View {
        if let exercise = model.library[next.exerciseID] {
            let size = places.nextFigure
            PersonView(ExerciseVisual(exercise), height: size.height, maxWidth: size.width)
                .contentShape(.rect)
                .onTapGesture { model.isListOpen = true }
                .frame(width: places.width - 2 * 20, height: size.height, alignment: .bottomTrailing)
                .padding(.horizontal, 20)
                .offset(y: block.edge - size.height)
                .id(next.entryID)
        }
    }
}
