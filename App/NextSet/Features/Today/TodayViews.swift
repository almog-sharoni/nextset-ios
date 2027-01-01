import LiftCore
import LiftData
import MotionKit
import SwiftUI

/// What the views of Today can ask for.
struct TodayActions {
    var start: (UUID) -> Void
    var resume: () -> Void
    var showList: (UUID) -> Void
    var showWorkout: (UUID) -> Void
    var logCardio: (CardioRecord?) -> Void
    var weighIn: () -> Void
    var startWithExample: () -> Void
    var buildOwn: () -> Void
    var trainWithoutPlan: () -> Void
    var choosePlan: () -> Void
}

/// Everything below the date (docs/DESIGN.md 6.1): headline, sentence, stage, news, button, week. The
/// stage takes what the other parts leave of `height`, up to the 290 of the drawings.
struct TodayDayView: View {
    let day: TodayDay
    /// The height of the screen between the status bar and the tab bar.
    let height: CGFloat
    let actions: TodayActions

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.workoutColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The height of the line with the parts of the body, which grows with the text size.
    @ScaledMetric(relativeTo: .subheadline) private var partsHeight: CGFloat = 22

    private var content: TodayContent { day.content }
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    /// The height of the block with the person or the barbell.
    private var stageHeight: CGFloat {
        isLargeText ? 260 : min(328, max(170, height - 392 - otherHeight))
    }

    /// What walks of today, the Undo message and the parts of the body need: the stage gives up their height, so
    /// that the week stays in sight above the tab bar and the message.
    private var otherHeight: CGFloat {
        CGFloat(day.isWithoutPlan ? 0 : content.cardioToday.count) * 52 + (services.undo.pending == nil ? 0 : 48)
            + (bodyParts == nil ? 0 : partsHeight)
    }

