import BodyMapKit
import LiftCore
import LiftData
import SwiftUI

/// [26]: "Good work". Sets, minutes, weight, one comparison, the muscles, one record, what is next.
struct FinishedView: View {
    let finished: FinishedWorkout
    let close: () -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isAnswering = false
    @State private var isWritingNote = false
    @State private var showsEverySet = false
    @State private var openedAt = ProcessInfo.processInfo.systemUptime

    private var unit: WeightUnit { settings.weightUnit }
    private var unanswered: Int { finished.workout.unansweredSets.count }

    var body: some View {
        NavigationStack {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView { content.padding(.bottom, Theme.Spacing.l) }
                } else {
                    content.frame(maxHeight: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsEverySet) { WorkoutDetailView(workoutID: finished.workout.id) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.finished")
        }
        .workoutColors(WorkoutColors(hex: finished.workout.colorHex))
        .sheet(isPresented: $isAnswering) { AnswersSheet(finished: finished).workoutColors(WorkoutColors(hex: finished.workout.colorHex)) }
        .sheet(isPresented: $isWritingNote) { WorkoutNoteSheet(workout: finished.workout).workoutColors(WorkoutColors(hex: finished.workout.colorHex)) }
    }

    private var content: some View {
        VStack(spacing: 0) {
            Text("Good work", comment: "End of a workout: the headline")
                .typeStyle(.title)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("finished.title")
            VStack(spacing: 0) {
                Text(verbatim: WorkoutWords.finished(sets: finished.setCount, minutes: finished.minutes, volumeKg: finished.volumeKg, unit: unit))
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .accessibilityIdentifier("finished.summary")
                Text(verbatim: WorkoutWords.comparison(finished.comparison))
                    .balanced()
                    .accessibilityIdentifier("finished.comparison")
            }
            .typeStyle(.largeSentence)
            .foregroundStyle(Theme.sub)
            .padding(.top, 4)
            FilledBody(main: finished.mainMuscles, helping: finished.helpingMuscles)
                .frame(minHeight: 140, idealHeight: mapHeight, maxHeight: mapHeight)
                .padding(.vertical, Theme.Spacing.m)
            VStack(spacing: 0) {
                record
                if unanswered > 0 { unansweredRow }
                if let next = finished.next { nextRow(next) }
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.center)
        .padding(.top, Theme.Spacing.s)
        .padding(.horizontal, Theme.Spacing.margin)
    }

    /// The row of the open questions needs its place.
    private var mapHeight: CGFloat { unanswered > 0 ? 264 : 294 }

    @ViewBuilder
    private var record: some View {
        if let best = finished.comparison.bestRecord, let exercise = finished.exercises[best.exerciseID] {
            let words = WorkoutWords.record(best, exercise: exercise, unit: unit)
            Button { showsEverySet = true } label: {
                AdaptiveStack(spacing: 14) {
                    PersonCircle(ExerciseVisual(exercise), size: 60)
                    HStack(spacing: Theme.Spacing.xs) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: words.title).typeStyle(.rowTitle).foregroundStyle(Theme.ink)
                            Text(verbatim: words.detail).typeStyle(.second).foregroundStyle(Theme.sub)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if finished.otherRecordCount > 0 {
                            Text("+\(finished.otherRecordCount) more", comment: "End of a workout: more records than the one that is shown")
                                .typeStyle(.second)
                                .foregroundStyle(Theme.sub)
                        }
                    }
                }
                .frame(minHeight: 76)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("finished.record")
        }
    }

    private var unansweredRow: some View {
        Button { isAnswering = true } label: {
            HStack(spacing: 14) {
                QuestionRing().frame(width: dynamicTypeSize.isAccessibilitySize ? 28 : 60)
                UnansweredTexts(count: unanswered)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("finished.unanswered")
    }

    private func nextRow(_ next: UpcomingWorkout) -> some View {
        HStack(spacing: 14) {
            WeekPlate(.waiting, size: 28)
                .workoutColors(WorkoutColors(hex: next.planDay.colorHex))
                .frame(width: dynamicTypeSize.isAccessibilitySize ? 28 : 60)
            Text(verbatim: WorkoutWords.next(next))
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 54)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finished.next")
    }

    private var noteTitle: LocalizedStringResource {
        finished.workout.notes.isEmpty
            ? LocalizedStringResource("Add a note", comment: "End of a workout: opens the field for a note")
            : LocalizedStringResource("Change the note", comment: "End of a workout: opens the note that is there")
    }

    /// "Done" takes no tap within this time after it came.
    private static let sleep: TimeInterval = 0.8

    private var buttons: some View {
        VStack(spacing: 6) {
            MainButton("Done") {
                // The second tap of a double tap on "Finish" lands here.
                if ProcessInfo.processInfo.systemUptime > openedAt + Self.sleep { close() }
            }
                .accessibilityIdentifier("finished.done")
            AdaptiveStack(spacing: 38, columnAlignment: .center) {
                TextButton(noteTitle) { isWritingNote = true }
                    .accessibilityIdentifier("finished.note")
                TextButton("See every set") { showsEverySet = true }
                    .accessibilityIdentifier("finished.everySet")
            }
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.top, Theme.Spacing.xs)
        .background(Theme.page)
    }
}

private struct UnansweredTexts: View {
    let count: Int

    @Environment(\.workoutColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: count == 1
                ? String(localized: "1 set without an answer", bundle: .appLanguage, comment: "End of a workout: opens the sets whose question is open")
                : String(localized: "\(count) sets without an answer", bundle: .appLanguage, comment: "End of a workout: opens the sets whose question is open"))
                .typeStyle(.link)
                .foregroundStyle(colors.text)
            Text(verbatim: WorkoutText.question())
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
        }
    }
}

/// The "?" of a set without an answer.
private struct QuestionRing: View {
    @Environment(\.workoutColors) private var colors

