import LiftCore
import LiftData
import SwiftUI

/// The list of exercises (contract 6). A tap goes to an exercise; "…" holds everything else, so that nothing is only
/// behind a gesture; holding moves a row, a swipe takes it out.
struct ExerciseListPage: View {
    let model: WorkoutModel
    let push: (WorkoutPage) -> Void
    let close: () -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator: ActiveWorkoutCoordinator?
    @Environment(\.workoutColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var asksToDiscard = false

    var body: some View {
        List {
            ForEach(Array(model.entries.enumerated()), id: \.element.id) { index, entry in
                item(entry, number: index + 1)
                    .plainRow()
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { model.leaveOut(entry.id) } label: {
                            Label { Text(verbatim: WorkoutText.leaveOut()) } icon: { Image(systemName: "xmark") }
                        }
                    }
            }
            .onMove { model.move(fromOffsets: $0, toOffset: $1) }
            ForEach(model.workout?.cardio ?? []) { cardio in
                cardioRow(cardio)
                    .plainRow()
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { model.deleteCardio(cardio.id) } label: {
                            Label { Text("Delete", comment: "Button: delete this entry") } icon: { Image(systemName: "trash") }
                        }
                    }
            }
            footer.plainRow()
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // The Undo message lies over the end of the list: there is room to scroll past it.
        .contentMargins(.bottom, services.undo.pending == nil ? 0 : 88, for: .scrollContent)
        .accessibilityIdentifier("workout.exercises")
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .undoToastHost()
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .alert(Text("Discard this workout?", comment: "Question before the open workout is deleted"), isPresented: $asksToDiscard) {
            Button(role: .destructive) {
                model.discard()
                close()
            } label: {
                Text("Discard workout", comment: "Button: delete the open workout")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: {
            Text(verbatim: discardMessage)
        }
    }

    // MARK: The top

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                RoundButton("Close", systemImage: "xmark", action: close)
                    .accessibilityIdentifier("sheet.close")
                Spacer(minLength: Theme.Spacing.s)
                Button {
                    close()
                    coordinator?.minimise()
                } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: WorkoutText.hideWorkout())
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold))
                    }
                    .typeStyle(.link)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .padding(.horizontal, Theme.Spacing.m)
                    .frame(minHeight: 44)
                    .background(Theme.soft, in: Capsule())
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("workout.minimise")
            }
            Text(verbatim: LTR.isolate(model.workout?.name ?? ""))
                .typeStyle(.sheetTitle)
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            Text(verbatim: progress)
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
                .accessibilityIdentifier("workout.progress")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.top, Theme.Spacing.l)
        .padding(.bottom, Theme.Spacing.s)
        .background(Theme.page)
    }

    private var progress: String {
        let count = model.countedSets
        return WorkoutText.progress(
            done: count.done, of: count.all, minutes: WorkoutWords.minutes(of: model.workout?.elapsed(at: services.now()) ?? 0)
        )
    }

    // MARK: A row

    private func item(_ entry: WorkoutExerciseRecord, number: Int) -> some View {
        let exercise = model.exercise(entry), isCurrent = entry.id == model.entryID
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Spacing.xs) {
                Button { open(entry) } label: { label(entry, exercise: exercise, isCurrent: isCurrent) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: spoken(entry, exercise: exercise)))
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    .accessibilityAction(named: Text(verbatim: WorkoutText.moveUp())) { model.move(entry.id, up: true) }
                    .accessibilityAction(named: Text(verbatim: WorkoutText.moveDown())) { model.move(entry.id, up: false) }
                    .accessibilityAction(named: Text(verbatim: WorkoutText.leaveOut())) { model.leaveOut(entry.id) }
                    .accessibilityIdentifier("workout.exercise.\(number)")
                menu(entry, exercise: exercise, number: number)
            }
            if model.turns?.partner(of: entry.id) != nil { turns }
            if isCurrent { advice(entry) }
        }
        .padding(.horizontal, isCurrent ? 10 : 0)
        .background {
            if isCurrent { RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous).fill(colors.tint) }
        }
        .padding(.horizontal, isCurrent ? -10 : 0)
    }

    private func spoken(_ entry: WorkoutExerciseRecord, exercise: ExerciseRecord?) -> String {
        let sets = entry.countedSets
        let parts: [String?] = [
            exercise.map { LTR.isolate($0.name) } ?? WorkoutWords.missingExercise, second(entry, exercise: exercise),
            model.seat(of: entry), isStillOpen(entry) ? WorkoutText.stillOpen() : nil, WorkoutText.marks(done: sets.count(where: \.isDone), of: sets.count),
        ]
        return parts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func label(_ entry: WorkoutExerciseRecord, exercise: ExerciseRecord?, isCurrent: Bool) -> some View {
        AdaptiveStack(spacing: 14) {
            if let exercise { PersonCircle(ExerciseVisual(exercise), size: 48, isCurrent: isCurrent) }
            HStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: exercise.map { LTR.isolate($0.name) } ?? WorkoutWords.missingExercise)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: second(entry, exercise: exercise))
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                    if let seat = model.seat(of: entry) {
                        Text(verbatim: seat)
                            .typeStyle(.second)
                            .foregroundStyle(Theme.sub)
                    }
                    if isStillOpen(entry) {
                        Text(verbatim: WorkoutText.stillOpen())
                            .typeStyle(.second)
                            .fontWeight(.medium)
                            .foregroundStyle(colors.text)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                marks(entry.countedSets)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 68)
        .contentShape(.rect)
    }

    private func marks(_ sets: [SetRecord]) -> some View {
        let palette = PrintColors(colors)
        return HStack(spacing: 4) {
            ForEach(sets) { set in
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(set.isDone ? palette.printed : Theme.soft2)
                    .overlay {
                        if set.isDone { RoundedRectangle(cornerRadius: 2.5).strokeBorder(palette.plateEdge, lineWidth: 1) }
                    }
                    .frame(width: sets.count > 5 ? 7 : 11, height: 5)
            }
        }
        .accessibilityHidden(true)
    }

    /// The numbers that are done, else what is planned.
    private func second(_ entry: WorkoutExerciseRecord, exercise: ExerciseRecord?) -> String {
        let sets = entry.countedSets
        let done = sets.filter(\.isDone)
        if !done.isEmpty {
            return LTR.isolate(done.map { $0.reps.map(String.init) ?? Formatting.blank }.joined(separator: "  "))
        }
        guard let first = sets.first else { return "" }
        let result = WorkoutWords.result(of: first, exercise: exercise, unit: settings.weightUnit)
        let planned = exercise?.loadType == .perHand && first.weightKg != nil
            ? String(localized: "\(result), each hand", bundle: .appLanguage, comment: "Weight and repetitions of an exercise with a weight in each hand")
            : result
        let count = WorkoutText.sets(sets.count)
        return String(localized: "\(count), \(planned)", bundle: .appLanguage, comment: "Joins two parts of a line")
    }

    /// An exercise with sets to do that was passed over: a later one has a set done.
    private func isStillOpen(_ entry: WorkoutExerciseRecord) -> Bool {
        guard entry.id != model.entryID, entry.countedSets.contains(where: { !$0.isDone }),
              let index = model.entries.firstIndex(where: { $0.id == entry.id })
        else { return false }
        return model.entries.dropFirst(index + 1).contains { $0.sets.contains(where: \.isDone) }
    }

    /// A finished exercise opens "Change a set" for its last set; any other one is gone to.
    private func open(_ entry: WorkoutExerciseRecord) {
        if !entry.sets.isEmpty, !entry.hasOpenSets, let last = entry.orderedSets.last(where: \.isDone) {
            push(.changeSet(setID: last.id))
        } else {
            model.go(to: entry.id)
            close()
        }
    }

    private func menu(_ entry: WorkoutExerciseRecord, exercise: ExerciseRecord?, number: Int) -> some View {
        Menu {
            action(WorkoutText.swapExercise(), "arrow.left.arrow.right", "row.swap") { push(.swap(entryID: entry.id)) }
            action(WorkoutText.noteAndSeat(), "note.text", "row.note") { push(.note(entryID: entry.id)) }
            if let exercise {
                action(WorkoutText.howToDoIt(), "play.circle", "row.howTo") { push(.howTo(exerciseID: exercise.id)) }
            }
            action(WorkoutText.anotherSet(), "plus", "row.addSet") { model.addSet(to: entry.id) }
            if !entry.countedSets.contains(where: \.isDone) {
                action(WorkoutText.addWarmup(), "flame", "row.addWarmup") { model.addWarmup(to: entry.id) }
            }
            if number > 1 {
                action(WorkoutText.moveUp(), "arrow.up", "row.moveUp") { model.move(entry.id, up: true) }
            }
            if number < model.entries.count {
                action(WorkoutText.moveDown(), "arrow.down", "row.moveDown") { model.move(entry.id, up: false) }
            }
            Button(role: .destructive) { model.leaveOut(entry.id) } label: {
                Label { Text(verbatim: WorkoutText.leaveOut()) } icon: { Image(systemName: "xmark") }
            }
            .accessibilityIdentifier("row.leaveOut")
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.sub)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(verbatim: WorkoutText.more(for: exercise?.name ?? WorkoutWords.missingExercise)))
        .accessibilityIdentifier("workout.row.\(number).more")
    }

    private func action(_ title: String, _ symbol: String, _ identifier: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label { Text(verbatim: title) } icon: { Image(systemName: symbol) }
        }
        .accessibilityIdentifier(identifier)
    }

    // MARK: Under a row

    private var turns: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(verbatim: WorkoutText.takingTurns())
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
            Button { model.stopTurns() } label: {
                Text(verbatim: WorkoutText.stopTurns())
                    .typeStyle(.link)
                    .foregroundStyle(colors.text)
                    .minimumHitTarget()
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("workout.stopTurns")
        }
    }

    /// What the app has to say about the weight of the current exercise, and the one thing it offers.
    @ViewBuilder
    private func advice(_ entry: WorkoutExerciseRecord) -> some View {
        if let reason = changeSinceLastTime(entry) ?? model.reason {
            Text(verbatim: reason)
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
                .accessibilityIdentifier("workout.reason")
        }
        if let offer = model.offer {
            Button {
                if case .offTheFloor = offer { push(.swap(entryID: entry.id)) } else { model.take(offer) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: offer.symbol)
                    Text(verbatim: offer.title(unit: settings.weightUnit))
                }
                .typeStyle(.link)
                .foregroundStyle(colors.text)
                .padding(.horizontal, Theme.Spacing.m)
                .frame(minHeight: 44)
                .background(Theme.soft, in: Capsule())
            }
            .buttonStyle(.borderless)
            .padding(.bottom, 10)
            .accessibilityIdentifier("workout.offer")
        }
    }

    /// "2.5 kg more than last time", when the sets hold a step up and last time was one weight; else `nil`.
    private func changeSinceLastTime(_ entry: WorkoutExerciseRecord) -> String? {
        guard entry.id == model.entryID, let workout = model.workout, let exercise = model.exercise(entry),
              let history = try? services.workouts.history(),
              let last = History.lastResult(
                  of: entry.exerciseID, planDayID: workout.planDayID, loadType: exercise.loadType, in: history,
                  before: workout.startedAt, includeDeloads: false
              )
        else { return nil }
        return WorkoutListWords.changeSinceLastTime(entry, last: last, loadType: exercise.loadType, unit: settings.weightUnit)
    }

    // MARK: Walk or run, and the end of the list

    private func cardioRow(_ cardio: CardioRecord) -> some View {
        Button { push(.cardio(cardioID: cardio.id)) } label: {
            HStack(spacing: 14) {
                Image(systemName: CardioSymbol.name(of: cardio.type))
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 48, height: 48)
                    .background(Theme.soft, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: CardioType.displayName(ofStoredType: cardio.type)).typeStyle(.body).foregroundStyle(Theme.ink)
                    Text(verbatim: cardio.minutes.map { WorkoutWords.minuteCount(Int($0.rounded())) } ?? Formatting.blank)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 68)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("workout.cardioRow")
    }

    private var footer: some View {
        VStack(spacing: Theme.Spacing.xs) {
            WideButton(title: WorkoutText.addExercise(), systemImage: "plus") { push(.addExercise) }
                .accessibilityIdentifier("workout.addExercise")
            WideButton(title: WorkoutText.addCardio(), systemImage: "figure.walk") { push(.cardio(cardioID: nil)) }
                .accessibilityIdentifier("workout.addCardio")
            RowLine().padding(.vertical, Theme.Spacing.xs)
            quiet(WorkoutText.workoutNote(), "note.text", "workout.note") { push(.note(entryID: nil)) }
            Toggle(isOn: Binding(get: { model.isEasyDay }, set: { model.setEasyDay($0) })) {
                Label { Text(verbatim: WorkoutText.easyDay()) } icon: { Image(systemName: "leaf") }
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
            }
            .toggleStyle(.nextSet)
            .frame(minHeight: 48)
            .accessibilityIdentifier("workout.easyDay")
            quiet(WorkoutText.endWorkout(), "flag.checkered", "workout.end") { end() }
            quiet(WorkoutText.discardWorkout(), "trash", "workout.discard", isDestructive: true) { asksToDiscard = true }
        }
        .buttonStyle(.borderless)
        .padding(.top, Theme.Spacing.m)
        .padding(.bottom, Theme.Spacing.l)
    }

    private func quiet(
        _ title: String, _ symbol: String, _ identifier: String, isDestructive: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label { Text(verbatim: title) } icon: { Image(systemName: symbol) }
                .typeStyle(.body)
                .foregroundStyle(isDestructive ? Theme.destructive : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(.rect)
        }
        .accessibilityIdentifier(identifier)
    }

    /// With every set done there is nothing to ask.
    private func end() {
        if model.isAllDone {
            model.services.undo.dismissChangesOfTheWorkout()
            model.finish()
        } else {
            push(.end)
        }
    }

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

