import SwiftUI

/// One set in the row of chips.
struct SetChip: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        /// Not done yet.
        case waiting
        /// The set the numbers belong to.
        case current
        /// Done. `isUnanswered` adds the small "?".
        case done(isUnanswered: Bool)
    }

    let id: UUID
    /// The number of a normal set (warm-ups are not counted), or the letter of its kind: "W", "D", "F".
    var mark: String
    var state: State
    /// What VoiceOver reads: "Set 1, done, 45 kilograms, 11 repetitions, 2 more possible".
    var spoken: String

    init(id: UUID, mark: String, state: State, spoken: String) {
        self.id = id
        self.mark = mark
        self.state = state
        self.spoken = spoken
    }
}

/// The sets of an exercise as chips, and a plus at the end (docs/DESIGN.md 4.2 SetChip).
///
/// ```swift
/// SetChipRow(chips) { id in
///     open(id)                                   // a done or a waiting set was tapped
/// } menu: { id in
///     Button("Warm-up") { … }                    // the menu of the current set, and of any set that is held
/// } add: {
///     Button("Another set") { … }
/// }
/// ```
///
/// With more sets than fit the row scrolls and keeps the current one visible.
struct SetChipRow<SetMenu: View, AddMenu: View>: View {
    private let chips: [SetChip]
    private let onTap: (UUID) -> Void
    private let menu: (UUID) -> SetMenu
    private let add: AddMenu

    @Environment(\.workoutColors) private var colors

    init(
        _ chips: [SetChip], onTap: @escaping (UUID) -> Void,
        @ViewBuilder menu: @escaping (UUID) -> SetMenu, @ViewBuilder add: () -> AddMenu
    ) {
        self.chips = chips
        self.onTap = onTap
        self.menu = menu
        self.add = add()
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At accessibility sizes the chips are as high as the answers whose place they take.
    private var side: CGFloat { dynamicTypeSize.isAccessibilitySize ? 60 : 44 }

    private var current: UUID? { chips.first { $0.state == .current }?.id }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Spacing.xs) {
                    ForEach(chips) { chip in
                        chipView(chip).id(chip.id)
                    }
                    Menu {
                        add
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: side * 0.41, weight: .medium))
                            .foregroundStyle(Theme.sub)
                            .frame(width: side, height: side)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Add a set", comment: "VoiceOver: the plus after the sets of an exercise"))
                    .accessibilityIdentifier("setChips.add")
                }
                .frame(height: side + 4)
                // Room for the "?" at the corner of the last chip.
                .padding(.horizontal, Theme.Spacing.margin)
            }
            .scrollIndicators(.hidden)
            // The "?" at a corner stands a little above the row.
            .scrollClipDisabled()
            .scrollBounceBehavior(.basedOnSize)
            .padding(.horizontal, -Theme.Spacing.margin)
            .onChange(of: current, initial: true) { _, id in
                if let id { reader.scrollTo(id, anchor: .center) }
            }
        }
        .frame(height: side + 4)
    }

    @ViewBuilder
    private func chipView(_ chip: SetChip) -> some View {
        Group {
            if chip.state == .current {
                Menu {
                    menu(chip.id)
                } label: {
                    label(chip)
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Opens the menu", comment: "VoiceOver hint of the chip of the current set"))
            } else {
                Button { onTap(chip.id) } label: { label(chip) }
                    .buttonStyle(FadingButtonStyle())
                    .contextMenu { menu(chip.id) }
            }
        }
        .accessibilityLabel(Text(verbatim: chip.spoken))
        .accessibilityIdentifier("setChip.\((chips.firstIndex(of: chip) ?? 0) + 1)")
    }

    private func label(_ chip: SetChip) -> some View {
        SetChipLabel(chip: chip, colors: colors)
    }
}

/// The look of one chip.
struct SetChipLabel: View {
    let chip: SetChip
    let colors: WorkoutColors

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var side: CGFloat { dynamicTypeSize.isAccessibilitySize ? 60 : 44 }

    var body: some View {
        Group {
            switch chip.state {
            case .waiting:
                Text(verbatim: chip.mark)
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.sub)
                    .frame(width: side, height: side)
                    .overlay { Circle().strokeBorder(Theme.faint, lineWidth: 1.5) }
            case .current:
                HStack(spacing: 2) {
                    Text(verbatim: chip.mark)
                    Image(systemName: "chevron.down")
                        .font(.system(size: side * 10 / 44, weight: .bold))
                }
                .fontWeight(.semibold)
                .foregroundStyle(colors.text)
                .padding(.leading, 3)
                .frame(width: side + 16, height: side)
                .background(colors.tint, in: Capsule())
                .overlay { Capsule().strokeBorder(colors.edge, lineWidth: 2) }
            case .done(let isUnanswered):
                Image(systemName: "checkmark")
                    .font(.system(size: side * 15 / 44, weight: .bold))
                    .foregroundStyle(colors.text)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity))
                    .frame(width: side, height: side)
                    .background(Theme.soft, in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if isUnanswered {
                            Text(verbatim: "?")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(colors.text)
                                .frame(width: 19, height: 19)
                                .background(Theme.page, in: Circle())
                                .overlay { Circle().strokeBorder(colors.edge, lineWidth: 1.5) }
                                .offset(x: 4, y: -3)
                        }
                    }
            }
        }
        .font(.system(size: side * 16 / 44, design: .rounded))
        .contentShape(Capsule())
    }
}
