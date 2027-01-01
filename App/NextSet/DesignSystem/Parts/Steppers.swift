import LiftData
import SwiftUI

/// A button that repeats while it is held: after 0.42 s eight times a second, after another second sixteen times. Every
/// step gives the selection haptic. It leaves scrolling alone. `isSteady`: always every 0.115 s, for steps that are large.
struct RepeatButton<Label: View>: View {
    private let isSteady: Bool
    private let action: () -> Void
    private let label: Label

    @Environment(SharedSettings.self) private var settings: SharedSettings?
    @State private var hold: Task<Void, Never>?
    @State private var didRepeat = false

    init(isSteady: Bool = false, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.isSteady = isSteady
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button {
            // The finger was lifted. After a hold everything has happened already.
            if !didRepeat { step() }
            didRepeat = false
        } label: {
            label
        }
        .buttonStyle(HoldButtonStyle { isPressed in
            hold?.cancel()
            hold = nil
            guard isPressed else { return }
            didRepeat = false
            hold = Task {
                try? await Task.sleep(for: .milliseconds(420))
                var steps = 0
                while !Task.isCancelled {
                    didRepeat = true
                    step()
                    steps += 1
                    try? await Task.sleep(for: .milliseconds(isSteady ? 115 : steps < 8 ? 125 : 62))
                }
            }
        })
        .onDisappear { hold?.cancel() }
    }

    private func step() {
        action()
        Haptics.play(.selection, settings: settings)
    }
}

private struct HoldButtonStyle: ButtonStyle {
    let onPress: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.45 : 1)
            .onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
    }
}

/// The large minus and plus under a number: a capsule of 52.
///
/// ```swift
/// StepperCapsule(canDecrease: reps > 1) { steps in reps += steps }      // steps is -1 or 1
/// ```
///
/// Hidden from VoiceOver: the number above it is adjustable.
struct StepperCapsule: View {
    var canDecrease = true
    var canIncrease = true
    let onStep: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            half("minus", -1, canDecrease)
            Rectangle().fill(Theme.sub.opacity(0.3)).frame(width: 1, height: 22)
            half("plus", 1, canIncrease)
        }
        .frame(height: Theme.Size.stepper)
        .background(Theme.soft, in: Capsule())
        .accessibilityHidden(true)
    }

    private func half(_ symbol: String, _ step: Int, _ isEnabled: Bool) -> some View {
        RepeatButton { onStep(step) } label: {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.faint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .disabled(!isEnabled)
    }
}

/// A row of a form with a number: label, then minus, value and plus. The one part for sets, fewest reps, most reps, rest
/// and step (docs/DESIGN.md 4.2 StepperRow).
///
/// ```swift
/// StepperRow("Rest", value: "2:30", spokenValue: "2 minutes 30", canDecrease: rest > 0) { steps in
///     rest += Double(steps) * 15
/// } onType: { isTyping = true }
/// ```
struct StepperRow: View {
    private let label: Text
    private let value: String
    private let spokenValue: String?
    private let canDecrease: Bool
    private let canIncrease: Bool
    private let onStep: (Int) -> Void
    private let onType: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.stepperFill) private var fill

    /// - Parameters:
    ///   - value: The number as it is shown, with a short unit when it needs one: "2.5 kg".
    ///   - spokenValue: The same for VoiceOver, with the unit in full.
    ///   - onStep: Gets -1 or 1.
    ///   - onType: Tapping the value; leave it out when it cannot be typed.
    init(
        _ label: LocalizedStringResource, value: String, spokenValue: String? = nil, canDecrease: Bool = true, canIncrease: Bool = true,
        onStep: @escaping (Int) -> Void, onType: (() -> Void)? = nil
    ) {
        self.label = Text(label)
        self.value = value
        self.spokenValue = spokenValue
        self.canDecrease = canDecrease
        self.canIncrease = canIncrease
        self.onStep = onStep
        self.onType = onType
    }

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            label
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                half("minus", -1, canDecrease)
                Button { onType?() } label: {
                    Text(verbatim: LTR.isolate(value))
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(onType != nil)
                half("plus", 1, canIncrease)
            }
            .frame(width: dynamicTypeSize.isAccessibilitySize ? 280 : 164)
            .frame(minHeight: 44)
            .background(fill, in: Capsule())
        }
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: spokenValue ?? value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where canIncrease: onStep(1)
            case .decrement where canDecrease: onStep(-1)
            default: break
            }
        }
        .accessibilityAction { onType?() }
    }

    private func half(_ symbol: String, _ step: Int, _ isEnabled: Bool) -> some View {
        RepeatButton { onStep(step) } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.faint)
                .frame(width: 46, height: 44)
        }
        .disabled(!isEnabled)
    }
}

extension EnvironmentValues {
    /// The capsule of a ``StepperRow``: `soft`, or `page` for a row that lies on a `soft` card of a sheet.
    @Entry var stepperFill: Color = Theme.soft
}