extension UndoService {
    /// Before a workout is finished: an Undo of a set or an exercise that was taken out would change a finished workout.
    func dismissChangesOfTheWorkout() {
        if pending?.kind == .set || pending?.kind == .workoutExercise { dismiss() }
    }
}

extension WorkoutModel {
    /// "Another set" of any exercise of the list; the workout stays on the one it is on.
    func addSet(to target: UUID) {
        if target == entryID {
            addSet()
        } else {
            write { try $0.addSet(toExercise: target, in: $1, type: .working, now: $2) }
        }
    }

    func addWarmup(to target: UUID) {
        if target == entryID {
            addWarmup()
        } else {
            write { _ = try $0.addWarmup(toExercise: target, in: $1, now: $2) }
        }
    }

    private func write(_ change: @escaping @MainActor (WorkoutStore, UUID, Date) throws -> Void) {
        do {
            try change(services.workouts, workoutID, services.now())
            load()
        } catch {
            failure = Failure(
                title: String(localized: "That was not saved", bundle: .appLanguage, comment: "Title of an error message")
            ) { [weak self] in self?.write(change) }
        }
    }
}

/// Lines of the list that are worked out from the log.
enum WorkoutListWords {
    /// "2.5 kg more than last time" (or "less help"): only when the sets hold the step up, and every set of last time
    /// had one weight, so that the difference is not a guess.
    static func changeSinceLastTime(
        _ entry: WorkoutExerciseRecord, last: LastResult, loadType: LoadType, unit: WeightUnit, language: DisplayLanguage = .app
    ) -> String? {
        guard let suggestion = entry.suggestion, suggestion.isIncrease, !suggestion.exceedsRecommendedIncreases,
              suggestion.basedOnWorkoutID == last.workoutID, last.hasUniformWeight, let before = last.sets.first?.weightKg,
              let now = entry.workingSets.first(where: { !$0.isDone })?.weightKg,
              let wanted = suggestion.weightKg, Units.isSameWeight(now, wanted)
        else { return nil }
        let helps = loadType == .assistance
        let difference = helps ? before - now : now - before
        guard difference > 0 else { return nil }
        let weight = WorkoutWords.weight(difference, unit: unit, language: language)
        return helps
            ? WorkoutText.lessHelpThanLastTime(weight, language: language)
            : WorkoutText.moreThanLastTime(weight, language: language)
    }
}

extension WorkoutText {
    /// VoiceOver on "…" at the end of a row: "More for Lat Pulldown".
    static func more(for name: String, language: DisplayLanguage = .app) -> String {
        String(localized: "More for \(LTR.isolate(name))", table: "Workout", bundle: language.bundle, comment: "VoiceOver: the three dots at the end of a row of the list; the name of the exercise follows")
    }
}

/// A quiet full-width button with words of the table "Workout".
struct WideButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.xs) {
                if let systemImage { Image(systemName: systemImage) }
                Text(verbatim: title)
            }
            .typeStyle(.body)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.quietButton)
            .background(Theme.soft, in: Capsule())
        }
        .buttonStyle(FadingButtonStyle())
    }
}