    /// What the workout that is due trains, in everyday words.
    private var bodyParts: String? {
        guard day.state == .due, let preview = content.duePreview else { return nil }
        return BodyPartWords.line(for: preview.items.map(\.exercise.muscleGroup))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .typeStyle(.title)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("today.title")
            if let bodyParts {
                Text(verbatim: bodyParts)
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .accessibilityIdentifier("today.bodyParts")
            }
            sentence
            stage
            if !isLargeText {
                news
                TodayMainButton(day: day, actions: actions)
                cardioRows
                week
                    .padding(.top, 26)
            } else {
                if day.state != .due { news }
                // Only Start and Continue are pinned; the other buttons scroll with the page.
                if day.state != .due, day.state != .open {
                    TodayMainButton(day: day, actions: actions)
                }
                cardioRows
                week
                    .padding(.top, Theme.Spacing.l)
                // The drawing has no room for the line before the button.
                if day.state == .due { news.padding(.top, Theme.Spacing.l) }
            }
        }
        .animation(Theme.Motion.standard(reduceMotion: reduceMotion), value: otherHeight)
    }

    // MARK: Headline and sentence

    private var title: Text {
        switch day.state {
        case .noPlan:
            Text(verbatim: noPlanTitle)
        case .open:
            Text(verbatim: openName)
        case .due:
            Text(verbatim: content.dueStatus?.planDay.name ?? "")
        case .doneToday:
            Text("Done for today", comment: "Today: headline after the workout of the day")
        case .rest:
            Text("Rest day", comment: "Today: headline of a day without a workout")
        case .weekDone:
            Text("Week done", comment: "Today: headline when every workout of the week is done")
        }
    }

    /// The last word on a line of its own, as drawn: the system would break after "are".
    private var noPlanTitle: String {
        let title = String(localized: "What are we training?", bundle: .appLanguage, comment: "Today without a plan: headline")
        guard !isLargeText, let space = title.lastIndex(of: " ") else { return title }
        return title.replacingCharacters(in: space...space, with: "\n")
    }

    private var openName: String {
        let name = content.openWorkout?.name ?? ""
        return name.isEmpty ? String(localized: "Workout", bundle: .appLanguage) : name
    }

    @ViewBuilder
    private var sentence: some View {
        switch day.state {
        case .noPlan:
            EmptyView()
        case .open:
            let sets = day.openSets
            TimelineView(.periodic(from: content.now, by: 30)) { _ in
                link(TodayText.openSentence(
                    done: sets.done, all: sets.all,
                    minutes: TodayText.minutesIn(since: content.openWorkout?.startedAt)
                )) {
                    if let id = content.openWorkout?.planDayID, content.preview(of: id) != nil {
                        actions.showList(id)
                    } else {
                        actions.resume()
                    }
                }
            }
        case .due:
            if let id = content.dueStatus?.id {
                let size = day.size(of: id)
                link(TodayText.daySentence(exercises: size.exercises, minutes: size.minutes)) { actions.showList(id) }
            }
        case .doneToday:
            if let workout = day.workoutOfToday {
                link(TodayText.doneSentence(of: workout)) { actions.showWorkout(workout.id) }
            }
        case .rest:
            plain(TodayText.weekSentence(done: content.schedule.doneCount, all: content.schedule.days.count))
        case .weekDone:
            plain(TodayText.weekDoneSentence(count: content.schedule.days.count))
        }
    }

    private func link(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                // At the largest sizes the time stands on a line of its own. The mark after the comma keeps
                // the comma at the end of a Hebrew line, which would otherwise jump before the number.
                Text(verbatim: isLargeText ? text.replacing(", ", with: ",\u{200F}\n", maxReplacements: 1) : text)
                    .typeStyle(.body)
                    .multilineTextAlignment(.leading)
                if !isLargeText {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(colors.text)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityIdentifier("today.summary")
        .padding(.top, -4)
    }

    private func plain(_ text: String) -> some View {
        Text(verbatim: text)
            .typeStyle(TypeStyle(size: 19, line: 25, weight: .regular, growsWith: .title3))
            .foregroundStyle(Theme.sub)
            .balanced()
            .padding(.top, 4)
            .accessibilityIdentifier("today.summary")
    }

    // MARK: Stage

    @ViewBuilder
    private var stage: some View {
        switch day.state {
        case .due:
            person(content.duePreview?.items.first.map { ExerciseVisual($0.exercise) })
        case .open:
            let sets = day.openSets
            person(
                day.nextOfOpenWorkout.flatMap { day.exercisesByID[$0.entry.exerciseID] }.map { ExerciseVisual($0) },
                progress: sets.all > 0 ? Double(sets.done) / Double(sets.all) : 0
            )
        case .noPlan:
            VStack(spacing: 0) {
                person(Movement.withID("goblet-squat").map { ExerciseVisual($0) })
                Text(
                    "A plan tells you every day what is next. Start with ours or put your own together.",
                    comment: "Today without a plan: what a plan is for"
                )
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .multilineTextAlignment(.center)
                .balanced()
                .frame(maxWidth: .infinity)
                .padding(.bottom, Theme.Spacing.xl)
            }
            .padding(.top, isLargeText ? 0 : 18)
        case .doneToday, .rest, .weekDone:
            Barbell(content.weekDays.map {
                Barbell.Plate(colors: WorkoutColors(hex: $0.planDay.colorHex), isDone: $0.isDoneThisWeek)
            })
            .frame(height: stageHeight - (isLargeText ? 0 : 22))
            .padding(.horizontal, -Theme.Spacing.margin)
            .padding(.bottom, isLargeText ? 0 : 22)
        }
    }

    private func person(_ visual: ExerciseVisual?, progress: Double? = nil) -> some View {
        let room = stageHeight
        let plate = min(290, room - 38)
        return PlateStage(visual, size: .today.fitted(to: plate), progress: progress)
            .offset(y: isLargeText ? 0 : -8)
            .frame(maxWidth: .infinity)
            .frame(height: room)
            // The person overflows the plate and would take the taps meant for the link and the gear.
            .allowsHitTesting(false)
    }

    // MARK: News

    @ViewBuilder
    private var news: some View {
        Group {
            switch day.state {
            case .due:
                if let news = day.news {
                    dueNews(news)
                }
            case .open:
                openNews
            case .doneToday, .rest, .weekDone:
                nextRow
            case .noPlan:
                EmptyView()
            }
        }
        .frame(minHeight: newsHeight, alignment: .top)
    }

    private var newsHeight: CGFloat {
        if isLargeText { return 0 }
        switch day.state {
        case .noPlan: return 0
        case .doneToday, .rest, .weekDone: return 86
        case .due, .open: return 76
        }
    }

    private func dueNews(_ news: TodayDay.News) -> some View {
        let symbol: String
        let title: String
        var second: String?
        switch news {
        case .easy:
            symbol = "leaf"
            title = String(localized: "Taking it easy: no added weight", bundle: .appLanguage, comment: "Today: news line of an easy day")
        case .deload:
            symbol = "leaf"
            title = String(localized: "Lighter week: less weight today", bundle: .appLanguage, comment: "Today: news line of a planned lighter week")
        case .firstWorkout:
            symbol = "leaf"
            title = String(localized: "Your first workout: start light", bundle: .appLanguage, comment: "Today: news line without history")
            second = String(localized: "Next time the app knows your weights.", bundle: .appLanguage, comment: "Today: below the news line without history")
        case let .increase(name, weightKg, suggestion):
            symbol = "arrow.up"
            let weight = WeightDisplay.text(weightKg, unit: settings.weightUnit)
            title = String(localized: "\(name) goes up to \(weight)", bundle: .appLanguage, comment: "Today: news line, exercise name and new weight")
            second = TodayText.increaseReason(suggestion)
        case .same:
            symbol = "equal"
            title = String(localized: "Same weights as last time.", bundle: .appLanguage, comment: "Today: news line when no weight goes up")
        }
        return HStack(alignment: .top, spacing: Theme.Spacing.s) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colors.text)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .typeStyle(.link)
                    .foregroundStyle(Theme.ink)
                if let second {
                    Text(verbatim: second)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, Theme.Spacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.news")
    }

    @ViewBuilder
    private var openNews: some View {
        if let next = day.nextOfOpenWorkout, let exercise = day.exercisesByID[next.entry.exerciseID] {
            VStack(spacing: 2) {
                Text("Next: \(LTR.isolate(exercise.name))", comment: "Today with an open workout: the exercise that goes on")
                    .typeStyle(.link)
                    .foregroundStyle(Theme.ink)
                if let set = next.set {
                    OpenSetLine(
                        number: next.number,
                        load: WorkoutWords.result(of: set, exercise: exercise, unit: settings.weightUnit),
                        workoutID: content.openWorkout?.id
                    )
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.bottom, Theme.Spacing.s)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("today.news")
        }
    }

    @ViewBuilder
    private var nextRow: some View {
        if let next = content.schedule.next {
            let planDay = next.planDay
            let size = day.size(of: planDay.id)
            Button {
                actions.showList(planDay.id)
            } label: {
                HStack(spacing: 14) {
                    WeekPlate(.waiting, size: 30).workoutColors(WorkoutColors(hex: planDay.colorHex))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: TodayText.nextTitle(next))
                            .typeStyle(.rowTitle)
                            .foregroundStyle(Theme.ink)
                        Text(verbatim: TodayText.daySentence(exercises: size.exercises, minutes: size.minutes))
                            .typeStyle(.second)
                            .foregroundStyle(Theme.sub)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if offersToday {
                        // On a rest day the row says that the workout can be done now.
                        Text("Do it today", comment: "Today on a rest day: at the end of the row of the next workout")
                            .typeStyle(TypeStyle(size: 15, line: 20, weight: .semibold, growsWith: .subheadline))
                            .foregroundStyle(WorkoutColors(hex: planDay.colorHex).text)
                            .lineLimit(1)
                            .layoutPriority(1)
                    } else {
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.faint)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: 64)
                .contentShape(.rect)
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityLabel(Text(verbatim: nextSpoken(next, size: size)))
            .accessibilityIdentifier("today.next")
            .padding(.bottom, Theme.Spacing.m)
        }
    }

    /// On a rest day only, and not at the accessibility sizes, where the row stays as it was.
    private var offersToday: Bool { day.state == .rest && !isLargeText }

    /// The name and the day, then "Do it today" where the row says it, then the size of the workout.
    private func nextSpoken(_ next: UpcomingWorkout, size: (exercises: Int, sets: Int, minutes: Int?)) -> String {
        var parts = [TodayText.nextTitle(next)]
        if offersToday {
            parts.append(String(localized: "Do it today", bundle: .appLanguage, comment: "Today on a rest day: at the end of the row of the next workout"))
        }
        parts.append(TodayText.daySentence(exercises: size.exercises, minutes: size.minutes))
        return parts.joined(separator: ", ")
    }

    // MARK: Walks, runs and the week

    @ViewBuilder
    private var cardioRows: some View {
        if !content.cardioToday.isEmpty, case .noPlan = day.state {
            EmptyView()
        } else {
            ForEach(Array(content.cardioToday.enumerated()), id: \.element.id) { index, entry in
                Button {
                    actions.logCardio(entry)
                } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "figure.walk")
                            .foregroundStyle(colors.text)
                            .accessibilityHidden(true)
                        Text(verbatim: TodayText.cardioRow(entry))
                            .typeStyle(.body)
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.faint)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("today.cardio.\(index)")
                .padding(.top, Theme.Spacing.xs)
            }
        }
    }

    @ViewBuilder
    private var week: some View {
        if case .noPlan = day.state {
            EmptyView()
        } else {
            WeekRow(content.weekDays.enumerated().map { index, status in
                TodayText.weekItem(status, index: index, today: content.schedule.today, since: content.firstWorkoutDay)
            }) { actions.showList($0) }
        }
    }
}

