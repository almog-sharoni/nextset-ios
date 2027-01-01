import LiftCore
import LiftData
import SwiftUI

/// After the last set (contract 7): the colour stays, and everything that was done stands on it. The question of the last
/// set is asked here, because no rest follows it.
struct WorkoutSummaryView: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    let picture: WorkoutPicture
    let onUndo: () -> Void

    @WordScale private var scale
    @Environment(\.workoutColors) private var workoutColors
    /// The tap that saved the last set must not finish the workout.
    @State private var wakes = Date().addingTimeInterval(1.5)

    private var colors: PrintColors { PrintColors(workoutColors) }
    private var block: PrintGeometry { places.block }
    private var workout: WorkoutRecord? { model.workout }

    /// The set that is asked about: the one that ended the workout, no other.
    private var asked: WorkoutLogic.SetLocation? {
        guard let question = model.question, question.set.id == picture.printedID else { return nil }
        return question
    }

    var body: some View {
        let listTop = places.summaryTop + places.summarySize * 1.13 + 28 * scale + 14
        let listEnd = places.height - places.finishHeight - (asked == nil ? 0 : questionHeight)
        ZStack(alignment: .topLeading) {
            WorkoutPageTop(model: model, places: places, picture: picture, onColor: colors.onBright, onUndo: onUndo)
            title
            list(height: listEnd - listTop).offset(y: listTop)
            if let asked {
                question(asked)
                    .offset(y: listEnd)
                    .transition(.opacity)
            }
            finish.offset(y: places.height - places.finishHeight)
        }
        .foregroundStyle(colors.onBright)
        .frame(width: places.width, height: places.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: asked == nil)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout.summary")
    }

    // MARK: What was done

    private var title: some View {
        let sets = WorkoutText.sets(model.countedSets.done)
        return ZStack(alignment: .topLeading) {
            Text(verbatim: sets)
                .font(.system(size: WordFit.size(sets, places.summarySize, in: places.room), design: .rounded))
                .tracking(-0.03 * places.summarySize)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("workout.summary.sets")
                .onLine(places.summaryTop + places.summarySize * 0.95, width: places.width, inset: WorkoutPlaces.margin)
            Text(verbatim: amount)
                .font(.system(size: WordFit.size(amount, 20 * scale, in: places.room), design: .rounded).monospacedDigit())
                .accessibilityIdentifier("workout.summary.amount")
                .onLine(places.summaryTop + places.summarySize * 1.13 + 20 * scale, width: places.width, inset: WorkoutPlaces.margin)
        }
        .lineLimit(1)
    }

    private var amount: String {
        guard let workout else { return "" }
        let end = workout.exercises.flatMap(\.sets).compactMap(\.completedAt).max() ?? model.services.now()
        return WorkoutText.summary(
            minutes: WorkoutWords.minutes(of: workout.elapsed(at: end)),
            volumeKg: Volume.volume(of: workout, loadTypes: model.library.mapValues(\.loadType)), unit: model.unit
        )
    }

    private var entries: [WorkoutExerciseRecord] { model.entries.filter { !$0.doneSets.isEmpty } }

    private func list(height: Double) -> some View {
        let count = Double(max(entries.count, 1)), share = height / count
        // Eight exercises fit on the smallest phone; more of them, or larger words, scroll.
        let name = (share < 52 ? 19 : 22) * scale
        let row = max(min(share, 104), name + 21)
        let size = min(max((row - name - 8) / 0.82, 22), 44)
        return ScrollView {
            VStack(spacing: 0) {
                ForEach(entries) { line($0, size: size, name: name, row: row) }
            }
        }
        .mask {
            // What goes on below fades out instead of being cut.
            VStack(spacing: 0) {
                Color.black
                if row * count > height + 1 { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24) }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: places.width, height: max(height, 0))
        .clipped()
    }

    private func line(_ entry: WorkoutExerciseRecord, size: Double, name: Double, row: Double) -> some View {
        let done = entry.orderedSets.filter(\.isDone), bests = model.bests
        let text = model.exercise(entry)?.name ?? WorkoutWords.missingExercise
        let isBest = done.contains { bests.contains($0.id) }
        let best = isBest ? Double(WordFit.width(WorkoutText.newBest(), size: 16 * scale, weight: .semibold)) + 10 : 0
        let gap = 0.34
        let wide = done.reduce(-gap) { $0 + NumberFace.width(of: String($1.reps ?? 0)) + gap }
        let drawn = min(size, places.room / wide)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(verbatim: LTR.isolate(text))
                    .font(.system(size: max(WordFit.size(text, 16 * scale, weight: .medium, in: places.room - best), 14), weight: .medium, design: .rounded))
                    .truncationMode(.tail)
                if isBest {
                    Text(verbatim: WorkoutText.newBest()).font(.system(size: 16 * scale, weight: .semibold, design: .rounded)).fixedSize()
                }
            }
            .lineLimit(1)
            .frame(height: name)
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                ForEach(done) { set in
                    let number = String(set.reps ?? 0), width = NumberFace.width(of: number) * drawn
                    Button { model.openPage(.changeSet(setID: set.id)) } label: {
                        NumberShape(outline: NumberFace.path(number, size: drawn))
                            .fill(colors.onBright)
                            .frame(width: width, height: drawn * 0.78)
                            .frame(height: row - name, alignment: .top)
                            .padding(.horizontal, gap * drawn / 2)
                            .contentShape(.rect)
                    }
                    .buttonStyle(WordButtonStyle())
                    .accessibilityLabel(Text(verbatim: WorkoutText.spokenPrinted(set: entry.number(ofSet: set.id))))
                    .accessibilityValue(Text(verbatim: WorkoutText.spokenPrintedValue(set.reps ?? 0, isBest: bests.contains(set.id))))
                }
            }
            .padding(.horizontal, -gap * drawn / 2)
        }
        .padding(.horizontal, WorkoutPlaces.margin)
        .frame(width: places.width, alignment: .leading)
    }

    // MARK: The last question

    private var questionHeight: Double { places.endQuestionHeight + (scale - 1) * 50 }

    private func question(_ location: WorkoutLogic.SetLocation) -> some View {
        let name = WorkoutText.set(location.number, of: model.exercise(location.entry)?.name ?? WorkoutWords.missingExercise)
        let question = WorkoutText.question()
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: name)
                .font(.system(size: WordFit.size(name, 15 * scale, in: places.room), design: .rounded))
                .frame(height: 20 * scale)
            Text(verbatim: question)
                .font(.system(size: WordFit.size(question, 18 * scale, weight: .semibold, in: places.room), weight: .semibold, design: .rounded))
                .frame(height: 22 * scale)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("workout.question")
            HStack(spacing: 0) {
                ForEach(0..<5) { number in
                    Button { model.setAnswer(Double(number), of: location.set.id) } label: {
                        AnswerKey(number: number, height: 48, onColor: colors.onBright)
                            .padding(.horizontal, 4)
                            .contentShape(.rect)
                    }
                    .buttonStyle(WordButtonStyle())
                    .accessibilityLabel(Text(verbatim: WorkoutText.spokenKey(number)))
                    .accessibilityInputLabels([Text(verbatim: WorkoutText.key(number))])
                    .accessibilityIdentifier("answer.\(number)")
                }
            }
            .padding(.horizontal, -4)
            .padding(.top, 8)
            // Small is on the left in every language.
            .environment(\.layoutDirection, .leftToRight)
        }
        .lineLimit(1)
        .padding(.horizontal, WorkoutPlaces.margin)
        .frame(width: places.width, alignment: .leading)
    }

    private var finish: some View {
        Button {
            guard Date() >= wakes else { return }
            model.finish()
        } label: {
            Text(verbatim: WorkoutText.finish())
                .font(.system(size: 28 * scale, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .foregroundStyle(colors.onDeep)
                .padding(.bottom, block.bottom * 0.6)
                .frame(width: places.width, height: places.finishHeight)
                .background(colors.deep)
        }
        .buttonStyle(FinishStyle())
        .accessibilityIdentifier("workout.finish")
    }

    private struct FinishStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}
