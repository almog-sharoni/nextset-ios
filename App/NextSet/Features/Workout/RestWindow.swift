import LiftCore
import SwiftUI

/// Changing the rest, on the block under the small clock (contract 3.4, 4.6): minus and plus beside it, six times, and for
/// how long the choice counts. A change is saved at once.
struct RestWindow: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    /// The set whose rest it is; the window stays with it.
    let setID: UUID

    /// "Always for …": chosen anew each time the window opens.
    @State private var isForGood = false
    @WordScale private var scale

    private static let times = [60, 90, 120, 150, 180, 240]

    private var block: PrintGeometry { places.block }
    private var setting: WorkoutModel.RestSetting? { model.restSetting(afterSet: setID) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            step(-1, symbol: "minus", label: WorkoutText.shorterRest(), id: "rest.less")
                .onGlass(x: PrintGeometry.windowStepInset - 35, y: block.smallClockRow - 35)
            step(1, symbol: "plus", label: WorkoutText.longerRest(), id: "rest.more")
                .onGlass(x: places.width - PrintGeometry.windowStepInset - 35, y: block.smallClockRow - 35)
            // Short times are on the left in every language.
            ForEach(Array(Self.times.enumerated()), id: \.element) { index, seconds in
                time(seconds)
                    .onGlass(
                        x: WorkoutPlaces.margin + Double(index % 3) * (block.windowTimeWidth + 8),
                        y: block.windowTimesTop + Double(index / 3) * (block.windowTimeHeight + 8)
                    )
            }
            if let setting { choice(setting).onGlass(x: WorkoutPlaces.margin, y: block.windowChoiceTop) }
        }
        .frame(width: places.width, height: places.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    private func step(_ steps: Int, symbol: String, label: String, id: String) -> some View {
        RepeatButton(isSteady: true) {
            model.changeRest(by: steps * RestLimits.step, afterSet: setID, always: isForGood)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: PrintGeometry.windowStepSize, height: PrintGeometry.windowStepSize)
                .background(Theme.page, in: Circle())
                .frame(width: 70, height: 70)
        }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(id)
    }

    private func time(_ seconds: Int) -> some View {
        let isChosen = setting?.seconds == seconds
        return Button {
            model.setRest(seconds, afterSet: setID, always: isForGood)
            Haptics.play(.selection, settings: model.services.settings)
        } label: {
            Text(verbatim: DurationText.clock(TimeInterval(seconds)))
                .font(.system(size: 18 * scale, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isChosen ? Theme.page : Theme.ink)
                .frame(width: block.windowTimeWidth, height: block.windowTimeHeight)
                .background(isChosen ? Theme.ink : Theme.page, in: Capsule())
                .overlay {
                    // On the black clock of a yellow workout the dark key would have no shape.
                    if isChosen { Capsule().strokeBorder(Theme.page.opacity(0.5), lineWidth: 1.5) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(WordButtonStyle())
        .accessibilityLabel(Text(verbatim: DurationText.spokenCountdown(TimeInterval(seconds))))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("rest.time.\(seconds)")
    }

    // MARK: Only now, or always

    private func choice(_ setting: WorkoutModel.RestSetting) -> some View {
        let first = (places.room - 6) * 0.31, second = places.room - 6 - first
        let always = alwaysText(setting, width: second - 20)
        return HStack(spacing: 0) {
            part(WorkoutText.onlyNow(), width: first, isChosen: !isForGood, id: "rest.onlyNow") { isForGood = false }
            part(always, width: second, isChosen: isForGood, id: "rest.always") {
                guard !isForGood else { return }
                isForGood = true
                model.setRest(setting.seconds, afterSet: setID, always: true)
            }
        }
        .padding(3)
        .frame(width: places.room, height: 44)
        .background(Theme.page, in: Capsule())
    }

    private func part(_ text: String, width: Double, isChosen: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.play(.selection, settings: model.services.settings)
        } label: {
            Text(verbatim: text)
                .font(.system(size: WordFit.size(text, 15 * scale, weight: .medium, in: width - 16), weight: .medium, design: .rounded))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isChosen ? Theme.page : Theme.ink)
                .frame(width: width, height: 38)
                .background(isChosen ? Theme.ink : .clear, in: Capsule())
                // The whole height of the row takes the finger.
                .frame(height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(WordButtonStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    /// "Always for Chest Press Machine", or shorter when that does not fit at its full size.
    private func alwaysText(_ setting: WorkoutModel.RestSetting, width: Double) -> String {
        if let workout = model.workout, let entry = model.location(ofSet: setID)?.entry,
           RestTimerRules.supersetMembers(of: entry.id, in: workout).count > 1 {
            return WorkoutText.alwaysForBoth()
        }
        let long = WorkoutText.always(for: setting.exerciseName)
        return WordFit.width(long, size: 15 * scale, weight: .medium) <= width ? long : WorkoutText.alwaysForThisExercise()
    }
}
