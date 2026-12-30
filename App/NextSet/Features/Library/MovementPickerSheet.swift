import BodyMapKit
import LiftCore
import MotionKit
import SwiftUI

/// "Which looks closest?" (drawing 56): every figure of the app, narrowed to one part of the body, or no figure.
///
/// Identifiers for UI tests: `movementPicker.filter.<raw>`, `movementPicker.<movement id>`, `movementPicker.none`,
/// `sheet.close`.
struct MovementPickerSheet: View {
    let selection: String?
    let onPick: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var part: BodyPart

    init(muscleGroup: MuscleGroup, selection: String?, onPick: @escaping (String?) -> Void) {
        self.selection = selection
        self.onPick = onPick
        _part = State(initialValue: Self.part(of: muscleGroup))
    }

    /// The buttocks have no part of their own; their movements stand with the back of the thighs.
    static func part(of group: MuscleGroup) -> BodyPart {
        BodyPart.allCases.first { $0.groups.contains(group) } ?? .backThighs
    }

    private static func movements(of part: BodyPart) -> [Movement] {
        ExerciseVisual.choices.filter { movement in
            movement.primary.first.map { self.part(of: $0.group) == part } ?? false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader("Which looks closest?", second: "The person shows this movement.") { dismiss() }
                .padding(.horizontal, Theme.Spacing.margin)
            chips
                .padding(.top, Theme.Spacing.s)
            ScrollView {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                        count: dynamicTypeSize.isAccessibilitySize ? 1 : 3
                    ),
                    spacing: 16
                ) {
                    ForEach(Self.movements(of: part)) { movement in
                        cell(movement)
                    }
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.m)
            }
            QuietButton("No picture, only the muscle") {
                onPick(nil)
                dismiss()
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.s)
            .accessibilityIdentifier("movementPicker.none")
        }
        .background(Theme.surface)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .workoutColors(.petrol)
    }

    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(BodyPart.allCases.filter { !Self.movements(of: $0).isEmpty }) { choice in
                        let isSelected = choice == part
                        Button {
                            part = choice
                        } label: {
                            Text(verbatim: choice.displayName())
                                .typeStyle(.second)
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(isSelected ? WorkoutColors.petrol.text : Theme.ink)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(isSelected ? WorkoutColors.petrol.tint : Theme.soft, in: Capsule())
                        }
                        .buttonStyle(FadingButtonStyle())
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityIdentifier("movementPicker.filter.\(choice.rawValue)")
                        .id(choice)
                    }
                }
                .padding(.horizontal, Theme.Spacing.margin)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(part, anchor: .center) }
        }
    }

    private func cell(_ movement: Movement) -> some View {
        let isSelected = movement.id == selection
        return Button {
            onPick(movement.id)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                PersonCircle(ExerciseVisual(movement), size: 108, cornerRadius: 26)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .strokeBorder(WorkoutColors.petrol.plate, lineWidth: 3)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(WorkoutColors.petrol.onPlate, WorkoutColors.petrol.plate)
                                .padding(4)
                        }
                    }
                Text(verbatim: movement.name)
                    .typeStyle(.small)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(Text(verbatim: movement.name))
        .accessibilityIdentifier("movementPicker.\(movement.id)")
    }
}