/// "Set 3, 45 kg × 10. Rest 1:12": the rest counts down while it runs.
private struct OpenSetLine: View {
    let number: Int
    let load: String
    let workoutID: UUID?

    @Environment(AppServices.self) private var services

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Text(verbatim: line)
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
        }
    }

    private var line: String {
        let set = String(localized: "Set \(number), \(load)", bundle: .appLanguage, comment: "Today with an open workout: the set that is next")
        let now = services.now()
        guard let timer = services.restTimer.state, timer.workoutID == workoutID, timer.isRunning(at: now) else {
            return set
        }
        let rest = DurationText.clock(timer.remaining(at: now))
        return String(localized: "\(set). Rest \(rest)", bundle: .appLanguage, comment: "Today with an open workout: next set and the rest that runs")
    }
}

/// The one main action of the state, with what stands beside or below it.
struct TodayMainButton: View {
    let day: TodayDay
    let actions: TodayActions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch day.state {
        case .due:
            HStack(spacing: 10) {
                MainButton("Start") {
                    if let id = day.content.dueStatus?.id { actions.start(id) }
                }
                .accessibilityIdentifier("today.startWorkout")
                if !dynamicTypeSize.isAccessibilitySize {
                    TodayStartMenu(hasWeighInToday: day.content.hasWeighInToday, actions: actions, size: 60)
                }
            }
        case .open:
            MainButton("Continue") { actions.resume() }
                .accessibilityIdentifier("today.resume")
        case .doneToday, .rest, .weekDone:
            AdaptiveStack(spacing: 10) {
                QuietButton("Walk or run", systemImage: "figure.walk") { actions.logCardio(nil) }
                    .accessibilityIdentifier("today.logCardio")
                if !day.content.hasWeighInToday {
                    QuietButton("Weigh in", systemImage: "scalemass") { actions.weighIn() }
                        .accessibilityIdentifier("today.logWeight")
                }
            }
        case let .noPlan(hasOtherPlans):
            VStack(spacing: Theme.Spacing.xs) {
                if hasOtherPlans {
                    MainButton("Choose a plan") { actions.choosePlan() }
                        .accessibilityIdentifier("today.choosePlan")
                } else {
                    MainButton("Start with the example") { actions.startWithExample() }
                        .accessibilityIdentifier("today.example")
                }
                AdaptiveStack(spacing: Theme.Spacing.xl) {
                    TextButton("Build my own") { actions.buildOwn() }
                        .accessibilityIdentifier("today.buildOwn")
                    TextButton("Train without a plan") { actions.trainWithoutPlan() }
                        .accessibilityIdentifier("today.withoutPlan")
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// "…" beside Start: take it easy today, add a walk or run, weigh in.
struct TodayStartMenu: View {
    let hasWeighInToday: Bool
    let actions: TodayActions
    let size: CGFloat

    @Environment(AppServices.self) private var services

    var body: some View {
        @Bindable var services = services
        Menu {
            Section {
                Toggle(isOn: $services.isEasyDay) {
                    Text("Take it easy today", comment: "Menu: an easy day")
                    Text("No added weight, no floor exercises", comment: "Menu: what an easy day does")
                    Image(systemName: "leaf")
                }
                .accessibilityIdentifier("today.easy")
            }
            Button {
                actions.logCardio(nil)
            } label: {
                Label { Text("Add a walk or run", comment: "Menu") } icon: { Image(systemName: "figure.walk") }
            }
            .accessibilityIdentifier("today.logCardio")
            if !hasWeighInToday {
                Button {
                    actions.weighIn()
                } label: {
                    Label { Text("Weigh in") } icon: { Image(systemName: "scalemass") }
                }
                .accessibilityIdentifier("today.logWeight")
            }
        } label: {
            RoundButtonLabel(systemImage: "ellipsis", size: size, isGlass: size < 60)
        }
        .tint(Theme.ink)
        .accessibilityLabel(Text("More", comment: "Button that opens a menu"))
        .accessibilityIdentifier("today.more")
    }
}
