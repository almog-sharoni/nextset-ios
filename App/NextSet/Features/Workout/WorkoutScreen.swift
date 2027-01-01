import LiftCore
import LiftData
import SwiftUI

/// The open workout: one large number. A tap on it saves the set, the number is printed on the page, and the block becomes
/// the clock of the rest (docs/DESIGN.md 5).
struct WorkoutScreen: View {
    @Bindable var model: WorkoutModel

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if model.entries.isEmpty {
                EmptyWorkoutView(model: model)
            } else {
                WorkoutPageView(model: model)
            }
            if isTypingHere {
                WorkoutTypingView(model: model)
                    // Also behind the keypad: its glass shows what is under it.
                    .background { Theme.page.ignoresSafeArea() }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isTypingHere)
        .phoneSizeForTests()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.workout")
        .keepsScreenAwake()
        .workoutColors(WorkoutColors(hex: model.workout?.colorHex ?? ""))
        // The only sheet of this screen: everything else is a page in it, so no sheet waits for another one to close.
        .sheet(isPresented: $model.isListOpen) { WorkoutListSheet(model: model) }
        .alert(
            Text(verbatim: model.failure?.title ?? ""),
            isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } }),
            presenting: model.failure
        ) { failure in
            Button(action: failure.retry) {
                Text("Try again", comment: "Button of an error message")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: { _ in
            Text("Saving went wrong. Your other sets are safe.", comment: "Message: a change in the workout was not saved")
        }
        .alert(Text("Discard this workout?", comment: "Question before the open workout is deleted"), isPresented: $model.asksToDiscard) {
            Button(role: .destructive) { model.discard() } label: {
                Text("Discard workout", comment: "Button: delete the open workout")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: {
            Text(verbatim: discardMessage)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.keepTypedInBackground() }
        }
    }

    /// The keypad for the weight on the page; "Change a set" has its own in the sheet.
    private var isTypingHere: Bool { model.typing != nil && !model.isListOpen }

    private var discardMessage: String {
        let count = model.countedSets.done
        switch count {
        case 0 where model.hasDoneWarmup:
            return String(localized: "The warm-up will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted: only a warm-up is done")
        case 0 where model.hasSomethingToSave:
            return String(localized: "The walk or run will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted: no set is done")
        case 0: return String(localized: "Nothing is ticked yet.", bundle: .appLanguage, comment: "Question before the open workout is deleted: no set is done")
        case 1: return String(localized: "1 set will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted")
        default: return String(localized: "\(count) sets will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted")
        }
    }
}

/// A workout without an exercise: "Train without a plan", or everything was left out.
private struct EmptyWorkoutView: View {
    let model: WorkoutModel

    @State private var didOffer = false

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            // The list has everything else: walks, the note, the end.
            Button { model.isListOpen = true } label: {
                HStack(spacing: 6) {
                    Text(verbatim: LTR.isolate(model.workout?.name ?? "")).typeStyle(.heading).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).opacity(0.55)
                }
                .foregroundStyle(Theme.ink)
                .frame(minHeight: 44)
            }
            .buttonStyle(WordButtonStyle())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("workout.exerciseName")
            Spacer()
            EmptyHint("What are we training?", action: "Add exercise") { model.openPage(.addExercise) }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .onAppear {
            // "Train without a plan" opens the library at once.
            guard !didOffer, model.workout?.cardio.isEmpty == true, model.workout?.planDayID == nil else { return }
            didOffer = true
            model.openPage(.addExercise)
        }
    }
}
