import LiftCore
import LiftData
import SwiftUI

/// [91]: the workout with an accessibility text size. No person; reason, offer and swap are the first entries of "…".
struct WorkoutLargeTextView: View {
    let model: WorkoutModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isQuestionFocused: Bool

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .onChange(of: model.question?.set.id) { _, id in
            if id != nil { isQuestionFocused = true }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            WorkoutTopBar(model: model)
            ExerciseBars(parts: model.entries.map { entry in
                let sets = entry.countedSets
                return sets.isEmpty ? 0 : Double(sets.count(where: \.isDone)) / Double(sets.count)
            }, current: model.currentIndex)
            .padding(.top, 10)
            Text(verbatim: LTR.isolate(model.currentExercise?.name ?? WorkoutWords.missingExercise))
                .font(.system(size: 38, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("workout.exerciseName")
                .accessibilityAction(named: Text("Next exercise", comment: "VoiceOver action")) { model.swipe(1) }
                .accessibilityAction(named: Text("Previous exercise", comment: "VoiceOver action")) { model.swipe(-1) }
            WorkoutLine(model: model)
                .padding(.top, 8)
                .accessibilityFocused($isQuestionFocused)
            Group {
                if model.question != nil {
                    AnswerRow { model.answer($0) } onSkip: { model.answer(nil) }
                } else {
                    WorkoutSetChips(model: model)
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 6)
            if model.isAllDone {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Text(verbatim: AllDone.title(count: model.countedSets.done))
                        .font(.system(size: 34, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .accessibilityIdentifier("workout.allDone")
                    TextButton("Add exercise", systemImage: "plus") { model.sheet = .addExercise }
                }
                .padding(.vertical, Theme.Spacing.m)
            } else {
                WorkoutNumbers(model: model)
            }
            Spacer(minLength: 6)
            WorkoutLargeDock(model: model)
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.bottom, 4)
        .animation(Theme.Motion.exerciseChange(reduceMotion: true), value: model.entryID)
    }
}

/// The button as a capsule, the ring as a bar under it, then time, "+30 s" and "Skip".
private struct WorkoutLargeDock: View {
    let model: WorkoutModel

    @Environment(AppServices.self) private var services

    var body: some View {
        let state = services.restTimer.state
        TimelineView(.periodic(from: state?.startDate ?? Date(timeIntervalSinceReferenceDate: 0), by: state == nil ? 3_600 : 1)) { _ in
            let rest = model.rest
            VStack(spacing: 6) {
                WorkoutMainButton(model: model, rest: rest)
                HStack(spacing: Theme.Spacing.m) {
                    switch rest {
                    case .waiting(let seconds):
                        if let seconds {
                            Text("Then rest \(DurationText.clock(TimeInterval(seconds)))", comment: "Under the button of the workout: the rest that follows, 2:30")
                                .foregroundStyle(Theme.sub)
                                .accessibilityIdentifier("workout.thenRest")
                        }
                    case .running(let state):
                        Text(verbatim: DurationText.clock(TimeInterval(state.secondsRemaining(at: services.now()))))
                            .font(.system(size: 44, design: .rounded).monospacedDigit())
                            .accessibilityLabel(Text("Rest", comment: "VoiceOver label of the time left on the rest timer"))
                            .accessibilityValue(Text(verbatim: DurationText.spokenCountdown(TimeInterval(state.secondsRemaining(at: services.now())))))
                            .accessibilityIdentifier("workout.rest")
                    case .over:
                        Text("Rest over", comment: "Rest timer bar: the rest time has passed")
                            .accessibilityIdentifier("workout.restOver")
                    }
                    Spacer(minLength: 0)
                    if case .waiting = rest {} else {
                        Button { model.addRest() } label: {
                            Text("+30 s", comment: "Button: 30 seconds more rest").minimumHitTarget()
                        }
                        .buttonStyle(FadingButtonStyle())
                        .accessibilityLabel(Text("30 seconds more", comment: "VoiceOver: adds time to the rest"))
                        .accessibilityIdentifier("workout.rest.add")
                    }
                    if case .running = rest {
                        Button { model.skipRest() } label: {
                            Text("Skip", comment: "Button: end the rest").minimumHitTarget()
                        }
                        .buttonStyle(FadingButtonStyle())
                        .accessibilityIdentifier("workout.rest.skip")
                    }
                }
                .font(.system(size: 32, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minHeight: 52)
            }
        }
    }
}