    var body: some View {
        Text(verbatim: "?")
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(colors.text)
            .frame(width: 28, height: 28)
            .overlay { Circle().strokeBorder(colors.edge, lineWidth: 1.5) }
            .accessibilityHidden(true)
    }
}

/// Front and back: the muscles fill one after the other, 0.6 seconds in all.
private struct FilledBody: View {
    let main: Set<BodyMuscle>
    let helping: Set<BodyMuscle>

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.workoutColors) private var workout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownCount = 0

    private var order: [BodyMuscle] { BodyMuscle.allCases.filter { main.contains($0) || helping.contains($0) } }

    var body: some View {
        let colors = VisualColors(colorScheme, contrast, workout: workout)
        BodyMapPair(colors: colors, fills: Dictionary(uniqueKeysWithValues: order.prefix(shownCount).map { muscle in
            (muscle, colors.rgb(main.contains(muscle) ? .workingMusclePrimary : .workingMuscleSecondary))
        }))
        .accessibilityHidden(true)
        .task(id: order.count) {
            let count = order.count
            guard !reduceMotion, !LaunchEnvironment.isUITesting, count > 0 else {
                shownCount = count
                return
            }
            for index in 1...count {
                try? await Task.sleep(for: .milliseconds(600 / count))
                shownCount = index
            }
        }
    }
}

// MARK: - Answers afterwards [26c]

/// The sets whose question stayed open, with the same five answers.
struct AnswersSheet: View {
    let finished: FinishedWorkout

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    /// The sets as the sheet opened: an answered one stays, so that it can be corrected.
    @State private var sets: [UnansweredSet] = []
    @State private var answers: [UUID: Int] = [:]
    @State private var failed: (setID: UUID, answer: Int)?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SheetHeader(
                        verbatim: WorkoutText.question(),
                        second: String(localized: "It decides when the weight goes up.", bundle: .appLanguage, comment: "Under the question about the sets without an answer")
                    ) { dismiss() }
                    ForEach(Array(sets.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { RowLine() }
                        row(item, index: index)
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, Theme.Spacing.margin)
            }
            MainButton("Done") { dismiss() }
                .accessibilityIdentifier("answers.done")
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.xs)
        }
        .screenBackground()
        .presentationDetents([.height(640), .large])
        .saveFailedAlert(
            "The answer was not saved", message: "Saving went wrong. Your other sets are safe.",
            isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })
        ) {
            if let failed { save(failed.answer, for: failed.setID) }
        }
        .onAppear {
            if sets.isEmpty { sets = finished.workout.unansweredSets }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("answersSheet")
    }

    private func row(_ item: UnansweredSet, index: Int) -> some View {
        let exercise = finished.exercises[item.exerciseID]
        let result = WorkoutWords.result(of: item.set, exercise: exercise, unit: settings.weightUnit)
        return VStack(alignment: .leading, spacing: 10) {
            WorkoutHead(
                exercise: exercise, title: exercise.map { LTR.isolate($0.name) } ?? WorkoutWords.missingExercise, titleStyle: .body,
                second: String(localized: "Set \(item.number): \(result)", bundle: .appLanguage, comment: "A set with weight and repetitions"), size: 44
            )
            AnswerRow(chosen: answers[item.id].map { $0...$0 }) { save($0, for: item.id) }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("answers.set.\(index + 1)")
    }

    private func save(_ answer: Int, for setID: UUID) {
        do {
            _ = try services.workouts.setRIR(Double(answer), forSet: setID, in: finished.workout.id, now: services.now())
            answers[setID] = answer
        } catch {
            failed = (setID, answer)
        }
    }
}

/// The note of a workout that is finished; saves while typing.
private struct WorkoutNoteSheet: View {
    let workout: WorkoutRecord

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var didFail = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            SheetHeader("Note for the workout")
            TextField(text: $text, axis: .vertical) { Text("How did it go?", comment: "Shown in the empty field for the note of a workout") }
                .lineLimit(3...8)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.ink)
                .focused($isFocused)
                .padding(Theme.Spacing.m)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
                .accessibilityIdentifier("note.field")
            Spacer(minLength: 0)
            MainButton("Done") {
                if save() { dismiss() }
            }
            .accessibilityIdentifier("note.done")
            .padding(.bottom, Theme.Spacing.xs)
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .screenBackground()
        .presentationDetents([.medium, .large])
        .onAppear {
            text = workout.notes
            isFocused = true
        }
        .onChange(of: text) { _, _ in _ = save() }
        .saveFailedAlert("That was not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $didFail) { _ = save() }
    }

    private func save() -> Bool {
        do {
            _ = try services.workouts.setNotes(text, in: workout.id, now: services.now())
            return true
        } catch {
            didFail = true
            return false
        }
    }
}
