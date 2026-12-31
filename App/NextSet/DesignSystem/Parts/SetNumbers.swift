import SwiftUI

/// Weight and reps of a set in large digits with minus and plus below (docs/DESIGN.md 5.0 and 5.1).
///
/// ```swift
/// SetNumbers(
///     weight: .init("42.5", unit: "kg", name: "Weight", spoken: "42.5 kilograms"),
///     reps: .init("10", unit: "reps", name: "Repetitions", spoken: "10"),
///     onStep: { field, steps in … },          // steps is -1 or 1
///     onType: { field in … }                  // the number was tapped
/// )
/// ```
///
/// Both numbers have the same size: 104, less for long ones. They do not grow with Dynamic Type; at accessibility sizes
/// they stand in two rows between round buttons.
struct SetNumbers: View {
    enum Field: String, Sendable {
        case weight, reps
    }

    struct Number: Equatable, Sendable {
        /// The digits; "–" for a missing value, or words ("No weight").
        var text: String
        var unit: String
        /// What VoiceOver calls the number, and its value with the unit in full.
        var name: String
        var spoken: String
        var canDecrease: Bool

        /// - Parameter text: The digits as shown, "–" when the value is missing. Never 0 for a missing value.
        init(_ text: String, unit: String, name: String, spoken: String, canDecrease: Bool = true) {
            self.text = text
            self.unit = unit
            self.name = name
            self.spoken = spoken
            self.canDecrease = canDecrease
        }

        var digits: Int { text.filter(\.isNumber).count }
        var isWords: Bool { digits == 0 && text.count > 1 }
        var isMissing: Bool { digits == 0 && !isWords }
    }

    private let weight: Number
    private let reps: Number
    private let scale: CGFloat
    private let onStep: (Field, Int) -> Void
    private let onType: (Field) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameter scale: 0.8 on the compact table of small phones (docs/DESIGN.md 5.0).
    init(
        weight: Number, reps: Number, scale: CGFloat = 1,
        onStep: @escaping (Field, Int) -> Void, onType: @escaping (Field) -> Void
    ) {
        self.weight = weight
        self.reps = reps
        self.scale = scale
        self.onStep = onStep
        self.onType = onType
    }

    /// The size of both numbers: the smaller of what each needs.
    static func size(weight: Number, reps: Number, isLargeText: Bool = false) -> CGFloat {
        func fit(_ digits: Int) -> CGFloat {
            if isLargeText { return digits <= 2 ? 100 : digits == 3 ? 78 : 62 }
            return digits <= 2 ? 104 : digits == 3 ? 94 : 74
        }
        let ofReps: CGFloat = reps.digits >= 3 ? (isLargeText ? 78 : 84) : fit(reps.digits)
        return min(fit(weight.digits), ofReps)
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 2) {
                wideRow(.weight, weight)
                wideRow(.reps, reps)
            }
        } else {
            FlexRow(spacing: 14) {
                column(.weight, weight).flex(1.32)
                column(.reps, reps)
            }
        }
    }

    private func column(_ field: Field, _ number: Number) -> some View {
        VStack(spacing: 0) {
            Button { onType(field) } label: {
                VStack(spacing: 0) {
                    digits(number, size: Self.size(weight: weight, reps: reps) * scale)
                        .frame(height: scale < 1 ? 84 : 104)
                    Text(verbatim: number.unit)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(height: 22)
                        .padding(.top, -2)
                }
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .adjustable(number, field, onStep: onStep)
            StepperCapsule(canDecrease: number.canDecrease) { onStep(field, $0) }
                .padding(.top, 14)
        }
    }

    private func wideRow(_ field: Field, _ number: Number) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            round("minus", field, -1, number.canDecrease)
            Button { onType(field) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    digits(number, size: Self.size(weight: weight, reps: reps, isLargeText: true))
                    Text(verbatim: number.unit)
                        .font(.system(size: number.digits >= 4 ? 26 : 32, design: .rounded))
                        .foregroundStyle(Theme.sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, minHeight: 98)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .adjustable(number, field, onStep: onStep)
            round("plus", field, 1, true)
        }
    }

    @ViewBuilder
    private func digits(_ number: Number, size: CGFloat) -> some View {
        if number.isWords {
            Text(verbatim: number.text)
                .font(.system(size: 28, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
        } else {
            // Smaller sizes for a narrow column, instead of `minimumScaleFactor`: an iPhone measured the text at 0.7 of its
            // size and drew it in full, so the last digit was cut. For the same reason the digits do not roll.
            ViewThatFits(in: .horizontal) {
                ForEach([1, 0.92, 0.84, 0.76, 0.7] as [CGFloat], id: \.self) { part in
                    figure(number, size: size * part)
                }
            }
        }
    }

    private func figure(_ number: Number, size: CGFloat) -> some View {
        Text(verbatim: LTR.isolate(number.text))
            // The dash fills its width: with the letter spacing of the digits it loses its end.
            .typeStyle(number.isMissing ? TypeStyle(size: size, line: size, weight: .regular, growsWith: nil) : .setNumber(size))
            .foregroundStyle(number.isMissing ? Theme.sub : Theme.ink)
            .lineLimit(1)
            .fixedSize()
            // The digits stand in the middle of their line, as in the drawings.
            .offset(y: -0.05 * size)
    }

    private func round(_ symbol: String, _ field: Field, _ step: Int, _ isEnabled: Bool) -> some View {
        RepeatButton { onStep(field, step) } label: {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.faint)
                .frame(width: 68, height: 68)
                .background(Theme.soft, in: Circle())
        }
        .disabled(!isEnabled)
        .accessibilityHidden(true)
    }
}

private extension View {
    /// One adjustable element for VoiceOver: up and down is one step, a double tap types.
    func adjustable(_ number: SetNumbers.Number, _ field: SetNumbers.Field, onStep: @escaping (SetNumbers.Field, Int) -> Void) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: number.name))
            .accessibilityValue(Text(verbatim: number.spoken))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onStep(field, 1)
                case .decrement where number.canDecrease: onStep(field, -1)
                default: break
                }
            }
            .accessibilityIdentifier("setNumbers.\(field.rawValue)")
    }
}
