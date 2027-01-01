import LiftCore
import LiftData
import SwiftUI

// What the page of the workout, its list and the past workouts share.

extension WorkoutModel {
    /// "Seat 4", as it was entered; a number alone gets the word.
    func seat(of entry: WorkoutExerciseRecord) -> String? {
        guard let text = entry.machine?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
        else { return nil }
        guard text.allSatisfy(\.isNumber) else { return text }
        return String(localized: "Seat \(text)", bundle: .appLanguage, comment: "Setting of a machine: the number of the seat")
    }
}

extension WorkoutModel.Offer {
    func title(unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        switch self {
        case .goUp(let weight):
            String(localized: "Go up to \(WorkoutWords.weight(weight, unit: unit, language: language))", bundle: language.bundle, comment: "Button: take a heavier weight")
        case .tooHeavy(let weight):
            String(localized: "Too heavy? \(WorkoutWords.weight(weight, unit: unit, language: language))", bundle: language.bundle, comment: "Button: take a lighter weight")
        case .back(let weight, let reps):
            // The weight alone: with the repetitions the line runs over the plate.
            String(localized: "Back to \(weight == nil ? reps.map { RepsText.count($0, language: language) } ?? Formatting.blank : WorkoutWords.weight(weight, unit: unit, language: language))", bundle: language.bundle, comment: "Button: take the weight of last time again")
        case .offTheFloor:
            String(localized: "Swap for one off the floor", bundle: language.bundle, comment: "Button on an easy day: an exercise that needs no lying on the floor")
        }
    }

    var symbol: String {
        switch self {
        case .goUp: "arrow.up"
        case .tooHeavy: "arrow.down"
        case .back: "arrow.uturn.backward"
        case .offTheFloor: "arrow.right.arrow.left"
        }
    }
}

extension SetNumbers {
    /// The numbers of a set with the words for its exercise: "kg in each hand", "No weight".
    static func make(
        _ set: SetRecord, exercise: ExerciseRecord?, unit: WeightUnit, scale: CGFloat = 1,
        onStep: @escaping (Field, Int) -> Void, onType: @escaping (Field) -> Void
    ) -> SetNumbers {
        let isBare = exercise?.equipment == .bodyweight && (set.weightKg ?? 0) == 0
        return SetNumbers(
            weight: Number(
                isBare ? WorkoutWords.noWeight() : Formatting.weight(kilograms: set.weightKg, in: unit),
                unit: isBare ? "" : WorkoutWords.unitLine(unit, load: exercise?.loadType ?? .total),
                name: String(localized: "Weight of a set", bundle: .appLanguage, comment: "VoiceOver and keypad: the weight that is lifted in a set"),
                spoken: WorkoutWords.spokenWeight(set.weightKg, exercise: exercise, unit: unit),
                canDecrease: (set.weightKg ?? 0) > 0
            ),
            reps: Number(
                RepsText.value(set.reps), unit: String(localized: "reps", bundle: .appLanguage, comment: "Unit under the number of repetitions"),
                name: String(localized: "Repetitions", bundle: .appLanguage, comment: "Name of the number of repetitions"),
                spoken: RepsText.spoken(set.reps), canDecrease: (set.reps ?? 0) > 0
            ),
            scale: scale, onStep: onStep, onType: onType
        )
    }
}

/// Picture, title, second line.
struct WorkoutHead: View {
    let exercise: ExerciseRecord?
    let title: String
    let titleStyle: TypeStyle
    let second: String
    let size: CGFloat

    var body: some View {
        HStack(spacing: 14) {
            if let exercise { PersonCircle(ExerciseVisual(exercise), size: size) }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title)
                    .typeStyle(titleStyle)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: second)
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .lineLimit(2)
            }
            .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A round button of the glass bar.
struct GlassButton: View {
    let systemImage: String
    let label: LocalizedStringResource
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .glassEffect(.regular, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(id)
    }
}

/// A capsule of the glass bar.
struct GlassTextButton: View {
    private let title: LocalizedStringResource
    private let systemImage: String
    private let isDestructive: Bool
    private let id: String
    private let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: LocalizedStringResource, systemImage: String, isDestructive: Bool = false, id: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.id = id
        self.action = action
    }

    var body: some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage).font(.system(size: 15, weight: .medium))
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(title)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isDestructive ? Theme.destructive : Theme.ink)
            .padding(.horizontal, 15)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Capsule())
            .glassEffect(.regular, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(id)
    }
}
