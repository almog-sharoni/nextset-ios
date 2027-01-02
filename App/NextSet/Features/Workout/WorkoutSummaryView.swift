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
    @State private var wakes = Uptime.now + 1.5
    /// The last set was asked about on this screen. Its place stays free after the answer: the list would grow into it, under
    /// the second tap of a double one.
    @State private var hasAsked = false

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
        let listEnd = places.height - places.finishHeight - (asked == nil && !hasAsked ? 0 : questionHeight)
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
        .onChange(of: asked == nil, initial: true) { _, isGone in if !isGone { hasAsked = true } }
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

    private static let fade = 24.0

    private func list(height: Double) -> some View {
        let count = Double(max(entries.count, 1)), share = height / count
        // The numbers are what this list is about: with large words the names grow a little only, and the numbers with them.
        // Eight exercises fit on the smallest phone; more of them, or larger words, scroll.
        let name: Double = (share < 52 ? 19 : 22) * min(Double(scale), 1.15), least: Double = scale > 1.15 ? 28 : 22
        let row: Double = max(min(share, 104), name + SummaryRow.gapAbove + SummaryRow.digits * least + 5)
        let size: Double = min(max((row - name - SummaryRow.gapAbove - 8) / SummaryRow.digits, least), 44)
        let scrolls = row * count > height + 1
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(entries) { line($0, size: size, name: name, row: row).id($0.id) }
                }
                // The last numbers stand above the fading edge.
                .padding(.bottom, scrolls ? Self.fade : 0)
            }
            .onAppear {
                // The one that is asked about can be seen.
                if scrolls, let asked { reader.scrollTo(asked.entry.id, anchor: .center) }
            }
        }
        .mask {
            // What goes on below fades out instead of being cut.
            VStack(spacing: 0) {
                Color.black
                if scrolls { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.fade) }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: places.width, height: max(height, 0))
        .clipped()
    }

    private func line(_ entry: WorkoutExerciseRecord, size: Double, name: Double, row: Double) -> some View {
        let done = entry.orderedSets.filter(\.isDone), bests = model.bests
        let text = model.exercise(entry)?.name ?? WorkoutWords.missingExercise, textSize = 16 * min(scale, 1.15)
        let isBest = done.contains { bests.contains($0.id) }
        let best = isBest ? Double(WordFit.width(WorkoutText.newBest(), size: textSize, weight: .semibold)) + 10 : 0
        let numbers = SummaryRow(done.map { NumberFace.width(of: String($0.reps ?? 0)) }, size: size, room: places.room)
        return HStack(spacing: 0) {
            ForEach(Array(done.enumerated()), id: \.element.id) { index, set in
                Button { model.openPage(.changeSet(setID: set.id)) } label: {
                    NumberShape(outline: NumberFace.path(String(set.reps ?? 0), size: numbers.size))
                        .fill(colors.onBright)
                        .frame(height: SummaryRow.digits * numbers.size)
                        .frame(width: numbers.cells[index])
                        .padding(.top, name + SummaryRow.gapAbove)
                        // A finger finds a number also on the name above it.
                        .frame(height: row, alignment: .top)
                        .contentShape(.rect)
                }
                .buttonStyle(WordButtonStyle())
                .accessibilityLabel(Text(verbatim: WorkoutText.spokenPrinted(set: entry.number(ofSet: set.id))))
                .accessibilityValue(Text(verbatim: WorkoutText.spokenPrintedValue(set.reps ?? 0, isBest: bests.contains(set.id))))
            }
        }
        // The first digit stands at the margin, its cell begins before it.
        .padding(.leading, WorkoutPlaces.margin - numbers.lead)
        .frame(width: places.width, height: row, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            HStack(spacing: 10) {
                Text(verbatim: LTR.isolate(text))
                    .font(.system(size: max(WordFit.size(text, textSize, weight: .medium, in: places.room - best), 14), weight: .medium, design: .rounded))
                    .truncationMode(.tail)
                if isBest {
                    Text(verbatim: WorkoutText.newBest()).font(.system(size: textSize, weight: .semibold, design: .rounded)).fixedSize()
                }
            }
            .lineLimit(1)
            .frame(height: name)
            .padding(.horizontal, WorkoutPlaces.margin)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilitySortPriority(1)
        }
        .accessibilityElement(children: .contain)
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
                        AnswerKey(number: number, height: 48, onColor: (colors.deep, colors.onDeep))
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
            guard Uptime.now >= wakes else { return }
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

/// Where the numbers of one exercise stand on the end screen: so far apart that two sets never read as one number, and each
/// with a place that a finger finds. Many sets share the width.
struct SummaryRow: Equatable {
    /// Height of the digits, in parts of their size.
    static let digits = 0.73
    /// Between two numbers, in parts of their size.
    static let gap = 0.62
    /// Between the name and the numbers.
    static let gapAbove = 4.0
    static let finger = 44.0

    let size: Double
    /// The width each number has, with its number in the middle.
    let cells: [Double]
    /// From the edge of the first cell to its number.
    let lead: Double

    /// - Parameter widths: The width of each number at size 1.
    init(_ widths: [Double], size: Double, room: Double) {
        func margins(_ cells: [Double], _ size: Double) -> [Double] {
            zip(cells, widths).map { (cell: Double, width: Double) -> Double in max((cell - width * size) / 2, 0) }
        }
        let cells = widths.map { (width: Double) -> Double in max((width + Self.gap) * size, Self.finger) }
        let free = margins(cells, size)
        // The first number stands at the margin, and the last one may end at the other one.
        if cells.reduce(0, +) - 2 * (free.min() ?? 0) <= room {
            self.size = size
            self.cells = cells
            self.lead = free.first ?? 0
        } else {
            // All the same width; the digits only as large as leaves a gap between them.
            let even = room / Double(max(widths.count, 1)), widest = widths.max() ?? 1
            let drawn = min(size, even / (widest + Self.gap * 0.7))
            self.size = drawn
            self.cells = widths.map { _ in even }
            self.lead = margins(self.cells, drawn).first ?? 0
        }
    }
}
